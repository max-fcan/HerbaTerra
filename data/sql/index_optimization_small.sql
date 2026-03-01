/* =======================================================================
   INDEX SCRIPT FOR *_small TABLES
   Assumes serving tables exist:
     species_small(...)
     occurrences_small(...)
     images_small(...)
     species_country_stats_small(...)   (recommended)

   If you do NOT have the *_stats_small tables, create them (below).
   Rationale:
   - You want the same features, but faster, and you can afford a few more
     indexes because the tables are smaller.
   - Geo filtering and choropleth should still be served from aggregates,
     not raw occurrences_small.
   ======================================================================= */

PRAGMA journal_mode = WAL;
PRAGMA synchronous = OFF;
PRAGMA temp_store = MEMORY;

BEGIN;

/* -----------------------------------------------------------------------
   0) CREATE STATS TABLES FOR SMALL DB (IF NOT PRESENT)
   These are what make country filters + choropleth fast.
   ----------------------------------------------------------------------- */

CREATE TABLE IF NOT EXISTS species_country_stats_small AS
SELECT species, country_code, COUNT(*) AS n
FROM occurrences_small
GROUP BY species, country_code;

/* -----------------------------------------------------------------------
   1) SPECIES_SMALL INDEXES
   ----------------------------------------------------------------------- */

CREATE UNIQUE INDEX IF NOT EXISTS sps_uq_species
  ON species_small(species);

CREATE INDEX IF NOT EXISTS sps_ix_family
  ON species_small(family);

CREATE INDEX IF NOT EXISTS sps_ix_genus
  ON species_small(genus);

CREATE INDEX IF NOT EXISTS sps_ix_name_en
  ON species_small(common_name_en);

-- Alphabetical default
CREATE INDEX IF NOT EXISTS sps_ix_species_alpha
  ON species_small(species);

-- Filter + sort composites (catalogue page)
CREATE INDEX IF NOT EXISTS sps_ix_family_occdesc
  ON species_small(family, occurrence_count DESC, species);

CREATE INDEX IF NOT EXISTS sps_ix_genus_occdesc
  ON species_small(genus, occurrence_count DESC, species);

CREATE INDEX IF NOT EXISTS sps_ix_family_imgdesc
  ON species_small(family, image_count DESC, species);

CREATE INDEX IF NOT EXISTS sps_ix_genus_imgdesc
  ON species_small(genus, image_count DESC, species);

/* -----------------------------------------------------------------------
   2) OCCURRENCES_SMALL INDEXES
   Keep minimal, but ensure scoped random selection and image joins are fast.
   ----------------------------------------------------------------------- */

CREATE UNIQUE INDEX IF NOT EXISTS ocs_uq_gbifid
  ON occurrences_small(gbifID);

-- For species detail gallery / sampling
CREATE INDEX IF NOT EXISTS ocs_ix_species_gbifid
  ON occurrences_small(species, gbifID);

-- For scoped random selection (country/continent)
CREATE INDEX IF NOT EXISTS ocs_ix_country_species_gbifid
  ON occurrences_small(country_code, species, gbifID);

/* -----------------------------------------------------------------------
   3) IMAGES_SMALL INDEXES
   ----------------------------------------------------------------------- */

CREATE INDEX IF NOT EXISTS ims_ix_gbifid
  ON images_small(gbifID);

/* -----------------------------------------------------------------------
   4) STATS_SMALL INDEXES (THE IMPORTANT PART FOR GEO FILTERS + MAPS)
   ----------------------------------------------------------------------- */

-- country stats: bidirectional access
CREATE UNIQUE INDEX IF NOT EXISTS scss_uq
  ON species_country_stats_small(species, country_code);

CREATE INDEX IF NOT EXISTS scss_ix_country_species
  ON species_country_stats_small(country_code, species);

/* -----------------------------------------------------------------------
   5) ANALYZE
   ----------------------------------------------------------------------- */
ANALYZE;

COMMIT;

VACUUM;

/* =======================================================================
   OPTIONAL: IF YOU ALREADY HAVE STATS TABLES, DROP-REBUILD FOR CONSISTENCY
   (Only do this if occurrences_small is final and stable.)
   ======================================================================= */
/*
DROP TABLE IF EXISTS species_country_stats_small;
-- then rerun the CREATE TABLE AS ... blocks above
*/