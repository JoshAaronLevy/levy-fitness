import {
  GetObjectCommand,
  NoSuchKey,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import type { loadConfig } from "./config.ts";

type WorkoutRevision = { id: string; revision: number };
type StorageConfig = NonNullable<ReturnType<typeof loadConfig>["storage"]>;

const bucket = "uploads";

function objectKey({ id, revision }: WorkoutRevision) {
  return `workout-exports/${id.toLowerCase()}/${revision}.json`;
}

export function openWorkoutExports(config: StorageConfig) {
  if (new URL(config.endpoint).protocol !== "https:") {
    throw new Error("AWS_ENDPOINT_URL_S3 must use HTTPS.");
  }

  const client = new S3Client({ ...config, forcePathStyle: true });
  return {
    async save(workout: WorkoutRevision & { document: unknown }) {
      await client.send(
        new PutObjectCommand({
          Bucket: bucket,
          Key: objectKey(workout),
          Body: JSON.stringify(workout, null, 2) + "\n",
          ContentType: "application/json",
        }),
        { abortSignal: AbortSignal.timeout(20_000) },
      );
    },

    async read(workout: WorkoutRevision) {
      try {
        const { Body } = await client.send(
          new GetObjectCommand({ Bucket: bucket, Key: objectKey(workout) }),
          { abortSignal: AbortSignal.timeout(20_000) },
        );
        if (!Body) throw new Error("Workout export is missing its contents.");
        return Buffer.from(await Body.transformToByteArray());
      } catch (error) {
        if (error instanceof NoSuchKey) return undefined;
        throw error;
      }
    },
  };
}

export type WorkoutExports = ReturnType<typeof openWorkoutExports>;
