/**
 * The SignSpeak course: units → lessons → steps.
 *
 * Every sign a lesson checks with the camera must be one of the dedicated
 * model's 200 glosses (see scripts/verify-lessons.ts). Signs it cannot read,
 * like THANK YOU, HELP, PLEASE, YES, NO or MORE, are left out on purpose:
 * we only grade what the model can actually see.
 *
 * Handshape descriptions are one common way to make each sign. Signs vary
 * by region and signer, so every sign also links to a video dictionary.
 */

export type SignInfo = {
  /** Model gloss, e.g. WHAT1. */
  gloss: string;
  /** What the learner sees, e.g. "what". */
  word: string;
  /** English meaning for quizzes. */
  meaning: string;
  /** Plain-language how-to. */
  how: string;
  /** One extra hint. */
  tip: string;
  /** Video dictionary entry. */
  video: string;
};

export type LessonStep =
  | { kind: "warmup" }
  | { kind: "learn"; sign: string }
  | { kind: "sign"; sign: string; review?: boolean }
  | {
      kind: "quiz";
      /** The sign whose description is shown. */
      sign: string;
      /** Wrong answers (sign glosses). */
      others: string[];
    }
  | {
      kind: "sentence";
      signs: string[];
      english: string;
    };

export type Lesson = {
  id: string;
  title: string;
  blurb: string;
  minutes: number;
  steps: LessonStep[];
};

export type Unit = {
  id: string;
  title: string;
  blurb: string;
  color: "signal" | "trace" | "berry";
  lessons: Lesson[];
};

const video = (word: string) =>
  `https://www.signasl.org/sign/${encodeURIComponent(word)}`;

export const SIGNS: Record<string, SignInfo> = {
  HELLO: {
    gloss: "HELLO",
    word: "hello",
    meaning: "Hello",
    how: "Flat hand, fingertips by the side of your forehead. Move it out and away, like a little salute.",
    tip: "Smile! Facial expression is part of ASL.",
    video: video("hello"),
  },
  NAME: {
    gloss: "NAME",
    word: "name",
    meaning: "Name",
    how: "Make an H with both hands: index and middle fingers out, side by side. Tap the top H on the bottom one twice so they make an X.",
    tip: "Keep it small and in front of your chest.",
    video: video("name"),
  },
  WHAT1: {
    gloss: "WHAT1",
    word: "what",
    meaning: "What?",
    how: "Both hands open, palms up, in front of you. Give them a small shake side to side.",
    tip: "Scrunch your eyebrows. That's how ASL asks a what/why question.",
    video: video("what"),
  },
  FINE1: {
    gloss: "FINE1",
    word: "fine",
    meaning: "Fine",
    how: "Open hand, fingers spread wide. Tap your thumb on your chest.",
    tip: "Two quick taps is plenty.",
    video: video("fine"),
  },
  UNDERSTAND: {
    gloss: "UNDERSTAND",
    word: "understand",
    meaning: "Understand",
    how: "Hold a fist by the side of your forehead, then flick your index finger straight up, like a light bulb turning on.",
    tip: "A little nod sells it.",
    video: video("understand"),
  },
  WANT1: {
    gloss: "WANT1",
    word: "want",
    meaning: "Want",
    how: "Both hands in front of you, palms up, fingers curved like claws. Pull them back toward you.",
    tip: "Think of grabbing something and bringing it close.",
    video: video("want"),
  },
  EAT1: {
    gloss: "EAT1",
    word: "eat",
    meaning: "Eat",
    how: "Bunch your fingertips together and tap them on your lips, twice.",
    tip: "Like you're popping a snack in your mouth.",
    video: video("eat"),
  },
  MORNING: {
    gloss: "MORNING",
    word: "morning",
    meaning: "Morning",
    how: "Lay your other hand in the bend of your elbow. Raise your forearm from flat to upright, palm facing you, like the sun coming up.",
    tip: "Keep both hands in the frame. The sun rises in front of your chest.",
    video: video("morning"),
  },
  NIGHT1: {
    gloss: "NIGHT1",
    word: "night",
    meaning: "Night",
    how: "Hold your other arm flat in front of you. Curve your hand over its wrist and tip it down, like the sun setting.",
    tip: "Slow and smooth beats fast.",
    video: video("night"),
  },
  WORK: {
    gloss: "WORK",
    word: "work",
    meaning: "Work",
    how: "Make two fists, palms down. Tap the wrist of your top fist on the back of the bottom one, twice.",
    tip: "Like knocking, but with your wrist.",
    video: video("work"),
  },
  PAIN: {
    gloss: "PAIN",
    word: "pain",
    meaning: "Pain / hurt",
    how: "Point both index fingers at each other in front of you and twist them in opposite directions.",
    tip: "A wince on your face makes it clear.",
    video: video("pain"),
  },
  HOSPITAL1: {
    gloss: "HOSPITAL1",
    word: "hospital",
    meaning: "Hospital",
    how: "Make an H (index and middle fingers together). Draw a small cross on your upper arm: down, then across.",
    tip: "Turn a little so the camera can see your arm.",
    video: video("hospital"),
  },
  FINISH: {
    gloss: "FINISH",
    word: "finish",
    meaning: "Finished / done",
    how: "Hold up both open hands, palms facing you. Flip them out so your palms face away.",
    tip: "One crisp flip. It's also how ASL says \"already\".",
    video: video("finish"),
  },
};

export const COURSE: Unit[] = [
  {
    id: "hi",
    title: "Say hi",
    blurb: "Greetings and your very first sentence.",
    color: "signal",
    lessons: [
      {
        id: "hi-1",
        title: "Hello there",
        blurb: "hello · name · what",
        minutes: 3,
        steps: [
          { kind: "warmup" },
          { kind: "learn", sign: "HELLO" },
          { kind: "sign", sign: "HELLO" },
          { kind: "learn", sign: "NAME" },
          { kind: "sign", sign: "NAME" },
          { kind: "quiz", sign: "NAME", others: ["HELLO", "WHAT1"] },
          { kind: "learn", sign: "WHAT1" },
          { kind: "sign", sign: "WHAT1" },
          { kind: "quiz", sign: "HELLO", others: ["NAME", "WHAT1"] },
          {
            kind: "sentence",
            signs: ["HELLO", "NAME", "WHAT1"],
            english: "Hi! What's your name?",
          },
        ],
      },
      {
        id: "hi-2",
        title: "All good",
        blurb: "fine · understand",
        minutes: 3,
        steps: [
          { kind: "sign", sign: "HELLO", review: true },
          { kind: "learn", sign: "FINE1" },
          { kind: "sign", sign: "FINE1" },
          { kind: "learn", sign: "UNDERSTAND" },
          { kind: "sign", sign: "UNDERSTAND" },
          { kind: "quiz", sign: "UNDERSTAND", others: ["FINE1", "NAME"] },
          { kind: "quiz", sign: "FINE1", others: ["HELLO", "UNDERSTAND"] },
          {
            kind: "sentence",
            signs: ["HELLO", "FINE1"],
            english: "Hi, I'm good!",
          },
        ],
      },
    ],
  },
  {
    id: "everyday",
    title: "Everyday words",
    blurb: "Food, time of day and work.",
    color: "trace",
    lessons: [
      {
        id: "everyday-1",
        title: "Snack time",
        blurb: "want · eat",
        minutes: 3,
        steps: [
          { kind: "learn", sign: "WANT1" },
          { kind: "sign", sign: "WANT1" },
          { kind: "learn", sign: "EAT1" },
          { kind: "sign", sign: "EAT1" },
          { kind: "quiz", sign: "EAT1", others: ["WANT1", "FINE1"] },
          { kind: "quiz", sign: "WANT1", others: ["EAT1", "NAME"] },
          {
            kind: "sentence",
            signs: ["WANT1", "EAT1"],
            english: "I want to eat.",
          },
        ],
      },
      {
        id: "everyday-2",
        title: "Day and night",
        blurb: "morning · night · work",
        minutes: 4,
        steps: [
          { kind: "learn", sign: "MORNING" },
          { kind: "sign", sign: "MORNING" },
          { kind: "learn", sign: "NIGHT1" },
          { kind: "sign", sign: "NIGHT1" },
          { kind: "quiz", sign: "NIGHT1", others: ["MORNING", "WORK"] },
          { kind: "learn", sign: "WORK" },
          { kind: "sign", sign: "WORK" },
          { kind: "quiz", sign: "WORK", others: ["EAT1", "NIGHT1"] },
          {
            kind: "sentence",
            signs: ["MORNING", "WORK"],
            english: "I work in the morning.",
          },
        ],
      },
    ],
  },
  {
    id: "sentences",
    title: "Short sentences",
    blurb: "Put it all together.",
    color: "berry",
    lessons: [
      {
        id: "sentences-1",
        title: "Not feeling great",
        blurb: "pain · hospital",
        minutes: 3,
        steps: [
          { kind: "learn", sign: "PAIN" },
          { kind: "sign", sign: "PAIN" },
          { kind: "learn", sign: "HOSPITAL1" },
          { kind: "sign", sign: "HOSPITAL1" },
          { kind: "quiz", sign: "HOSPITAL1", others: ["PAIN", "WORK"] },
          {
            kind: "sentence",
            signs: ["PAIN", "HOSPITAL1"],
            english: "I'm hurt. I need a hospital.",
          },
        ],
      },
      {
        id: "sentences-2",
        title: "All done",
        blurb: "finish · review",
        minutes: 4,
        steps: [
          { kind: "learn", sign: "FINISH" },
          { kind: "sign", sign: "FINISH" },
          { kind: "quiz", sign: "FINISH", others: ["WORK", "UNDERSTAND"] },
          {
            kind: "sentence",
            signs: ["WORK", "FINISH"],
            english: "Work's done!",
          },
          { kind: "sign", sign: "EAT1", review: true },
          {
            kind: "sentence",
            signs: ["HELLO", "WANT1", "EAT1"],
            english: "Hi, I want to eat.",
          },
        ],
      },
    ],
  },
];

export const ALL_LESSONS = COURSE.flatMap((unit) => unit.lessons);

export function findLesson(id: string) {
  for (const unit of COURSE) {
    const index = unit.lessons.findIndex((lesson) => lesson.id === id);
    if (index >= 0) return { unit, lesson: unit.lessons[index], index };
  }
  return null;
}

/** The lesson after this one, across units. */
export function nextLessonId(id: string) {
  const index = ALL_LESSONS.findIndex((lesson) => lesson.id === id);
  return index >= 0 ? (ALL_LESSONS[index + 1]?.id ?? null) : null;
}

/** Steps that earn XP when passed. */
export function xpForStep(step: LessonStep) {
  if (step.kind === "sentence") return 15;
  if (step.kind === "sign") return 10;
  if (step.kind === "quiz") return 5;
  return 0;
}

export const HEARTS_PER_LESSON = 3;
