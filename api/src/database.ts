import pg from "pg";
import type { Pool, PoolClient } from "pg";

export function openDatabase(connectionString: string, max = 5): Pool {
  const url = URL.parse(connectionString);
  // Keep certificate and hostname verification explicit for URLs pulled by Neon CLI.
  if (
    url?.hostname.endsWith(".neon.tech") &&
    url.searchParams.get("sslmode") === "require" &&
    url.searchParams.get("uselibpqcompat") !== "true"
  ) {
    url.searchParams.set("sslmode", "verify-full");
    connectionString = url.toString();
  }

  const pool = new pg.Pool({
    connectionString,
    max,
    connectionTimeoutMillis: 15_000,
    query_timeout: 30_000,
    idleTimeoutMillis: 15_000,
  });
  pool.on("error", () =>
    console.error("A backup database connection closed unexpectedly."),
  );
  return pool;
}

export async function inTransaction<T>(
  pool: Pool,
  operation: (client: PoolClient) => Promise<T>,
): Promise<T> {
  const client = await pool.connect();
  try {
    await client.query("BEGIN");
    const result = await operation(client);
    await client.query("COMMIT");
    client.release();
    return result;
  } catch (error) {
    try {
      await client.query("ROLLBACK");
      client.release();
    } catch {
      client.release(true);
    }
    throw error;
  }
}
