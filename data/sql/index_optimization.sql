/* =======================================================================
   INDEX + SCHEMA OPTIMISATION SCRIPT FOR YOUR GBIF SQLITE DB
   Targets:
   1) Catalogue page: filter by family/genus/country/continent, order by
      observations/images/alphabetical
   2) Species detail: counts, image gallery, choropleth map = obs per country
   3) Random image within geographic scope (country/continent) with lon/lat

   Assumptions about current tables:
   - species(species PK-ish, family, genus, occurrence_count, image_count, ...)
   - occurrences(gbifID unique, species, lat, lon, country_code, continent_code, ...)
   - images(gbifID, url, license, creator)
   - species_country_stats(species, country_code, n) exists (recommended as truth)
   - You may also want species_continent_stats for continent-level random selection.

   IMPORTANT: Run this AFTER bulk load (index creation is expensive on large tables).
   ======================================================================= */

/* -----------------------------------------------------------------------
   0) PRAGMAS (optional for index build speed; remove if you want durability)
   ----------------------------------------------------------------------- */
PRAGMA journal_mode = WAL;
PRAGMA synchronous = OFF;
PRAGMA temp_store = MEMORY;

BEGIN;


/* -----------------------------------------------------------------------
   1) DROP REDUNDANT / SUBOPTIMAL INDEXES (based on your current schema)
   Rationale:
   - Single-column indexes on occurrences(country_code/continent_code/species)
     are dominated by better composites and/or pre-aggregates.
   - scs_ix_species redundant with UNIQUE(species, country_code).
   - scs_ix_country redundant if we add (country_code, species).
   - global sort indexes on species are only useful for global top-N pages.
     We replace with family/genus-leading composites that match catalogue filters.
   ----------------------------------------------------------------------- */
DROP INDEX IF EXISTS idx_occ_species;
DROP INDEX IF EXISTS idx_occ_country;
DROP INDEX IF EXISTS idx_occ_continent;

DROP INDEX IF EXISTS scs_ix_species;
DROP INDEX IF EXISTS scs_ix_country;

DROP INDEX IF EXISTS idx_sp_occurrence_sort;
DROP INDEX IF EXISTS idx_sp_image_sort;

/* -----------------------------------------------------------------------
   2) ENSURE KEY CONSTRAINT-LIKE INDEXES (relational integrity / joins)
   ----------------------------------------------------------------------- */
-- occurrences: unique gbifID (already exists, but ensure)
CREATE UNIQUE INDEX IF NOT EXISTS idx_occ_gbifid
  ON occurrences(gbifID);

-- images: lookup by gbifID to get images for occurrence join
CREATE INDEX IF NOT EXISTS idx_img_gbifid
  ON images(gbifID);

-- species: unique species key
CREATE UNIQUE INDEX IF NOT EXISTS idx_sp_species
  ON species(species);

/* -----------------------------------------------------------------------
   3) SPECIES FILTER + SORT INDEXES FOR CATALOGUE
   Catalogue queries have shape:
     WHERE family=? [AND genus=?] [AND geo-filter via stats join]
     ORDER BY occurrence_count DESC / image_count DESC / name

   The correct indexes start with the filter column (family or genus) and then
   include the sort key. This avoids "filter then full sort".
   ----------------------------------------------------------------------- */
-- Filtering
CREATE INDEX IF NOT EXISTS idx_sp_family
  ON species(family);

CREATE INDEX IF NOT EXISTS idx_sp_genus
  ON species(genus);

-- Alphabetical sorts (by scientific name):
CREATE INDEX IF NOT EXISTS idx_sp_species_alpha
  ON species(species);

-- Filter + sort composites
CREATE INDEX IF NOT EXISTS idx_sp_family_occdesc
  ON species(family, occurrence_count DESC, species);

CREATE INDEX IF NOT EXISTS idx_sp_genus_occdesc
  ON species(genus, occurrence_count DESC, species);

CREATE INDEX IF NOT EXISTS idx_sp_family_imgdesc
  ON species(family, image_count DESC, species);

CREATE INDEX IF NOT EXISTS idx_sp_genus_imgdesc
  ON species(genus, image_count DESC, species);

/* -----------------------------------------------------------------------
   4) GEO FILTERING + CHOROPLETH MAP: USE AGGREGATES, NOT RAW OCCURRENCES
   Required queries:
   - filter species by country/continent
   - choropleth: per-country observation counts for a species

   species_country_stats(species, country_code, n):
   - UNIQUE(species, country_code) supports choropleth (species -> all countries)
   - Need (country_code, species) for "species in country" filtering

   For continent-level random selection and filtering, build continent stats too.
   ----------------------------------------------------------------------- */
-- Ensure core stats table indexes
CREATE UNIQUE INDEX IF NOT EXISTS scs_uq
  ON species_country_stats(species, country_code);

CREATE INDEX IF NOT EXISTS scs_ix_country_species
  ON species_country_stats(country_code, species);

/* -----------------------------------------------------------------------
   5) IMAGES FOR A SPECIES (gallery) + RANDOM IMAGE WITH GEO SCOPE
   Efficient way:
   - pick random occurrence for a species / country / continent
   - then pick one image for that occurrence
   This avoids joining images to all occurrences for that species.

   Needed index patterns on occurrences:
   - by species for map point sampling (optional)
   - by country_code+species and continent_code+species for scoped random draw
   Also keep gbifID in the index so we can fetch gbifID quickly.
   ----------------------------------------------------------------------- */
-- For map: species -> occurrences
CREATE INDEX IF NOT EXISTS idx_occ_species_gbifid
  ON occurrences(species, gbifID);

-- For random selection within a country
CREATE INDEX IF NOT EXISTS idx_occ_country_species_gbifid
  ON occurrences(country_code, species, gbifID);

-- For random selection within a continent
CREATE INDEX IF NOT EXISTS idx_occ_continent_species_gbifid
  ON occurrences(continent_code, species, gbifID);

/* -----------------------------------------------------------------------
   6) ANALYZE
   ----------------------------------------------------------------------- */
ANALYZE;

COMMIT;

VACUUM;  -- optional, can be time-consuming on large DBs