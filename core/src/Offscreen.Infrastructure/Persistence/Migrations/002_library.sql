CREATE TABLE sources (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN ('local', 'smb', 'nfs')),
    uri TEXT NOT NULL UNIQUE,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE media_files (
    id INTEGER PRIMARY KEY,
    source_id INTEGER NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    path TEXT NOT NULL,
    size INTEGER,
    modified_at TEXT,
    scanned_at TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE(source_id, path)
);

CREATE TABLE movies (
    id INTEGER PRIMARY KEY,
    file_id INTEGER UNIQUE REFERENCES media_files(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    sort_title TEXT,
    year INTEGER,
    overview TEXT,
    poster_path TEXT,
    backdrop_path TEXT,
    runtime_minutes INTEGER,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE series (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    sort_title TEXT,
    year INTEGER,
    overview TEXT,
    poster_path TEXT,
    backdrop_path TEXT,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE seasons (
    id INTEGER PRIMARY KEY,
    series_id INTEGER NOT NULL REFERENCES series(id) ON DELETE CASCADE,
    season_number INTEGER NOT NULL,
    title TEXT,
    poster_path TEXT,
    UNIQUE(series_id, season_number)
);

CREATE TABLE episodes (
    id INTEGER PRIMARY KEY,
    season_id INTEGER NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
    file_id INTEGER UNIQUE REFERENCES media_files(id) ON DELETE SET NULL,
    episode_number INTEGER NOT NULL,
    title TEXT,
    overview TEXT,
    runtime_minutes INTEGER,
    UNIQUE(season_id, episode_number)
);

CREATE TABLE artists (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    sort_name TEXT,
    image_path TEXT,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE albums (
    id INTEGER PRIMARY KEY,
    artist_id INTEGER REFERENCES artists(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    sort_title TEXT,
    year INTEGER,
    cover_path TEXT,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE tracks (
    id INTEGER PRIMARY KEY,
    album_id INTEGER REFERENCES albums(id) ON DELETE SET NULL,
    file_id INTEGER UNIQUE REFERENCES media_files(id) ON DELETE SET NULL,
    artist_id INTEGER REFERENCES artists(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    track_number INTEGER,
    disc_number INTEGER NOT NULL DEFAULT 1,
    duration_ms INTEGER
);

CREATE TABLE podcasts (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    feed_url TEXT UNIQUE,
    description TEXT,
    cover_path TEXT,
    added_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE podcast_episodes (
    id INTEGER PRIMARY KEY,
    podcast_id INTEGER NOT NULL REFERENCES podcasts(id) ON DELETE CASCADE,
    file_id INTEGER UNIQUE REFERENCES media_files(id) ON DELETE SET NULL,
    episode_number INTEGER,
    title TEXT,
    description TEXT,
    duration_ms INTEGER,
    published_at TEXT
);

CREATE TABLE profiles (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    avatar TEXT,
    is_child INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE progress (
    profile_id INTEGER NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    file_id INTEGER NOT NULL REFERENCES media_files(id) ON DELETE CASCADE,
    position_ms INTEGER NOT NULL DEFAULT 0,
    completed INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY(profile_id, file_id)
);

CREATE TABLE extensions (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    version TEXT NOT NULL,
    enabled INTEGER NOT NULL DEFAULT 1,
    installed_at TEXT NOT NULL DEFAULT (datetime('now'))
);
