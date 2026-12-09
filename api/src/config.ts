export function loadConfig(environment: NodeJS.ProcessEnv) {
  const host =
    environment.HOST?.trim() ||
    (environment.RENDER === "true" ? "0.0.0.0" : "127.0.0.1");
  const portText = environment.PORT?.trim() ?? "3000";
  const port = Number(portText);

  if (!/^\d+$/.test(portText) || port < 1 || port > 65_535) {
    throw new Error("PORT must be a whole number from 1 to 65535.");
  }

  return {
    host,
    port,
    databaseURL: environment.DATABASE_URL?.trim(),
    token: environment.BACKUP_TOKEN?.trim(),
  };
}
