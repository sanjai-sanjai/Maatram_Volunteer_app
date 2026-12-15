// The mission as a strict sequence: every state says what must be true before it can be entered.
export const STATES = ['NOT_STARTED', 'CHARACTER_SELECTED', 'INTRO_COMPLETED', 'TEAM_LOCATED', 'TEAM_DIALOGUE_COMPLETED', 'PENDRIVE_COLLECTED', 'SCHOOL_ENTERED', 'HEADMASTER_LOCATED', 'HEADMASTER_PERMISSION_GRANTED', 'CLASSROOM_LOCATED', 'TEACHER_PERMISSION_GRANTED', 'PRESENTATION_SETUP', 'PENDRIVE_CONNECTED', 'PRESENTATION_IN_PROGRESS', 'PRESENTATION_COMPLETED', 'STUDENT_QA_COMPLETED', 'PENDRIVE_RECOLLECTED', 'SCHOOL_VISIT_COMPLETED', 'SCHOOL_EXITED', 'IMPACT_CINEMATIC_COMPLETED', 'MISSION_COMPLETED', 'PRIORITY_PASS_REQUESTED'] as const;
export type State = (typeof STATES)[number];
export type Character = 'male' | 'female';

export interface Answer { tries: number }
export interface Save {
  v: 1; game: string; state: State; char: Character | null; bag: string[]; plugged: boolean; permits: string[];
  slide: number; slides: number[]; heard: number[]; answers: Record<string, Answer>; intro: number; done: string[]; started: string; updated: string; completed: string | null; pos?: [number, number, number, number];
}
export const SLIDES = 10, QUESTIONS = 5;
export const fresh = (game: string): Save => ({ v: 1, game, state: 'NOT_STARTED', char: null, bag: [], plugged: false, permits: [], slide: 0, slides: [], heard: [], answers: {}, intro: 0, done: [], started: new Date().toISOString(), updated: new Date().toISOString(), completed: null });
export const rank = (s: State) => STATES.indexOf(s);

const NEED: Partial<Record<State, (s: Save) => string | null>> = {
  CHARACTER_SELECTED: (s) => (s.char ? null : 'Choose a character first.'),
  SCHOOL_ENTERED: (s) => (s.bag.includes('pendrive') ? null : 'Collect the pendrive first.'),
  CLASSROOM_LOCATED: (s) => (s.permits.includes('headmaster') ? null : "The Headmaster's permission is missing."),
  PRESENTATION_SETUP: (s) => (s.permits.includes('teacher') ? null : "The teacher's permission is missing."),
  PENDRIVE_CONNECTED: (s) => (s.plugged ? null : 'Presentation pendrive is missing.'),
  PRESENTATION_COMPLETED: (s) => (new Set(s.slides).size === SLIDES ? null : 'Some slides have not been shown.'),
  STUDENT_QA_COMPLETED: (s) => (Object.keys(s.answers).length === QUESTIONS ? null : 'Some questions are not answered.'),
  PENDRIVE_RECOLLECTED: (s) => (s.bag.includes('pendrive') && !s.plugged ? null : 'Collect the pendrive first.'),
};

export class Quest {
  constructor(public save: Save, private changed: (s: Save) => void = () => {}) {}
  get state() { return this.save.state; }
  at(s: State) { return rank(this.save.state) >= rank(s); }
  /** Moves one step forward. Never skips, never repeats. */
  to(next: State): void {
    if (rank(next) !== rank(this.save.state) + 1) throw new Error(`Cannot go from ${this.save.state} to ${next}`);
    const why = NEED[next]?.(this.save);
    if (why) throw new Error(why);
    this.save.state = next;
    this.touch();
  }
  touch() { this.save.updated = new Date().toISOString(); this.changed(this.save); }
  /** False when it is already in the bag, so nothing is ever given twice. */
  take(item: string) { if (this.save.bag.includes(item) || (item === 'pendrive' && this.save.plugged)) return false; this.save.bag.push(item); this.touch(); return true; }
  plug() { const i = this.save.bag.indexOf('pendrive'); if (i < 0) return this.save.plugged; this.save.bag.splice(i, 1); this.save.plugged = true; this.touch(); return true; }
  unplug() { if (!this.save.plugged) return false; this.save.plugged = false; this.save.bag.push('pendrive'); this.touch(); return true; }
  permit(p: string) { if (!this.save.permits.includes(p)) this.save.permits.push(p); this.touch(); }
  finish(id: string) { if (!this.save.done.includes(id)) this.save.done.push(id); }
}

/** A save from disk or the server, repaired so that the mission can always be continued. */
export function restore(x: unknown, game: string): Save | null {
  const s = x as Save;
  if (!s || typeof s !== 'object' || s.v !== 1 || s.game !== game || !STATES.includes(s.state)) return null;
  const n = { ...fresh(game), ...s, bag: [...new Set(s.bag ?? [])].filter((b) => b === 'pendrive'), permits: [...new Set(s.permits ?? [])], slides: (s.slides ?? []).filter((i) => i >= 0 && i < SLIDES), heard: (s.heard ?? []).filter((i) => i >= 0 && i < SLIDES), answers: { ...(s.answers ?? {}) } };
  const r = rank(n.state);
  if (r >= 1 && n.char !== 'male' && n.char !== 'female') return null;
  if (r >= rank('HEADMASTER_PERMISSION_GRANTED') && !n.permits.includes('headmaster')) n.permits.push('headmaster');
  if (r >= rank('TEACHER_PERMISSION_GRANTED') && !n.permits.includes('teacher')) n.permits.push('teacher');
  const plugged = r >= rank('PENDRIVE_CONNECTED') && r < rank('PENDRIVE_RECOLLECTED');
  n.plugged = plugged; n.bag = !plugged && r >= rank('PENDRIVE_COLLECTED') ? ['pendrive'] : [];
  n.slide = Math.max(0, Math.min(SLIDES - 1, n.slide | 0));
  return n;
}
/** The copy that is further along wins; on a tie the newer one. */
export const newest = (a: Save | null, b: Save | null) => (!a ? b : !b ? a : rank(a.state) !== rank(b.state) ? (rank(a.state) > rank(b.state) ? a : b) : a.updated >= b.updated ? a : b);

/** 100 = every answer right the first time, every slide explained to the end, and a respectful introduction. */
export function score(s: Save) {
  const qa = Object.values(s.answers).reduce((a, q) => a + [0, 12, 8, 5][Math.min(3, q.tries)], 0);
  return Math.round(qa + (new Set(s.heard).size / SLIDES) * 30 + (s.intro ? [10, 7, 5][Math.min(2, s.intro - 1)] : 0));
}
export const OBJECTIVES = ['team', 'pendrive', 'headmaster', 'teacher', 'slides', 'questions', 'visit'] as const;
