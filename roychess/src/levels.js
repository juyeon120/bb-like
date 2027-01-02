// 상대 실력. 엔진에 들어 있는 약하게 두기 기능은 가장 낮춰도 초보에게 너무 세서,
// 얕게 읽은 후보 중에서 점수 차이를 temp(폰=100)만큼 못 알아보는 사람처럼 고른다.
export const LEVELS = [
  { temp: 220, depth: 3 },
  { temp: 120, depth: 4 },
  { temp: 70, depth: 5 },
  { temp: 40, depth: 6 },
  { temp: 25, depth: 7 },
  { temp: 14, depth: 8 },
  { temp: 6, depth: 10 },
  { movetime: 1000 },
];

export function searchOptions(level) {
  const { temp, depth, movetime } = LEVELS[level - 1];
  return temp ? { multipv: 60, depth } : { multipv: 1, movetime };
}

export function chooseMove(level, result, random = Math.random) {
  const { temp } = LEVELS[level - 1];
  if (!temp || result.lines.length < 2) return result.best;
  const top = result.lines[0].score;
  const weights = result.lines.map((l) => Math.exp((Math.max(l.score, -1500) - Math.min(top, 1500)) / temp));
  let r = random() * weights.reduce((a, b) => a + b, 0);
  for (let i = 0; i < weights.length; i++) {
    r -= weights[i];
    if (r <= 0) return result.lines[i].move;
  }
  return result.best;
}

// 힌트 후보: 최선과 거의 차이 없는 수만 남긴다.
export function hintMoves(result) {
  const top = result.lines[0].score;
  return result.lines.filter((l) => top - l.score <= 40).map((l) => l.move);
}
