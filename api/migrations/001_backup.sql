CREATE TABLE IF NOT EXISTS workouts (
  id uuid PRIMARY KEY,
  revision integer NOT NULL CHECK (revision > 0),
  schema_version integer NOT NULL CHECK (schema_version > 0),
  started_at timestamptz NOT NULL,
  document jsonb NOT NULL
);

CREATE INDEX IF NOT EXISTS workouts_started_at_id ON workouts (started_at, id);

CREATE TABLE IF NOT EXISTS profile (
  id smallint PRIMARY KEY CHECK (id = 1),
  revision integer NOT NULL CHECK (revision >= 0),
  document jsonb,
  CHECK ((revision = 0) = (document IS NULL))
);

INSERT INTO profile (id, revision) VALUES (1, 0) ON CONFLICT (id) DO NOTHING;
