import { z } from "zod";

export const workoutID = z.uuid();
export const revision = z.int().min(1).max(2_147_483_647);
const nonnegative = z.int().nonnegative();
const positive = z.int().positive();
const swiftDate = z.number().min(-978_307_200).max(252_423_993_599);
const label = z.string().trim().min(1).max(240);
const exerciseID = z.string().regex(/^[a-z0-9-]{1,100}$/);
const equipment = z.enum([
  "dumbbells",
  "pushUpBars",
  "abRoller",
  "chinUpBar",
  "dipBars",
  "adjustableBench",
]);
const equipmentList = z
  .array(equipment)
  .max(6)
  .refine(unique)
  .transform((items) => items.sort());
const muscleGroup = z.enum(["biceps", "shoulders", "triceps", "legs"]);
const basis = z.enum(["bodyweight", "perDumbbell", "sharedDumbbell"]);

function unique<T>(items: T[]) {
  return new Set(items).size === items.length;
}

function dialIsValid(dial: { lightest: number; heaviest: number }) {
  return (
    dial.heaviest > dial.lightest && (dial.heaviest - dial.lightest) % 500 === 0
  );
}

export const profileDocument = z
  .strictObject({
    schemaVersion: z.literal(1),
    ownedEquipment: equipmentList,
    studyEquipment: equipmentList,
    progressionTimeZoneID: z
      .string()
      .min(1)
      .max(100)
      .refine((id) => {
        try {
          new Intl.DateTimeFormat("en", { timeZone: id });
          return true;
        } catch {
          return false;
        }
      }),
    dial: z
      .strictObject({ lightest: positive, heaviest: positive })
      .refine(dialIsValid)
      .optional(),
  })
  .refine((profile) =>
    profile.studyEquipment.every((item) =>
      profile.ownedEquipment.includes(item),
    ),
  );

const setID = z.strictObject({ workoutID, exerciseID, occurrence: positive });
const plannedSet = z
  .strictObject({
    id: setID,
    group: muscleGroup,
    groupSlot: positive,
    exerciseName: label,
    reps: positive,
    counting: z.enum(["synchronized", "bilateral", "perArm", "perLeg"]),
    loadBasis: basis,
    loadHundredths: positive.optional(),
    setupCue: label,
    startingPhase: z.enum(["lift", "lower"]),
    liftCue: label,
    lowerCue: label,
  })
  .refine(
    (set) =>
      (set.loadBasis === "bodyweight") === (set.loadHundredths === undefined),
  );

const phase = z.union([
  z.strictObject({ equipmentSetup: z.strictObject({}) }),
  z.strictObject({ warmUp: z.strictObject({ _0: nonnegative }) }),
  z.strictObject({ firstSetReady: z.strictObject({}) }),
  z.strictObject({ working: z.strictObject({ _0: nonnegative }) }),
  z.strictObject({ rest: z.strictObject({ next: positive }) }),
]);
const timing = z.strictObject({
  warmUpMilliseconds: positive,
  liftMilliseconds: positive,
  lowerMilliseconds: positive,
  restMilliseconds: positive,
});
const checkIn = z.strictObject({
  exercise: z.strictObject({ exerciseID, basis }),
  setCount: z.int().min(1).max(3),
  answeredAt: swiftDate,
  choice: z.enum(["advance", "keep"]),
});
const planSchema = z.strictObject({
  id: workoutID,
  mode: z.enum(["structured", "random"]),
  room: z.enum(["allEquipment", "study"]),
  equipment: equipmentList,
  groups: z.array(muscleGroup).min(1).max(4).refine(unique),
  structuredSets: z.array(plannedSet).min(1).max(100),
  order: z.array(setID).min(1).max(100),
  timing,
  estimatedMilliseconds: positive,
  checkIns: z.array(checkIn).max(100).optional(),
});
const sessionSchema = z.strictObject({
  schemaVersion: z.literal(1),
  plan: planSchema,
  warmUp: z
    .array(
      z.strictObject({
        id: exerciseID,
        focus: z.enum(["upperBody", "lowerBody", "wholeBody"]),
        name: label,
        cue: label,
      }),
    )
    .length(8),
  startedAt: swiftDate,
  endedAt: swiftDate,
  phase: z.strictObject({ review: z.strictObject({}) }),
  phaseElapsed: z.literal(0),
  lastCheckpointAt: swiftDate,
  preparationElapsed: nonnegative.optional(),
  warmUpElapsed: nonnegative,
  workElapsed: nonnegative,
  restElapsed: nonnegative,
  pacedSets: z
    .array(
      z.strictObject({
        id: setID,
        completedCycles: nonnegative,
        endedEarly: z.boolean(),
        performedAt: swiftDate,
      }),
    )
    .max(100),
  pauses: z.array(
    z.strictObject({
      id: workoutID,
      reason: z.enum([
        "manual",
        "interruption",
        "estimatedInterruption",
        "storage",
      ]),
      phase,
      startedAt: swiftDate,
      endedAt: swiftDate,
      durationMilliseconds: nonnegative,
    }),
  ),
  endedEarly: z.boolean(),
});

const actual = z.union([
  z.strictObject({
    performed: z.strictObject({
      _0: z.strictObject({
        weightHundredths: positive.optional(),
        reps: nonnegative,
        rightReps: nonnegative.optional(),
      }),
    }),
  }),
  z.strictObject({ skipped: z.strictObject({}) }),
  z.strictObject({ unreached: z.strictObject({}) }),
]);
type SetID = z.infer<typeof setID>;
type PlannedSet = z.infer<typeof plannedSet>;
type Actual = z.infer<typeof actual>;

function setKey(id: SetID) {
  return `${id.workoutID.toLowerCase()}:${id.exerciseID}:${id.occurrence}`;
}

function alternates(set: PlannedSet) {
  return set.counting === "perArm" || set.counting === "perLeg";
}

function matchesActual(result: Actual, set: PlannedSet, reached: boolean) {
  if ("unreached" in result) return !reached;
  if (!reached) return false;
  if ("skipped" in result) return true;
  const performance = result.performed._0;
  return (
    (set.loadBasis === "bodyweight") ===
      (performance.weightHundredths === undefined) &&
    alternates(set) === (performance.rightReps !== undefined)
  );
}

export const workoutDocument = z
  .strictObject({
    schemaVersion: z.literal(1),
    session: sessionSchema,
    actuals: z.array(z.union([setID, actual])).max(200),
  })
  .transform((document, context) => {
    const { session, actuals } = document;
    const { plan } = session;
    const sets = new Map(
      plan.structuredSets.map((set) => [setKey(set.id), set]),
    );
    const ordered = plan.order.map(setKey);
    const reached = session.pacedSets.map(({ id }) => setKey(id));
    const validQueue =
      sets.size === plan.structuredSets.length &&
      plan.structuredSets.every(
        (set) =>
          set.id.workoutID.toLowerCase() === plan.id.toLowerCase() &&
          plan.groups.includes(set.group),
      ) &&
      ordered.length === sets.size &&
      unique(ordered) &&
      ordered.every((key) => sets.has(key));

    const validPlayback =
      unique(session.warmUp.map((move) => move.id)) &&
      unique(session.pauses.map((pause) => pause.id)) &&
      session.pauses.every(({ phase }) => {
        if ("warmUp" in phase) return phase.warmUp._0 < session.warmUp.length;
        if ("working" in phase) return phase.working._0 < ordered.length;
        if ("rest" in phase) return phase.rest.next < ordered.length;
        return true;
      }) &&
      session.pacedSets.every((paced, index) => {
        const set = sets.get(reached[index]);
        return (
          set !== undefined &&
          reached[index] === ordered[index] &&
          paced.completedCycles <= set.reps * (alternates(set) ? 2 : 1)
        );
      }) &&
      (session.endedEarly || reached.length === ordered.length);

    const checkIns = plan.checkIns ?? [];
    const validCheckIns =
      unique(
        checkIns.map(
          ({ exercise }) => `${exercise.exerciseID}:${exercise.basis}`,
        ),
      ) &&
      checkIns.every(
        ({ exercise, setCount }) =>
          plan.structuredSets.filter(
            (set) =>
              set.id.exerciseID === exercise.exerciseID &&
              set.loadBasis === exercise.basis,
          ).length === setCount,
      );

    const pairs = new Map<string, [SetID, Actual]>();
    const reachedKeys = new Set(reached);
    for (let index = 0; index < actuals.length; index += 2) {
      const id = actuals[index];
      const result = actuals[index + 1];
      if (!("workoutID" in id) || result === undefined || "workoutID" in result)
        break;
      const key = setKey(id);
      const set = sets.get(key);
      if (
        !set ||
        pairs.has(key) ||
        !matchesActual(result, set, reachedKeys.has(key))
      )
        break;
      pairs.set(key, [id, result]);
    }

    if (
      !validQueue ||
      !validPlayback ||
      !validCheckIns ||
      pairs.size !== sets.size ||
      pairs.size * 2 !== actuals.length
    ) {
      context.issues.push({
        code: "custom",
        message: "Invalid workout results or playback order",
        input: document,
      });
      return z.NEVER;
    }
    // Swift encodes dictionaries with structured keys as an alternating key/value array.
    return {
      ...document,
      actuals: Array.from(sets.keys()).flatMap((key) => pairs.get(key) ?? []),
    };
  });

export const workoutUpload = z.strictObject({
  revision,
  document: workoutDocument,
});
export const profileUpload = z.strictObject({
  baseRevision: z.int().min(0).max(2_147_483_646),
  document: profileDocument,
});
