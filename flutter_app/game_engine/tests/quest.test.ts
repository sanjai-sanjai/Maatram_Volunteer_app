import { describe, expect, it } from 'vitest';
import { fresh, newest, Quest, rank, restore, score, STATES, type Save } from '../src/core/quest';
import { parse } from '../src/core/bridge';

const walk = (q: Quest, to: string) => { for (const s of STATES.slice(rank(q.state) + 1, STATES.indexOf(to as any) + 1)) {
  if (s === 'CHARACTER_SELECTED') q.save.char = 'female';
  if (s === 'PENDRIVE_COLLECTED') q.take('pendrive');
  if (s === 'HEADMASTER_PERMISSION_GRANTED') q.permit('headmaster');
  if (s === 'TEACHER_PERMISSION_GRANTED') q.permit('teacher');
  if (s === 'PENDRIVE_CONNECTED') q.plug();
  if (s === 'PRESENTATION_COMPLETED') q.save.slides = q.save.heard = [...Array(10).keys()];
  if (s === 'STUDENT_QA_COMPLETED') for (let i = 1; i < 6; i++) q.save.answers['q' + i] = { tries: 1 };
  if (s === 'PENDRIVE_RECOLLECTED') q.unplug();
  q.to(s); } };

describe('mission', () => {
  it('can be played from start to end, one state at a time', () => { const q = new Quest(fresh('school_visit')); walk(q, 'PRIORITY_PASS_REQUESTED'); expect(q.state).toBe('PRIORITY_PASS_REQUESTED'); });
  it('never skips or repeats a state', () => { const q = new Quest(fresh('school_visit')); expect(() => q.to('SCHOOL_ENTERED')).toThrow(); walk(q, 'INTRO_COMPLETED'); expect(() => q.to('INTRO_COMPLETED')).toThrow(); });
  it('gives the pendrive once', () => { const q = new Quest(fresh('school_visit')); walk(q, 'PENDRIVE_COLLECTED'); expect(q.take('pendrive')).toBe(false); expect(q.save.bag).toEqual(['pendrive']); walk(q, 'PENDRIVE_CONNECTED'); expect(q.take('pendrive')).toBe(false); });
  it('does not enter the school without the pendrive', () => { const q = new Quest(fresh('school_visit')); walk(q, 'PENDRIVE_COLLECTED'); q.save.bag = []; expect(() => q.to('SCHOOL_ENTERED')).toThrow(/pendrive/); });
  it("needs the Headmaster's and the teacher's permission", () => { const q = new Quest(fresh('school_visit')); walk(q, 'HEADMASTER_PERMISSION_GRANTED'); q.save.permits = []; expect(() => q.to('CLASSROOM_LOCATED')).toThrow(/permission/); });
  it('cannot connect a pendrive that is not there', () => { const q = new Quest(fresh('school_visit')); walk(q, 'PRESENTATION_SETUP'); q.save.bag = []; expect(q.plug()).toBe(false); expect(() => q.to('PENDRIVE_CONNECTED')).toThrow(/missing/); });
  it('needs all ten slides and all five answers', () => { const q = new Quest(fresh('school_visit')); walk(q, 'PRESENTATION_IN_PROGRESS'); q.save.slides = [0, 1, 1]; expect(() => q.to('PRESENTATION_COMPLETED')).toThrow(); walk(q, 'PRESENTATION_COMPLETED'); expect(() => q.to('STUDENT_QA_COMPLETED')).toThrow(); });
  it('saves every step', () => { let n = 0; const q = new Quest(fresh('school_visit'), () => n++); walk(q, 'TEAM_LOCATED'); expect(n).toBe(3); });
});
describe('saved games', () => {
  it('repairs what is missing', () => { const s = restore({ ...fresh('school_visit'), state: 'CLASSROOM_LOCATED', char: 'male' }, 'school_visit')!; expect(s.permits).toContain('headmaster'); expect(s.bag).toEqual(['pendrive']); });
  it('puts the pendrive in the screen while presenting', () => { const s = restore({ ...fresh('school_visit'), state: 'PRESENTATION_IN_PROGRESS', char: 'male', slide: 99 }, 'school_visit')!; expect(s.plugged).toBe(true); expect(s.bag).toEqual([]); expect(s.slide).toBe(9); });
  it('refuses rubbish', () => { for (const x of [null, 5, {}, { v: 1, game: 'school_visit', state: 'HACK' }, { ...fresh('school_visit'), state: 'SCHOOL_ENTERED' }, { ...fresh('other') }]) expect(restore(x, 'school_visit')).toBeNull(); });
  it('keeps the copy that is further along', () => { const a: Save = { ...fresh('g'), state: 'TEAM_LOCATED', updated: '2026-01-02' }, b: Save = { ...fresh('g'), state: 'SCHOOL_ENTERED', updated: '2026-01-01' }; expect(newest(a, b)).toBe(b); expect(newest(a, null)).toBe(a); expect(newest({ ...a, updated: '2026-03-01' }, a)!.updated).toBe('2026-03-01'); });
});
describe('learning score', () => {
  it('is 100 only for a careful, respectful visit', () => { const q = new Quest(fresh('school_visit')); walk(q, 'MISSION_COMPLETED'); q.save.intro = 1; expect(score(q.save)).toBe(100); q.save.answers.q1.tries = 3; q.save.heard = [0]; expect(score(q.save)).toBe(48 + 5 + 3 + 10); });
  it('is 0 at the start', () => expect(score(fresh('school_visit'))).toBe(0));
});
describe('messages from the app', () => {
  it('ignores unknown or foreign messages', () => { for (const x of ['', 'x', { type: 'pause' }, { to: 'maatram-game', type: 'eval' }, { to: 'maatram-game', type: 'pass', pass: { status: 'free' } }]) expect(parse(x)).toBeNull(); });
  it('cleans the profile', () => { const m: any = parse({ to: 'maatram-game', type: 'profile', profile: { name: 'A'.repeat(200), photo: 'javascript:alert(1)' } }); expect(m.profile.name.length).toBe(60); expect(m.profile.photo).toBeUndefined(); expect(m.profile.signedIn).toBe(false); });
});
