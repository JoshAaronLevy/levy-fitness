import process from "node:process";
import { createApp } from "./app.ts";
import { loadConfig } from "./config.ts";
import { openDatabase } from "./database.ts";

const { host, port, databaseURL, token } = loadConfig(process.env);
const pool = databaseURL && token ? openDatabase(databaseURL) : undefined;

createApp(pool, token).listen(port, host, (error) => {
  if (error) {
    console.error(`Could not start the Levy Fitness API: ${error.message}`);
    process.exitCode = 1;
    return;
  }

  console.log(`Levy Fitness API listening on ${host}:${port}`);
});
