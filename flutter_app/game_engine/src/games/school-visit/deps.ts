export { EA, Game, N, plan, SO, WE, type Line } from '../../core/game';
import type { Line } from '../../core/game';
export interface Script { version: number; lines: Record<string, Line> }
