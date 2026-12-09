import express from "express";
import type { Pool } from "pg";
import { backupErrorHandler, backupRoutes } from "./backupRoutes.ts";

export function createApp(pool?: Pool, token?: string) {
  const app = express();
  app.disable("x-powered-by");

  app.get("/health/live", (_request, response) => {
    response.json({ status: "ok" });
  });

  if (pool && token) {
    app.use("/v1", backupRoutes(pool, token), backupErrorHandler);
  } else {
    app.use("/v1", (_request, response) => {
      response.status(503).json({ error: "backup_unavailable" });
    });
  }

  return app;
}
