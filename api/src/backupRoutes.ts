import { createHash, timingSafeEqual } from "node:crypto";
import express, { Router } from "express";
import type { ErrorRequestHandler } from "express";
import type { Pool } from "pg";
import { z } from "zod";
import { profileUpload, workoutID, workoutUpload } from "./backupDocuments.ts";
import { inTransaction } from "./database.ts";

const cursorSchema = z.strictObject({ at: z.iso.datetime(), id: workoutID });
const pageSize = 50;
type RevisionRow = { revision: number };
type StoredRow = RevisionRow & { document: unknown };

function digest(token: string) {
  return createHash("sha256").update(token).digest();
}

function parseCursor(value: unknown) {
  if (
    typeof value !== "string" ||
    value.length > 250 ||
    !/^[A-Za-z0-9_-]+$/.test(value)
  )
    return null;
  try {
    return cursorSchema.parse(
      JSON.parse(Buffer.from(value, "base64url").toString("utf8")),
    );
  } catch {
    return null;
  }
}

export function backupRoutes(pool: Pool, token: string) {
  const router = Router();
  const expected = digest(token);
  router.use((request, response, next) => {
    response.setHeader("Cache-Control", "no-store");
    const supplied = /^Bearer ([^\s,]+)$/i.exec(
      request.get("authorization") ?? "",
    )?.[1];
    if (!supplied || !timingSafeEqual(expected, digest(supplied))) {
      response.setHeader("WWW-Authenticate", "Bearer");
      response.status(401).json({ error: "unauthorized" });
      return;
    }
    next();
  });
  router.use(express.json({ limit: "1mb" }));

  router.get("/workouts", async (request, response) => {
    const cursor = parseCursor(request.query.cursor);
    if (request.query.cursor !== undefined && cursor === null) {
      response.status(400).json({ error: "invalid_cursor" });
      return;
    }
    const { rows } = await pool.query<RevisionRow & { id: string; at: string }>(
      `SELECT id, revision, to_char(started_at AT TIME ZONE 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS at
       FROM workouts
       WHERE $1::timestamptz IS NULL OR (started_at, id) > ($1::timestamptz, $2::uuid)
       ORDER BY started_at, id LIMIT $3`,
      [cursor?.at ?? null, cursor?.id ?? null, pageSize + 1],
    );
    const items = rows.slice(0, pageSize);
    const last = items.at(-1);
    const nextCursor =
      rows.length > pageSize && last
        ? Buffer.from(JSON.stringify({ at: last.at, id: last.id })).toString(
            "base64url",
          )
        : null;
    response.json({
      items: items.map(({ id, revision }) => ({ id, revision })),
      nextCursor,
    });
  });

  router.get("/workouts/:id", async (request, response) => {
    const id = workoutID.safeParse(request.params.id);
    if (!id.success) {
      response.status(400).json({ error: "invalid_workout_id" });
      return;
    }
    const { rows } = await pool.query<StoredRow & { id: string }>(
      "SELECT id, revision, document FROM workouts WHERE id = $1",
      [id.data],
    );
    if (!rows[0]) {
      response.status(404).json({ error: "workout_not_found" });
      return;
    }
    response.json(rows[0]);
  });

  router.put("/workouts/:id", async (request, response) => {
    const id = workoutID.safeParse(request.params.id);
    const upload = workoutUpload.safeParse(request.body);
    if (
      !id.success ||
      !upload.success ||
      upload.data.document.session.plan.id.toLowerCase() !==
        id.data.toLowerCase()
    ) {
      response.status(400).json({ error: "invalid_workout" });
      return;
    }
    const { revision, document } = upload.data;
    const encoded = JSON.stringify(document);
    const acknowledged = await inTransaction(pool, async (client) => {
      const written = await client.query<RevisionRow>(
        `INSERT INTO workouts (id, revision, schema_version, started_at, document)
         VALUES ($1, $2, $3, to_timestamp($4::double precision), $5::jsonb)
         ON CONFLICT (id) DO UPDATE SET revision = EXCLUDED.revision,
           schema_version = EXCLUDED.schema_version, started_at = EXCLUDED.started_at,
           document = EXCLUDED.document
         WHERE workouts.revision < EXCLUDED.revision AND workouts.started_at = EXCLUDED.started_at
         RETURNING revision`,
        [
          id.data,
          revision,
          document.schemaVersion,
          document.session.startedAt + 978_307_200,
          encoded,
        ],
      );
      if (written.rows[0]) return written.rows[0].revision;

      const replay = await client.query<RevisionRow>(
        "SELECT revision FROM workouts WHERE id = $1 AND revision = $2 AND document = $3::jsonb",
        [id.data, revision, encoded],
      );
      return replay.rows[0]?.revision;
    });
    if (acknowledged === undefined) {
      response.status(409).json({ error: "workout_revision_conflict" });
      return;
    }
    response.json({ revision: acknowledged });
  });

  router.get("/profile", async (_request, response) => {
    const { rows } = await pool.query<StoredRow>(
      "SELECT revision, document FROM profile WHERE id = 1 AND revision > 0",
    );
    if (!rows[0]) {
      response.status(404).json({ error: "profile_not_found" });
      return;
    }
    response.json(rows[0]);
  });

  router.put("/profile", async (request, response) => {
    const upload = profileUpload.safeParse(request.body);
    if (!upload.success) {
      response.status(400).json({ error: "invalid_profile" });
      return;
    }
    const { baseRevision, document } = upload.data;
    const encoded = JSON.stringify(document);
    const acknowledged = await inTransaction(pool, async (client) => {
      const { rows } = await client.query<RevisionRow & { identical: boolean }>(
        "SELECT revision, (document = $1::jsonb) IS TRUE AS identical FROM profile WHERE id = 1 FOR UPDATE",
        [encoded],
      );
      const profile = rows[0];
      if (!profile) throw new Error("Missing profile row");
      if (profile.identical) return profile.revision;
      if (profile.revision !== baseRevision) return undefined;
      const updated = await client.query<RevisionRow>(
        "UPDATE profile SET revision = revision + 1, document = $1::jsonb WHERE id = 1 RETURNING revision",
        [encoded],
      );
      return updated.rows[0].revision;
    });
    if (acknowledged === undefined) {
      response.status(409).json({ error: "profile_revision_conflict" });
      return;
    }
    response.json({ revision: acknowledged });
  });

  return router;
}

export const backupErrorHandler: ErrorRequestHandler = (
  error: unknown,
  _request,
  response,
  next,
) => {
  if (response.headersSent) {
    next(new Error("Backup response failed."));
    return;
  }
  const status =
    typeof error === "object" && error !== null && "status" in error
      ? error.status
      : null;
  if (status === 400 || status === 413 || status === 415) {
    response.status(status).json({ error: "invalid_request_body" });
    return;
  }
  console.error("Backup request failed.");
  response.status(503).json({ error: "backup_unavailable" });
};
