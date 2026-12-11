# Levy Fitness MVP plan

## The workout Josh should be able to do

Open the app on a portrait iPhone, select **Biceps** and **Shoulders**, and choose **Study** under **Equipment today**. The plan contains six working sets. Biceps gets one synchronized curl, one alternating supinating curl, and one alternating hammer curl. Each has its own weight and history. A curl row might read **25 lb each · 2 weeks at this weight · Last used Jun 12**.

Choose **Structured** to finish biceps before shoulders, or **Random** to let the app surprise you. Tap **Start workout**. For two minutes, follow eight playful cardio prompts with Grayson while the first lift and its weight stay visible. During resistance work, follow the fill-and-drain meter. In an alternating set, **8 per side** means eight left and eight right. Each rest gives you 45 seconds to catch your breath and adjust the dumbbells.

The phone can stay on its stand from Start to the last rep. At the end, glance over the prefilled results, correct anything you did differently, and tap **Log workout** once. Your first logged workout establishes a baseline for the exercises you performed. Subsequent logs show how long you have used each weight, what has improved, and when you might try the next step.

### Screen and interaction design

| Screen | What should catch the eye | Primary action |
| --- | --- | --- |
| Choose muscle groups | Selected groups in order, plus an **Equipment today** row showing the room and available gear | **Prepare exercises** |
| Exercises | The actual set allocation under each group, such as **Biceps · 3 sets** with one row for each curl | Adjust the selection if desired, then **Set weights** |
| Weights and reps | Each movement’s last load, time at that load, today’s weight, and targets labeled **reps** or **per side** | Handle any due progression choices here, then **Choose mode** |
| Mode and review | Structured / Random, first lift and weight, total sets, estimated duration, expandable order | **Start workout** |
| Warm-up | Current playful movement, 15-second countdown, position out of eight, and a persistent first-lift preview | Follow the prompt as it advances automatically |
| Working set | Full-height meter, exercise, weight, large rep and side cue, and progress through the workout | Follow the meter. Keep **Pause** fixed within reach. |
| Rest | Large **0:45** countdown and the next exercise, target, and dumbbell setting | Prepare for the next set. The timer starts it automatically. |
| Review and history | Prefilled results with exceptions easy to edit, pause details, and a dated progression cue | **Log workout**. Open earlier sessions and exercise levels from **History**. |

Use an ink background and a broad mint fill that travels the height of the live workout area. Keep the large numerals on a fixed, opaque surface so the moving edge never obscures the cue. Use an adaptive light/dark surface for setup, Barlow Semi Condensed for display headings, and Dynamic Type for text and controls. Keep one primary action per setup screen and preserve entries on Back. Give the live player the full screen. The warm-up names and the occasional unexpected exercise pairing supply the humor.

Provide at least 44-point touch targets and readable labels for selection, side, rep, and phase. With Reduce Motion, show a steady phase word, rep/side, and remaining time. Keep system accessibility labels available throughout. The MVP’s workout cues are entirely visual. [Apple accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility)

### Technical decisions shared across stages

- **iPhone.** Target portrait-first iPhone on iOS 17 or later. Use SwiftUI and SwiftData for equipment, drafts, active checkpoints, and the workout log. Timing and local saves work before Neon is provisioned and during an ordinary connection loss. [Apple’s SwiftData persistence guide](https://developer.apple.com/documentation/swiftdata/preserving-your-apps-model-data-across-launches)
- **API and storage.** Use Node.js LTS, Express 5, and TypeScript. Host a single-owner, token-protected HTTPS API on Render and store submitted workouts in Neon Postgres through `pg`. Keep set planning, timing, and progression in Swift. The normal path uploads on submission. A saved revision on the phone gives a failed upload a simple retry path. [Express routing guide](https://expressjs.com/en/5x/guide/routing/) · [Render’s Express guide](https://render.com/docs/deploy-node-express-app) · [Neon connection guide](https://neon.com/docs/get-started/connect-neon)
- **Repository layout.** Put the Xcode project at `ios/LevyFitness.xcodeproj` and Swift code in `ios/LevyFitness/`, organized into `App`, `Features`, `Domain`, `Persistence`, and `Networking` as needed. Bundle `shared/exercises.v1.json` and `shared/warmups.v1.json` as app resources. Put Express in `api/src/`, numbered SQL migrations in `api/migrations/`, and the three code-quality commands in the root `package.json`.
- **Conventions.** Use stable IDs for variants, warm-ups, workouts, and individual working sets. Store durations in integer milliseconds, external weights as fixed-point pounds with an explicit load basis, and event timestamps in UTC. Use the profile’s calendar time zone, initially the phone’s, for the two-week cadence. Version saved documents so later catalog or schema changes preserve prior workouts.

| Record | Contents other stages rely on |
| --- | --- |
| Profile and draft | Owned equipment, actual per-handle dial limits, room presets, today’s equipment snapshot, selected groups in order, allocated variants, loads/targets, and any check-in choices |
| Workout plan | Frozen working-set IDs, group and slot, variant and occurrence within that variant, rep target and counting convention, numeric load and basis, timing, movement cues, playback order, and the eight warm-up IDs/cues selected at Start |
| Active checkpoint | Warm-up segment or working-set ID, elapsed phase offset, rep/side, paced cycles, accumulated times, last save time, open pause and reason |
| Saved workout | Original plan, start/end and performance times, finalized results including left/right counts where applicable, pause intervals, check-in decisions, local revision and last uploaded revision |

### Implementing one stage at a time

Stages 1–7 are **implemented and awaiting user testing**. “Implement Stage 4” means deliver that stage on top of its predecessors. After each code stage, inspect script scope, then run `npm run format`, `npm run lint`, and `npm run typecheck` in that order. Fix reported issues, including warnings, and finish with all three clean on the final code. Limit assistant verification to source and Git inspection and those three checks. Josh owns launches and runtime acceptance. Exclude test code, harnesses, builds, and runtime checks from assistant work, including command hooks and CI. At handoff, report actual command outcomes, mark **implementation complete — awaiting user testing** only when true, give Josh the stage’s ordered actions with expected outcomes, and wait for his results before starting another stage.

## Stage 1 — Establish the iPhone app and Express service

**Deliverable.** A privately runnable iPhone app that remembers Josh’s dumbbell settings, and an independently runnable API.

1. Create the Xcode project, SwiftUI entry point, SwiftData container, and Workout root titled **Choose muscle groups**. Show a library-empty state until Stage 2 supplies the catalog. Add Settings for the lightest and heaviest marked weight on one handle. Josh owns two adjustable dumbbells with 5 lb increments. The actual end points can be entered on the phone. Validate the range against the 5 lb step and persist it. Present a recoverable error if saving fails.
2. Define the shared visual styles for headings, numeric displays, selection rows, and bottom actions. Use system text-style scaling and a system fallback for the bundled display font. Apply these to the Workout and Settings screens.
3. Scaffold the `api` npm workspace, configuration loader, and `GET /health/live` returning `{"status":"ok"}` independently of Neon. Add a user-run development command. Document Xcode signing, manual launch, and local API setup in the README using placeholder configuration.
4. Wire root `format` to Swift formatting and Prettier, `lint` to Swift linting and ESLint, and `typecheck` to Swift compiler type-check-only mode plus `tsc --noEmit`. Use the selected Xcode iOS SDK, module settings, and all app Swift sources. Scope formatting to authored files and protect generated output, dependencies, and historical test code. Document tool prerequisites and pin the chosen versions.

**Josh’s manual acceptance**

1. Open the Xcode project, select your signing team and iPhone or simulator, and run it. **Choose muscle groups** is the first screen.
2. Enter your actual dial limits, close the app, and reopen Settings. The range is retained and displayed in pounds per handle.
3. Start the API on your Mac using the README and open its local `/health/live` address. You see the status response with Neon still unconfigured.

## Stage 2 — Choose today’s equipment and allocate the working sets

**Deliverable.** Josh can pick a room and muscle groups before the app generates a routine. All four groups together produce **13 working sets** from ten exercise variants.

1. On the opening muscle picker, place **Equipment today** above **Prepare exercises**. Seed the owned inventory with two adjustable dumbbells, push-up bars, an ab roller wheel, a chin-up bar, dip bars, and an adjustable bench. **All equipment** selects the owned list. **Study** starts with the chin-up and dip bars deselected. Editing a saved room updates its preset. Toggling gear during setup updates today’s draft only. Reuse the last room as a convenience and show it on every new workout.
2. Use the catalog below. **Synchronized** means both arms move through the same cycle together. **Alternating** means one arm or leg completes its full rep, then the other goes. Working loads belong to individual variants. The bars, wheel, and bench are valid inventory even though the ten MVP movements can be performed without them.

   | Group | Movement and default allocation | Counting and load display |
   | --- | --- | --- |
   | Biceps | Synchronized biceps curl ×1 | Both arms together, lb each |
   | Biceps | Alternating supinating curl ×1 | Per arm, lb each |
   | Biceps | Alternating hammer curl ×1 | Per arm, lb each |
   | Shoulders | Synchronized shoulder press ×1 | Both arms together, lb each |
   | Shoulders | Alternating shoulder press ×1 | Per arm, lb each |
   | Shoulders | Alternating supinating shoulder press ×1 | Per arm, lb each |
   | Triceps | Synchronized overhead triceps extension ×2 | Both arms together. Default to one shared dumbbell. Offer a pair if Josh uses one in each hand. |
   | Triceps | Alternating overhead triceps extension ×1 | Per arm, a dumbbell in each hand |
   | Legs | Squat ×2 | One bilateral rep, bodyweight or a pair in lb each |
   | Legs | Alternating lunge ×2 | Per leg, bodyweight or a pair in lb each |

3. In each upper-body group allocate **three total sets**. With three selected variants, assign one each. With two, show the duplicate explicitly and let Josh switch which variant gets it. With one, assign it all three. For triceps the synchronized extension gets the extra set by default. Legs has its own rule. Squats and alternating lunges each get two sets when selected. Choosing just squats yields two squat sets.
4. Record required equipment, load basis, counting convention, setup cue, starting phase, movement cues, and structured rank per catalog variant. Filter against **today’s** equipment before allocating. Removing just the chin-up and dip bars still leaves all ten MVP movements available. Squats and lunges default to bodyweight, with dumbbells available as an option when selected in today’s equipment. An unavailable upper-body group offers **Edit equipment** or **Remove group**. Recompute affected slots and preserve compatible entries when gear or exercises change. Continue once there is at least one selected group and each selected group has a valid allocation.
5. Allow groups to be reordered and eligible movements to be included or omitted. Persist the in-progress setup. Reopening returns to the picker with the draft available. In Stage 2, **Done** returns to the picker. Stage 3 connects this step to **Set weights**. A saved live workout or unsubmitted review takes precedence once Stage 4 exists.

**Josh’s manual acceptance**

1. Select Study and inspect the equipment row. Chin-up and dip bars are off. Turn off the bench for today, then start a fresh setup using the saved preset. The one-workout change has stayed with its draft.
2. Select all four groups with dumbbells available. The allocation is **3 biceps, 3 shoulders, 3 triceps, 4 legs**. Switch the extra triceps set to alternating. The total stays 13.
3. Deselect the dumbbells for today. The app explains which upper-body choices need them, offers bodyweight squats and lunges, and still lists the dumbbells in your owned inventory.

## Stage 3 — Set loads, choose a mode, and preview the workout

**Deliverable.** The review shows the exact sequence and estimated duration, with the correct side count and dumbbell load for each physical set. In Stage 3, **Done** returns to weights and reps. Stage 4 connects this screen to workout playback.

1. Use one row per selected variant with its allocated sets shown underneath. Display **25 lb each**, **25 lb · one shared dumbbell**, or **Bodyweight**, as appropriate. Use 5 lb steps within the actual dial range. Allow explicit first-use weight entry while the limits are unknown. Bodyweight has an empty numeric load. Default every new working target to eight, labeled **8 per side** for alternating work. Allow per-set edits.
2. Prefill the last planned weight for each exercise variant and load basis. Save the weight and rep targets as soon as the user starts the workout. Prefill rep targets for matching sets at that weight. Use submitted history for other previously performed settings and eight reps for a new target. Preserve edits made to the current draft. Use the most recent submitted actual load to show last use, time at that load, and number of workouts. First use reads **First workout**. Stage 5 supplies recorded history and Stage 6 adds progression proposals.
3. Allocate physical sets once. Give each a stable ID, group slot, occurrence within its variant, target, counting convention, and load. **Structured** plays groups in their selected order and exercises in catalog order within each group, keeping repeated sets of one movement together. Biceps naturally runs synchronized curl → alternating supinating curl → alternating hammer curl. Squats run twice before the two alternating lunges.
4. **Random** samples the allocated sets across groups. Draw from the remaining set entries. If the draw repeats the previous variant and alternatives exist, redraw once and accept the result. This favors switching while allowing the occasional surprising repeat. Different variants of the same muscle group are always eligible, regardless of load. An opening such as hammer curl → squat → alternating shoulder press → supinating curl is valid. For the chosen variant, consume its next numbered occurrence so its targets stay attached. Persist the draw across review, pause, and relaunch. Regenerate on a deliberate change to the plan or mode.
5. Estimate duration as 120 seconds + total movement cycles × 4.5 seconds + 45 seconds × the number of gaps between working sets. A synchronized set of eight is **36 seconds**. An alternating set of eight per side is **16 cycles, 72 seconds**. The default biceps workout takes **6:30** including two rests. All four groups with the default allocations and eight reps take **23:00** including twelve rests. Both modes use the same total work.
6. On review show the first lift, load, set count, duration, and an expandable order. Compute the upcoming equipment instruction from the previous planned setup. A shared-dumbbell set changes one handle, and a bodyweight set carries the last dial positions forward. Use a direct instruction such as **Set both to 20 lb** when the previous setting is unknown.

**Josh’s manual acceptance**

1. Prepare biceps with all three variants at eight. The preview shows three sets, two **8 per side** labels, and **6:30** in either mode.
2. Choose Structured for biceps and legs. The three curl sets stay together, then the two squats and two lunges follow with their own targets.
3. Choose Random, leave review, and return without editing. The order is preserved. Each of the seven allocated sets appears once. Repeated leg sets retain their first and second targets.

## Stage 4 — Play the warm-up, pace resistance work, and recover interruptions

**Deliverable.** From Start until final review, the workout advances hands-free with visual cues, a fixed rhythm, and an accurate pause log.

1. **Start and warm-up draw.** Atomically consume the reviewed draft and create one active session. Draw eight distinct movements from the library below, independently of Structured or Random mode. Draw two from each focus, draw two more from the remaining entries, then shuffle the eight. Save their actual order before starting the clock. The same session always resumes with the same warm-up and working-set queue.
2. **Warm-up display.** Play each entry for exactly **15 seconds**, advancing without a gap for **2:00 total**. Make the current movement, one-line invitation, and segment countdown prominent. Show **3 of 8**, total time remaining, and a fixed **First lift** strip with exercise, weight, and reps. Use small, in-place movements that Josh and Grayson can act out together with the dumbbells set aside.

   | Focus | Warm-up | On-screen invitation |
   | --- | --- | --- |
   | Upper body | Bubble Pop | Reach up and pop make-believe bubbles, one hand at a time. |
   | Upper body | Bird School | Spread your wings and flap like a bird learning to fly. |
   | Upper body | Rainbow Painter | Paint a big rainbow in the air from side to side. |
   | Upper body | Otter Paddle | Paddle your paws as if you’re floating down a stream. |
   | Upper body | Train Whistle | Take turns pulling imaginary whistle cords overhead. |
   | Upper body | Window Washer | Draw circles on an imaginary window with both hands. |
   | Lower body | Riverdance Feet | Tap your heels and toes to your own little tune. |
   | Lower body | Pony Gallop | Take little galloping steps on the spot. |
   | Lower body | Penguin Parade | Waddle a few tiny steps each way. |
   | Lower body | Puddle Patrol | Step over pretend puddles, changing feet each time. |
   | Lower body | Moon Boots | March as if your boots are full of moon dust. |
   | Lower body | Tiptoe Mouse | Creep on the spot as quietly as a mouse. |
   | Whole body | Robot Parade | March and swing your bent robot arms. |
   | Whole body | Firefly Catch | Step sideways and reach for a glowing firefly. |
   | Whole body | Jellyfish Wiggle | Sway side to side and let your arms float along. |
   | Whole body | Rocket Launch | Bend a little, then stand tall and reach for space. |
   | Whole body | Dinosaur March | Take small dinosaur steps and swing your tiny arms. |
   | Whole body | Row the Boat | Rock from foot to foot and pull imaginary oars. |
   | Whole body | Pirate Lookout | March while shading your eyes to spot the shore. |
   | Whole body | Elephant Walk | Step in place and swing an arm like a trunk. |

3. **Resistance player.** Use one Swift state owner for warm-up segment → working set → rest → next set → review. Fill the screen from bottom to top for **1,500 ms** during the lift, then drain for **3,000 ms** during the lower. For a movement that lowers first, such as a squat or lunge, start full and drain first. Both meters follow the background in a synchronized set, with **Up** or **Down** above the centered rep count. An alternating set moves just the active side’s meter and shows **Left** or **Right** above the count. Count a rep only after a complete movement cycle. Alternating movements start left and switch sides after each cycle.
4. **Rest.** Default to **45 seconds** between working sets, including repeated sets of the same exercise. Show the next exercise name with a single weight and reps line such as **10 lbs | 8 reps**. **Ready** above **Pause** shortens the current rest to ten seconds remaining and becomes disabled for the final countdown. Record the time actually spent resting. From **10** through **1**, give the large digits one brief visual pulse per second. Keep the background steady and numerals readable. Under Reduce Motion use steady emphasized digits. The final set opens Review immediately.
5. **Timing and recovery.** Use `ContinuousClock` elapsed time for phase boundaries and `TimelineView` to draw. Frame rate never determines the rep count. Keep the display awake during active playback. A manual pause freezes the current warm-up segment, rep side and phase, or rest countdown. Locking the phone, taking a call, or leaving the active scene opens one automatic interruption. Resume explicitly from the stored offset and restore normal screen-idle behavior on pause and exit. [Swift ContinuousClock](https://developer.apple.com/documentation/swift/continuousclock) · [SwiftUI scene lifecycle](https://developer.apple.com/documentation/swiftui/scenephase) · [UIKit idle timer](https://developer.apple.com/documentation/uikit/uiapplication/isidletimerdisabled)
6. Checkpoint segment and phase changes, completed movement cycles, pause edges, and countdowns periodically. Store elapsed durations across launches. On unexpected termination, reopen paused at the last durable position and label the unobserved gap as estimated. A pause already open keeps its original reason. During a working set, **Finish Set** saves the completed cycles at the time of the tap and moves straight to the next rest or final review. The paused **Finish set early** action uses the frozen rep count. **End workout** closes any open pause and marks future sets unreached. Save the ending review locally and restore it on relaunch. If saving fails, keep the workout in place and offer **Retry save**. Provide one **Log workout** action in Review. Stage 5 adds editable actuals and the history screens.

**Josh’s manual acceptance**

1. Start a disposable biceps workout with the phone on its stand. Eight distinct 15-second prompts fill two minutes. The first lift and weight stay visible while the prompts change.
2. Watch a synchronized curl and then an alternating set. The first shows one rep per cycle. The second goes left 1, right 1 through left 8, right 8. Rest lasts 45 seconds, shows the next load, and pulses the last ten numbers.
3. Pause halfway through a right-arm rep, then resume. The same side and phase continue. Switch apps during rest and reopen. The session waits for Resume with the same next set. The final rep takes you straight to Review.

## Stage 5 — Log once, edit actuals, and see where the time went

**Deliverable.** Josh can put down the weights, change just the exceptions, and submit the whole workout in one action.

Workouts already logged in Stage 4 carry forward with their paced reps and planned weight as their initial actuals. They can be corrected in History.

1. Keep the plan, paced cycles, and submitted actuals distinct. Fully paced sets open in Review prefilled with the planned weight and reps. An early-ended set starts with its completed cycles, including separate left/right counts where relevant. A future set is marked **Unreached**. Show an uncertain recovery segment for review. During warm-up, working sets, pauses, and rests, the player handles timing and equipment cues. All performance confirmation happens on the final Review screen.
2. Group review rows by exercise, retaining their original set IDs even after a Random workout. Allow inline changes to weight and reps for each set, actual left/right counts for alternating work, and **Skipped**. Preserve zero, skipped, and unreached distinctly. **Log workout** submits all prefilled and edited results in one local save, including a workout ended early. Closing Review preserves its draft. Offer **Discard workout** in Review when fewer than 25% of the planned exercises have reached their rep targets on every planned set. After confirmation, clear the pending session and its review edits in one save and return to setup. Count only submitted workouts in history, levels, and progression. Later corrections from History update the record’s revision and recompute derived results.
3. History lists date, groups, mode, sets performed, and elapsed time. In detail, show actuals beside planned targets, warm-up, working and rest durations, and each pause’s reason and duration. Show manual count and total, such as **2 pauses · 1:15**, with automatic interruptions listed separately. Freeze total elapsed time at the last rep or explicit end. Time spent reviewing belongs outside workout duration.
4. To compute **time at this weight**, walk submitted positive-rep results in performance order for the same variant and load basis. From its latest actual weight, find the start of the current uninterrupted run at that weight. Count calendar days and distinct workout IDs. A workout that omitted the exercise supplies no new observation. Returning from 30 lb to 25 lb begins a new 25 lb period. A draft weight alone never starts a new period.
5. For example, synchronized curls at 25 lb on June 1, 6, and 12 read **25 lb each · 2 weeks at this weight · 3 workouts · Last used Jun 12** on June 15. Alternating hammer curls maintain their own history. A synchronized extension with one shared dumbbell also has a distinct load history from one dumbbell in each hand.

**Josh’s manual acceptance**

1. Complete a workout without touching the phone. Review opens with the paced results prefilled. Change one alternating curl from eight per side to left eight/right six, change its weight, and tap **Log workout**. History shows those actuals beside the original plan.
2. In a disposable session, pause manually and resume, switch away and resume, then pause again and end early. Review preserves completed work. After submission, History shows two manual pauses, one automatic interruption, and the unreached sets.
3. Start the next draft. Each curl variant prefills the weight set when it was last planned in a started workout. Correct a disposable historical entry and revisit setup. **Last used** reflects the correction, and the weight field shows today’s target.

## Stage 6 — Guide double progression and celebrate exercise levels

**Deliverable.** Josh sees how long each movement has been at its current weight, can accept or defer its next step every two weeks, and can compare levels across exercises. Fourteen days is a reminder to consider a change. A longer plateau is a valid training history.

1. **Group targets.** For a three-set group, use the preferred sequence **8/8/8 → 10/8/8 → 10/10/8 → 12/10/8 → 12/12/8**. The numbers correspond to the three allocated group slots in **Structured** order, including when Random plays them in a different order. Use the first unmet step to highlight the matching individual proposal when that movement is due. For biceps at 8/8/8, highlight **Synchronized curl · 8 → 10**. Accepting just this change gives 10/8/8 across the three curl variants. If Josh’s allocation or working targets differ from the template, show the valid individual proposals and preview their actual effect on the group.
2. **Individual proposals.** Implement one Swift calculator keyed by exercise variant and load basis. Pick the ladder for the number of sets that movement actually has in this plan. Evaluate complete submitted performances at the current working weight and matching allocation within the current period at that load. Find the highest rung met or exceeded across all of that variant’s assigned sets in a single workout. Offer its next rung or, at the top, its next weight. Use the lower of left/right actuals for an alternating set. An ended-early workout can supply a complete result for a movement finished before the interruption.

   | Sets assigned to this exercise | Rep steps for its own check-in | Actuals that qualify it for a weight offer |
   | --- | --- | --- |
   | One, e.g. alternating hammer curl | 8 → 10 → 12 | At least 12, on both sides if alternating |
   | Two, e.g. squats, lunges, or the duplicated triceps variant | 8/8 → 10/8 → 10/10 → 12/10 → 12/12 | At least 12 on both sets |
   | Three, when Josh assigns the whole group to one variant | 8/8/8 → 10/8/8 → 10/10/8 → 12/10/8 → 12/12/8 | At least 12 on each of the first two sets and at least 8 on the third |

   The group sequence guides which exercise to try progressing first. Each load offer uses that exercise’s own performance. If three different curl variants log **12, 12, and 8** at their respective weights, the group reached its target. The first two can each receive their own +5 lb offer. The hammer curl at eight can try ten per side. Repeating an exercise after changing the allocation establishes evidence for the new set count. Its prior load history and earned level carry forward.

3. **Fourteen-day check-in, included in MVP.** Each exercise uses the same 14-calendar-day interval, starting from its first submitted performance. On the next setup that includes a due exercise, show one compact list with a row per due variant, its last results, and the exact proposed change. Use **Yes, use 10 reps** or **Yes, use 30 lb** and **Keep for now**. Yes applies the adjustment to today’s assigned sets immediately. A weight increase moves to the next 5 lb setting and resets that exercise’s sets to eight. Keep preserves its targets. Josh can continue setup with unanswered rows. No decision is needed while lifting.
4. Persist decisions in the draft so navigating back keeps the answers. On **Log workout**, commit answered check-ins with the session. Calculate the next check as 14 calendar days after the most recent of the baseline, an answered check-in, or an earned weight increase. Abandoning a draft leaves the prior schedule in effect. Track the **last performance gain** date independently. Credit an achieved rung early and surface an earned weight offer in setup as soon as it qualifies. If the last target was missed, default to keeping it and leave reps editable. At the top dial setting, show **Top setting reached**. For bodyweight, offer the next rep step or **Rep goal met**. When a dumbbell limit is unknown, let Josh enter it before applying an increase.
5. **Levels and plateaus.** The first submitted positive performance establishes **Level 1** at its actual load. Award one further level for a working weight above the previous earned high when Josh records at least eight reps on every assigned set at the new load, both sides where applicable. A direct jump over a dial position earns one observed increase. A temporary lighter day or returning to an earlier best preserves the earned level. An accepted suggestion changes the draft. The submitted performance earns the level. Recompute from dated logs after a correction. Bodyweight work can earn rep milestones. Track a separately loaded version on its own scale.
6. On setup, show one cue such as **Check-in due · 3 weeks at 35 lb**. In exercise history, show a dated list of weights and reps, date of last improvement, time at this weight, and level. Compare rep gains against the exercise’s best total at the same weight and set count using the per-side rule above. A rep gain can precede a full ladder step. In the workout summary, celebrate an earned level once with a short line such as **Synchronized curl · Level 4 · 40 lb each**. Keep each variant named when comparing curls and shoulder presses.

| Example | What Josh sees |
| --- | --- |
| June 1, first submitted curls, all three variants at eight | Baselines for the three variants. Their first check-ins are due June 15. |
| June 15, accept 10 for synchronized curls and keep the other two at eight | The draft becomes 10/8/8. Logging it schedules the answered check-ins for June 29. |
| A later session logs one alternating set at left 12/right 10 | History shows both values. Ten per side is the comparable result for progression. |
| Synchronized curls have qualified at 25 → 30 → 35 → 40 lb each | Curls show Level 4. A shoulder press still at its initial weight shows Level 1. A lighter curl day preserves the earned Level 4. |

**Josh’s manual acceptance**

1. Log a first disposable workout. Each performed variant shows its own Level 1, working weight, and a check-in date two weeks later.
2. When a check-in is due, accept a rep increase for one curl and keep another where it is. The review shows only the chosen change. Log it and check the next review date and the independently recorded date of last gain.
3. On a disposable log with an eligible heavier dial setting, submit 12/12/8 for one variant allocated three sets. Accept the offered +5 lb in setup. Targets reset to eight. Its level advances when you log the qualifying heavier performance.

## Stage 7 — Save through Render and Neon with a small offline fallback

**Deliverable.** With the API configured, logging normally saves to the phone and uploads immediately. A lost connection during a workout leaves one recoverable local record that can be sent later.

Deployment and runtime acceptance use the disposable Neon branch and separate Render service described in the README. On an empty installation, **Start backup on this iPhone** enables uploading. **Restore saved workouts** imports History first and applies the remote profile when **Restore equipment settings** is selected.

1. Host Express as a **Render Web Service**. Listen on `0.0.0.0` and Render’s `PORT`, set the health path to `/health/live`, and document the Node workspace’s install/build and start commands for Josh’s deployment. Use the service’s HTTPS URL on the iPhone. Store the personal bearer token and pooled Neon `DATABASE_URL` as service secrets. Use a direct `MIGRATION_DATABASE_URL` for explicit numbered migrations. Document creating a Neon project and selecting a disposable branch for first use. [Render web services](https://render.com/docs/web-services) · [Render environment variables](https://render.com/docs/configure-environment-variables) · [Neon connection guide](https://neon.com/docs/get-started/connect-neon)
2. Add `workouts`, a single-owner `profile`, and migration bookkeeping in Postgres. One workout row holds its UUID, document schema version, revision, start time, and a JSONB snapshot including both queues, actuals, pauses, and answered check-ins. Index by start time and ID. Store equipment settings and room presets in the profile. Rebuild levels and progression from submitted workout data after restore.
3. Add **Settings → Backup** for the Render URL and personal token. Store the token in Keychain. Authenticate data routes, validate IDs, versions, counts, side convention, and loads, and use parameterized SQL. Keep credentials and workout payloads out of request logs. [Apple Keychain services](https://developer.apple.com/documentation/security/keychain-services)
4. Expose `PUT /v1/workouts/:id` for a whole submitted record, `GET /v1/workouts` with a stable cursor, `GET /v1/workouts/:id` for restore, and `GET/PUT /v1/profile` for settings. Use the same ID for every retry. Under the single-writing-phone assumption, atomically accept a newer revision or acknowledge an identical replay. Return a conflict for stale or inconsistent content and preserve the local copy.
5. Reuse the existing local save. Track `revision` and `uploadedRevision` on that same record. Attempt upload at submission, retry outstanding records on the next foreground or **Sync now**, and mark only the acknowledged revision uploaded. Backfill existing sessions when Josh connects Render. Show **On this iPhone**, **Waiting to upload**, or **Backed up**. Surface a rejected credential or revision conflict in Backup settings with the local workout still accessible.
6. On an empty replacement installation, offer **Restore saved workouts** before uploading default settings. Fetch by stable workout ID, restore settings with Josh’s assent, and derive history and levels from the logs. Keep an unfinished workout checkpoint on the training phone. Josh can use the complete local workout after accepting Stage 6. Mark remote recovery user-confirmed after restoring from a disposable Neon branch.

**Josh’s manual acceptance**

1. Use the README to connect a disposable Neon branch and Render service to a simulator or spare device. Log a workout. History shows **Backed up**.
2. Take that device offline, finish and log another workout, and reopen it from History. Reconnect and tap **Sync now** twice. Both workouts are present once.
3. Restore into a second empty simulator installation from the disposable branch. The randomized workout order, actual side counts, pauses, equipment settings, next check-in dates, and earned levels match the saved history.

## Stretch goals after MVP

- **Fast and slow exercise families.** Add push-ups, bicycles, glute bridges, bird dogs, and dead bugs with distinct variant IDs and records. Fast push-ups are **as many reps as possible in 30 seconds**, with the count entered at final review. Slow push-ups are a counted set with **5 seconds down and 5 seconds up**. Define the corresponding fast interval, slow tempo, and side-count rules for each remaining movement when adding it.
- **Audio and haptics.** Add optional sounds, transition haptics, sound effects, and workout music after the visual player is accepted.
