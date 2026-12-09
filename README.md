# Levy Fitness

A personal iPhone workout app and an Express API. Stage 1 saves adjustable dumbbell limits on the phone. [See the staged MVP plan](app-mvp-plan.md).

## Run on an iPhone or simulator

1. Open `ios/LevyFitness.xcodeproj` in Xcode and select the **LevyFitness** scheme. The minimum deployment target is iOS 17.
2. For an iPhone, select your team under **LevyFitness → Signing & Capabilities**, pair the phone with Xcode, and choose it as the run destination. The starting bundle ID is `com.joshlevy.levyfitness`. You can change it in Signing & Capabilities if your team needs a different one. You can also choose an iPhone simulator.
3. Run from Xcode. Open **Settings**, enter the lightest and heaviest markings on one handle in pounds, and tap **Save weights**. The difference must be a multiple of 5 lb. For example, 2.5 lb and 52.5 lb are valid endpoints.

The app bundles Barlow Semi Condensed SemiBold under the SIL Open Font License. [Font source](https://github.com/google/fonts/tree/89f5431ff0db41bd2fe3f7ba21a723a01622428b/ofl/barlowsemicondensed) · [Bundled license](ios/LevyFitness/Resources/Barlow-OFL.txt)

## Run the API locally

Use the Node.js version in `.nvmrc` and install the pinned npm dependencies from the repository root. With nvm, use `nvm install` and `nvm use`.

```sh
npm ci
npm run dev
```

Open [the local health endpoint](http://127.0.0.1:3000/health/live). It returns `{"status":"ok"}`. For a different host or port, copy `api/.env.example` to `api/.env`, edit it, and restart the API. The Stage 1 endpoint runs independently of the app and Neon. The API uses Node’s built-in TypeScript support. [Node.js TypeScript documentation](https://nodejs.org/docs/latest-v22.x/api/typescript.html)

## Source checks

Select a full Xcode installation with its iOS simulator SDK. The Swift compiler, formatter, and linter come from the selected Xcode toolchain. The Stage 1 baseline is Xcode 27.2, build 27B52, with the bundled swift-format 6.4.4. JavaScript tooling versions are pinned in `package.json` and `package-lock.json`.

```sh
npm run format
npm run lint
npm run typecheck
```

Formatting and linting cover the Swift app directory and the listed authored API and configuration files. Swift typechecking uses the simulator SDK and the project’s iOS 17 and Swift 6 settings. The API uses TypeScript’s no-emit check.
