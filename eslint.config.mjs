import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import tseslint from "typescript-eslint";

export default defineConfig(
  {
    files: ["eslint.config.mjs"],
    extends: [js.configs.recommended],
  },
  {
    files: ["neon.ts", "api/src/**/*.ts"],
    extends: [js.configs.recommended, tseslint.configs.recommended],
  },
);
