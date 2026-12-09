import process from "node:process";
import { createApp } from "./app.ts";
import { loadConfig } from "./config.ts";

const { host, port } = loadConfig(process.env);

createApp().listen(port, host, (error) => {
  if (error) {
    console.error(`Could not start the Levy Fitness API: ${error.message}`);
    process.exitCode = 1;
    return;
  }

  console.log(`Levy Fitness API listening on ${host}:${port}`);
});
