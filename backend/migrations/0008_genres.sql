-- Genres (any sport), build 7.
--
-- Shows, Tours, Gear and Saved Mixes are JSON in `records`, so a Show's
-- Genre (`sport`) needs no table change: a record without one is a Run.
-- Nothing here rewrites a record.
--
-- push_devices.client: the app version that registered the token (the
-- X-Setlist-Client header; 1 = a build from before Genres). Builds from
-- before Genres only get pushes about Runs.

ALTER TABLE push_devices ADD COLUMN client INTEGER NOT NULL DEFAULT 1;
