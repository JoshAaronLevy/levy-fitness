export function loadConfig(environment: NodeJS.ProcessEnv) {
  const host =
    environment.HOST?.trim() ||
    (environment.RENDER === "true" ? "0.0.0.0" : "127.0.0.1");
  const portText = environment.PORT?.trim() ?? "3000";
  const port = Number(portText);

  if (!/^\d+$/.test(portText) || port < 1 || port > 65_535) {
    throw new Error("PORT must be a whole number from 1 to 65535.");
  }

  const endpoint = environment.AWS_ENDPOINT_URL_S3?.trim();
  const region = environment.AWS_REGION?.trim();
  const accessKeyId = environment.AWS_ACCESS_KEY_ID?.trim();
  const secretAccessKey = environment.AWS_SECRET_ACCESS_KEY?.trim();
  const storage =
    endpoint && region && accessKeyId && secretAccessKey
      ? { endpoint, region, credentials: { accessKeyId, secretAccessKey } }
      : undefined;

  return {
    host,
    port,
    databaseURL: environment.DATABASE_URL?.trim(),
    token: environment.BACKUP_TOKEN?.trim(),
    storage,
  };
}
