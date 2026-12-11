# Levy Fitness

A personal iPhone workout app and an Express API. Choose your muscle groups and equipment, enter weights and reps, and preview a structured or randomized workout. [See the staged MVP plan](app-mvp-plan.md).

## Run the local API and iPhone simulator

Use the Node.js version in `.nvmrc` and run `npm ci` from the repository root to install dependencies. Make sure Xcode has an iPhone simulator with iOS 17 or newer.

From the repository root, run the launcher with Bash:

```sh
bash scripts/run-simulator.sh
```

The launcher starts the API in watch mode, waits for it to listen, and makes a clean Debug build. It prefers an already running iPhone simulator, then installs and opens Levy Fitness on the selected device. Leave the terminal open to keep the API running and press Ctrl+C to stop it.

To run the script directly, make it executable with `chmod +x scripts/run-simulator.sh`, then run `./scripts/run-simulator.sh`.

## Run on an iPhone or simulator

1. Open `ios/LevyFitness.xcodeproj` in Xcode and select the **LevyFitness** scheme. The minimum deployment target is iOS 17.
2. For an iPhone, select your team under **LevyFitness → Signing & Capabilities**, pair the phone with Xcode, and choose it as the run destination. The starting bundle ID is `com.joshlevy.levyfitness`. You can change it in Signing & Capabilities if your team needs a different one. You can also choose an iPhone simulator.
3. Run from Xcode. In the workout menu, open **Settings**, enter the lightest and heaviest markings on one handle in pounds, and tap **Save weights**. The difference must be a multiple of 5 lb. For example, 2.5 lb and 52.5 lb are valid endpoints.

## Prepare exercises

1. Select muscle groups and use their reorder menus to change the order. Open **Equipment today** to choose **All equipment** or **Study**. The switches apply to the current workout. Use **Edit Study preset** to change the Study defaults for future workouts.
2. Tap **Prepare exercises**. The default allocation is three sets each for biceps, shoulders, and triceps, plus two sets per selected leg movement. With two movements in an upper-body group, the **Extra set** picker assigns the third set.
3. Tap **Set weights**. Choose a dial weight for each weighted exercise. You can type the weight directly if your dial limits are unknown. Edit the reps for any set. Alternating movements count reps per side.
4. Tap **Choose mode**, pick **Structured** or **Random**, and expand **Full set order**. The preview shows the first lift, estimated duration, and upcoming dumbbell adjustments. The app saves the generated order when you reopen the same draft.

The app saves your choices while you work. **New workout** in the workout menu clears the draft and applies the saved preset for the current room. When you tap **Start workout**, the app remembers each exercise’s planned weight and rep targets. **Set weights** prefills them the next time you select the exercise with the same load type. Rep targets carry over for matching sets at that weight. **Last used** reflects your submitted workout results.

## Play a workout

Tap **Start workout** and prop up your phone where you can see it. The first card shows your first lift and gives you 15 seconds to set the weights. Eight 15-second warm-up prompts follow, then **Get Ready!** gives you 15 seconds to get into position before the first set. Tap **Skip warm-ups** during setup or a warm-up to jump straight to **Get Ready!**.

During a working set, the two pace meters and the screen background rise with the lift and fall with the lower. The center shows **Up** or **Down** when both sides move together. For alternating sets, the center shows **Left** or **Right**, and that side’s meter follows the movement. The rep count is centered below. During rest, **Next lift** shows the exercise and a single line for weight and reps. Tap **Ready** to jump to the final ten seconds when you want to start the next set sooner. With Reduce Motion on, the active meters stay steady and the screen shows how many seconds remain in each lift or lower.

During a working set, tap **Finish Set** to record the reps completed at the timer’s pace and start the next rest. Finishing the last set opens Review. Tap **Pause** to stop at the current cue, then **Resume** to continue. Locking the phone or switching apps pauses playback. Reopening Levy Fitness restores the active workout or its review. From a paused working set, tap **Finish set early** to move on, or **End workout** to review what you reached.

Review prefills results from the timer and groups sets by exercise. Expand a set to correct its weight or reps, edit each side of an alternating set, or mark it skipped. **Close review** preserves your edits. **Log workout** saves the submitted results locally and returns to setup. **Discard workout** is available in Review when you completed fewer than 25% of the planned exercises. An exercise counts as complete when all its planned sets reach their rep targets on the timer. Confirming the discard returns you to setup and clears the pending review.

## Review history

Open **History** from the workout toolbar. A workout shows the original targets alongside actuals and breaks down warm-up, work, rest, and pauses. **Edit results** and **Save corrections** update its actuals. The weight screen uses submitted sets for each exercise and load type to show last use, time at that weight, and the number of workouts at that weight.

## Track exercise progress

Open **History → Progress** to compare exercise levels and see each exercise’s logged weights and reps, last improvement, and next check-in. The first positive workout establishes Level 1. A heavier working weight earns the next level once you log at least eight reps on every assigned set.

When a check-in is due, **Set weights** offers the next rep target or eligible 5 lb increase. Accept it for today, keep your targets, or continue without answering. Answered check-ins are saved when you log the workout. An earned weight increase can appear before the two-week check-in.

The app bundles Barlow Semi Condensed SemiBold under the SIL Open Font License. [Font source](https://github.com/google/fonts/tree/89f5431ff0db41bd2fe3f7ba21a723a01622428b/ofl/barlowsemicondensed) · [Bundled license](ios/LevyFitness/Resources/Barlow-OFL.txt)

## Run the API locally

Use the Node.js version in `.nvmrc` and install the pinned npm dependencies from the repository root. With nvm, use `nvm install` and `nvm use`.

```sh
npm ci
npm run dev
```

The local health endpoint at `http://127.0.0.1:3000/health/live` returns `{"status":"ok"}`. To run the compiled API, use `npm run build` and `npm start` from the repository root. Development runs TypeScript directly with Node. [Node.js TypeScript documentation](https://nodejs.org/docs/latest-v22.x/api/typescript.html)

API commands load the root `.env.local` and `.env` files that Neon CLI uses, then apply overrides from the optional `api/.env`. Values set in the process environment take precedence. Copy `api/.env.example` to `api/.env` to override the host or port. For backup, keep the Postgres URLs and Object Storage credentials on the same Neon branch.

## Set up backup on Render and Neon

1. Use a separate checkout and a disposable Neon branch for the first walkthrough. Run `npm ci`, link the checkout with `npx neon@latest link --project-id red-sea-00149504 --branch <disposable-branch>`, then run `npx neon@latest deploy`. This applies `neon.ts`, including the private `uploads` bucket, and pulls credentials into the ignored root `.env.local` or `.env`. [Neon CLI deployment](https://neon.com/docs/cli/deploy) · [Neon Object Storage quickstart](https://neon.com/docs/storage/get-started)
2. From the repository root, run `npm run migrate --workspace api`. This applies and records the numbered SQL migrations using the direct `DATABASE_URL_UNPOOLED`. An existing `MIGRATION_DATABASE_URL` takes precedence. The API uses the pooled `DATABASE_URL` for requests. Keep TLS enabled. [Neon pooling guide](https://neon.com/docs/connect/connection-pooling)
3. In Render, create a **Node Web Service** connected to the checkout’s Git branch. Use a separate service URL for the disposable Neon branch. Set the build command to `npm ci --include=dev && npm run build`, the start command to `npm start`, and the health check path to `/health/live`. Use the Node version in `.nvmrc`. The server binds to `0.0.0.0` on Render and uses its supplied `PORT`. [Render web services](https://render.com/docs/web-services)
4. In Render’s environment settings, set `DATABASE_URL`, `AWS_ENDPOINT_URL_S3`, `AWS_REGION`, `AWS_ACCESS_KEY_ID`, and `AWS_SECRET_ACCESS_KEY` with the values pulled for that branch. Set `BACKUP_TOKEN` to a random token generated with `openssl rand -hex 32`. [Render environment variables](https://render.com/docs/configure-environment-variables)
5. Open **Settings → Backup** on the iPhone and save the service’s HTTPS address and the same token. A phone with existing logged workouts starts backing them up. An empty phone offers **Restore saved workouts** or **Start backup on this iPhone**. Turn on **Restore equipment settings** before restoring if you also want the saved room presets and dial limits.

Each workout saves locally before upload. History shows **Waiting to upload** or **Backed up**. After reconnecting, bring the app to the foreground or tap **Sync now**. Repeat uploads use the same workout ID and revision. Restore imports submitted workouts and rebuilds exercise progress from them. Unfinished workouts and review drafts stay on the training phone.

Open a **Backed up** workout in History and tap **Export workout JSON**. The API copies that revision from Postgres to the branch’s private `uploads` bucket and downloads it for you to save in Files. Each workout revision has its own object under `workout-exports/`. Exporting the same revision again uses the same object name.

## Source checks

Select a full Xcode installation with its iOS simulator SDK. The Swift compiler, formatter, and linter come from the selected Xcode toolchain. The Stage 1 baseline is Xcode 27.2, build 27B52, with the bundled swift-format 6.4.4. JavaScript tooling versions are pinned in `package.json` and `package-lock.json`.

```sh
npm run format
npm run lint
npm run typecheck
```

The source commands cover the Swift app directory, the API TypeScript, and `neon.ts`. The formatter also covers the listed configuration files, workout catalogs, and README. Swift typechecking uses the simulator SDK and the project’s iOS 17 and Swift 6 settings. TypeScript source checks use `--noEmit`.
