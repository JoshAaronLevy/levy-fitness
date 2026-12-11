import { readdir, readFile } from "node:fs/promises";
import process from "node:process";
import { inTransaction, openDatabase } from "./database.ts";

const connectionString =
  process.env.MIGRATION_DATABASE_URL?.trim() ||
  process.env.DATABASE_URL_UNPOOLED?.trim();
if (!connectionString) {
  console.error(
    "Set DATABASE_URL_UNPOOLED or MIGRATION_DATABASE_URL to the direct Neon connection.",
  );
  process.exit(1);
}

const pool = openDatabase(connectionString, 1);
const directory = new URL("../migrations/", import.meta.url);
try {
  const files = (await readdir(directory))
    .filter((name) => /^\d+_[a-z_]+\.sql$/.test(name))
    .sort();
  if (files.length === 0) throw new Error("Missing migrations");
  await inTransaction(pool, async (client) => {
    await client.query("SELECT pg_advisory_xact_lock($1)", [73005219]);
    await client.query(`CREATE TABLE IF NOT EXISTS schema_migrations (
      name text PRIMARY KEY,
      applied_at timestamptz NOT NULL DEFAULT now()
    )`);
    const applied = await client.query<{ name: string }>(
      "SELECT name FROM schema_migrations",
    );
    const names = new Set(applied.rows.map((row) => row.name));
    for (const name of files) {
      if (names.has(name)) continue;
      await client.query(await readFile(new URL(name, directory), "utf8"));
      await client.query("INSERT INTO schema_migrations (name) VALUES ($1)", [
        name,
      ]);
    }
  });
  console.log("Backup database migrations are current.");
} catch {
  console.error(
    "Backup migration failed. Check the direct Neon URL, branch, and role permissions.",
  );
  process.exitCode = 1;
} finally {
  await pool.end();
}
