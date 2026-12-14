CREATE TABLE content_entries (
    id INTEGER PRIMARY KEY,
    extension_id TEXT NOT NULL,
    item_id TEXT NOT NULL,
    title TEXT NOT NULL,
    year INTEGER,
    duration_seconds INTEGER,
    license_name TEXT NOT NULL,
    license_url TEXT NOT NULL,
    credit TEXT,
    poster_url TEXT,
    page_url TEXT,
    last_seen_at TEXT NOT NULL,
    UNIQUE(extension_id, item_id)
);

-- SQLite cannot drop a unique column, so the table is rebuilt.
CREATE TEMP TABLE movie_files AS SELECT id AS movie_id, file_id FROM movies WHERE file_id IS NOT NULL;

CREATE TABLE movies_without_file (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    sort_title TEXT,
    year INTEGER,
    overview TEXT,
    poster_path TEXT,
    backdrop_path TEXT,
    runtime_minutes INTEGER,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);
INSERT INTO movies_without_file
SELECT id, title, sort_title, year, overview, poster_path, backdrop_path, runtime_minutes, added_at FROM movies;
DROP TABLE movies;
ALTER TABLE movies_without_file RENAME TO movies;

CREATE TABLE movie_versions (
    id INTEGER PRIMARY KEY,
    movie_id INTEGER NOT NULL REFERENCES movies(id) ON DELETE CASCADE,
    file_id INTEGER UNIQUE REFERENCES media_files(id) ON DELETE CASCADE,
    content_entry_id INTEGER UNIQUE REFERENCES content_entries(id) ON DELETE CASCADE,
    used_at TEXT,
    CHECK ((file_id IS NULL) <> (content_entry_id IS NULL))
);
CREATE INDEX movie_versions_movie ON movie_versions(movie_id);
INSERT INTO movie_versions (movie_id, file_id) SELECT movie_id, file_id FROM movie_files;
DROP TABLE movie_files;

-- Nothing wrote progress yet, so there is nothing to convert.
DROP TABLE progress;
CREATE TABLE progress (
    profile_id INTEGER NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    movie_id INTEGER NOT NULL REFERENCES movies(id) ON DELETE CASCADE,
    position_ms INTEGER NOT NULL DEFAULT 0,
    completed INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY(profile_id, movie_id)
);
