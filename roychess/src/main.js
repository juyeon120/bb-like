import { Chess } from 'chess.js';
import { createScene } from './scene.js';
import { Engine } from './engine.js';
import { searchOptions, chooseMove, hintMoves } from './levels.js';
import { unlockSound, swell } from './sound.js';

const $ = (id) => document.getElementById(id);
const NAMES = { p: 'Pawn', n: 'Knight', b: 'Bishop', r: 'Rook', q: 'Queen', k: 'King' };
const SAVE = 'chess-learner';

const canvas = $('board');
const game = new Chess();
let human = 'w';
let level = 2;
let turnId = 0; // 판이 바뀔 때마다 올라가서, 늦게 도착한 엔진 답을 버리게 한다
let thinking = false;
let selected = null; // 고른 내 말의 칸
let target = null; // 고른 도착 칸 (아직 두지 않음)
let hint = null; // { moves, index } 또는 { loading: true }
let promoting = null;
let engineFailed = false;

let scene;
let engine;

// 개발 중에만: ?ending=victory, defeat, draw 로 열면 그 결말을 바로 재생한다
const DEMOS = {
  victory: { fen: 'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4', move: { from: 'h5', to: 'f7' } },
  defeat: { fen: '3r2k1/ppp2ppp/2n5/4p3/N3P3/2P5/PP3PPP/6K1 b - - 0 20', move: { from: 'd8', to: 'd1' } },
  draw: { fen: '7k/5Q2/8/8/8/2P5/PP3PPP/6K1 w - - 0 40', move: { from: 'f7', to: 'g6' } },
};
const demo = import.meta.env.DEV && DEMOS[new URLSearchParams(location.search).get('ending')];

// ---------- 저장 ----------
function save() {
  if (demo) return;
  try {
    localStorage.setItem(SAVE, JSON.stringify({ pgn: game.pgn(), human, level }));
  } catch { /* 저장이 막힌 브라우저에서도 게임은 계속된다 */ }
}
function load() {
  try {
    const s = JSON.parse(localStorage.getItem(SAVE));
    if (!s) return;
    game.loadPgn(s.pgn);
    human = s.human === 'b' ? 'b' : 'w';
    level = Math.min(8, Math.max(1, Number(s.level) || 2));
  } catch {
    game.reset();
  }
}

// ---------- 화면 ----------
function targets(of = game) {
  const list = [];
  for (const row of of.board()) for (const p of row) if (p) list.push({ place: p.square, type: p.type, color: p.color });
  const count = { w: 0, b: 0 };
  // 승격한 말이 잡히면 실제 판에서처럼 바꿔 놓은 그 말이 나간다
  for (const m of of.history({ verbose: true })) {
    if (!m.captured) continue;
    const color = m.color === 'w' ? 'b' : 'w';
    list.push({ place: `tray:${color}:${count[color]++}`, type: m.captured, color });
  }
  return list;
}

const myTurn = () => game.turn() === human && !game.isGameOver() && !promoting;

function endingNote() {
  if (game.isCheckmate()) return 'Checkmate';
  if (game.isStalemate()) return 'Stalemate';
  if (game.isThreefoldRepetition()) return 'Threefold repetition';
  if (game.isInsufficientMaterial()) return 'Insufficient material';
  return '50-move rule';
}

function statusText() {
  if (engineFailed) return '상대 AI를 불러오지 못했어요.\n새로고침해 주세요.';
  if (game.isGameOver()) return endingNote();
  if (promoting) return '무엇으로 바꿀까요?';
  if (!myTurn()) return '상대가 생각 중';
  if (hint?.loading) return '좋은 수를 찾는 중';
  if (hint && (!target || hinted() === selected + target)) {
    const m = hint.moves[hint.index];
    const piece = NAMES[game.get(m.slice(0, 2)).type];
    const more = hint.moves.length > 1 ? `\n추천 ${hint.index + 1}/${hint.moves.length}` : '\n추천';
    return `${piece} ${m.slice(0, 2)} → ${m.slice(2, 4)}${more}`;
  }
  if (target) return '한 번 더 누르면 둬요';
  return game.inCheck() ? 'Check! 내 차례' : '내 차례';
}

function refresh() {
  const history = game.history({ verbose: true });
  const last = history.at(-1);
  const moves = selected ? game.moves({ square: selected, verbose: true }) : [];
  const h = hint?.moves?.[hint.index];
  scene.setMarks({
    last: last && !promoting ? [last.from, last.to] : null,
    legal: moves.filter((m) => !m.captured).map((m) => m.to),
    captures: moves.filter((m) => m.captured).map((m) => m.to),
    hint: h && { from: h.slice(0, 2), to: h.slice(2, 4) },
    target: target && { from: selected, to: target },
    check: game.inCheck() ? loserKing() : null,
  });
  $('status').textContent = statusText();
  $('hint').disabled = !myTurn() || Boolean(hint?.loading) || hint?.moves?.length === 1 || engineFailed;
  $('hint').textContent = hint?.moves?.length > 1 ? '다른 수' : '힌트';
  $('undo').disabled = Boolean(promoting) || !history.some((m) => m.color === human);
  $('actions').hidden = Boolean(promoting);
  $('promotion').hidden = !promoting;
}

const loserKing = () => game.findPiece({ type: 'k', color: game.turn() })[0];

async function ending(settled) {
  const id = turnId;
  await settled;
  if (game.isCheckmate()) await scene.topple(loserKing());
  if (id !== turnId) return;
  const kind = !game.isCheckmate() ? 'Draw' : game.turn() === human ? 'Defeat' : 'Victory';
  const result = $('result');
  result.dataset.kind = kind;
  result.querySelector('strong').textContent = kind;
  result.querySelector('p').textContent = endingNote();
  result.classList.add('show');
  swell();
}

// ---------- 진행 ----------
function reset() {
  turnId++;
  engine.stop();
  selected = target = hint = promoting = null;
  thinking = false;
  $('result').classList.remove('show');
}

function play(move) {
  reset();
  const m = game.move(move);
  save();
  const done = scene.arrange(targets(), { prefer: [m.from, m.to] });
  refresh();
  if (game.isGameOver()) ending(done);
  else if (game.turn() !== human) reply(done);
}

async function reply(settled) {
  if (thinking) return;
  thinking = true;
  const id = turnId;
  const pause = new Promise((r) => setTimeout(r, 650));
  const [result] = await Promise.all([engine.search(game.fen(), searchOptions(level)), pause, settled]);
  if (id !== turnId) return;
  thinking = false;
  const uci = chooseMove(level, result);
  play({ from: uci.slice(0, 2), to: uci.slice(2, 4), promotion: uci[4] });
}

async function askHint() {
  if (!myTurn()) return;
  if (hint?.moves) {
    hint.index = (hint.index + 1) % hint.moves.length;
    return refresh();
  }
  drop();
  hint = { loading: true };
  refresh();
  const id = turnId;
  const result = await engine.search(game.fen(), { multipv: 3, movetime: 1000 });
  if (id !== turnId) return;
  hint = { moves: hintMoves(result), index: 0 };
  refresh();
}

function undo() {
  const last = game.history({ verbose: true }).findLast((m) => m.color === human);
  if (!last) return;
  reset();
  while (game.undo().color !== human);
  save();
  scene.arrange(targets(), { prefer: [last.to, last.from] });
  refresh();
}

function startGame(side, nextLevel) {
  reset();
  game.reset();
  human = side;
  level = nextLevel;
  save();
  scene.setSide(human);
  const settled = scene.arrange(targets());
  refresh();
  if (human === 'b') reply(settled);
}

// ---------- 말과 칸 고르기 ----------
// 한 번 누르면 고르기만 하고, 고른 칸을 다시 누르면(더블클릭) 그리로 둔다.
const canReach = (from, to) => game.moves({ square: from, verbose: true }).some((m) => m.to === to);
const hinted = () => hint?.moves?.[hint.index];

// 키 큰 말이 뒤 칸을 가리므로, 눌린 말과 그 뒤의 칸 가운데 쓸모 있는 쪽을 고른다
function squareUnder(hit) {
  const options = [hit.piece, hit.floor].filter(Boolean);
  return (selected && options.find((sq) => canReach(selected, sq)))
    ?? options.find((sq) => game.get(sq)?.color === human && game.moves({ square: sq }).length)
    ?? options.find((sq) => sq === hinted()?.slice(2, 4))
    ?? options[0];
}

function select(sq) {
  drop();
  selected = sq;
  scene.raise(sq, true);
}
function drop() {
  target = null;
  if (!selected) return;
  const sq = selected;
  selected = null;
  scene.raise(sq, false);
}

function commit(from, to) {
  const isPromotion = game.moves({ square: from, verbose: true }).some((m) => m.to === to && m.promotion);
  if (!isPromotion) return play({ from, to });
  promoting = { from, to };
  selected = target = hint = null;
  scene.standOn(from, to);
  refresh();
}

function choose(sq) {
  if (!myTurn()) return;
  const h = hinted();
  if (selected && sq && canReach(selected, sq)) {
    if (target === sq) return commit(selected, sq);
    target = sq;
  } else if (sq && sq !== selected && game.get(sq)?.color === human) {
    select(sq);
  } else if (!selected && h && sq === h.slice(2, 4)) {
    select(h.slice(0, 2));
    target = sq;
  } else {
    drop();
  }
  refresh();
}

let press = null;
function down(e) {
  unlockSound();
  const hit = scene.pick(e);
  // 판 위를 누를 때는 시점이 돌지 않게 한다. 판 바깥이나 오른쪽 버튼으로 끌면 돌아간다.
  scene.controls.enabled = e.pointerType === 'touch' || e.button > 0 || (!hit.onBoard && !hit.piece);
  press = e.button === 0 && e.isPrimary ? { id: e.pointerId, x: e.clientX, y: e.clientY } : null;
}
function up(e) {
  if (!press || e.pointerId !== press.id) return;
  const still = Math.hypot(e.clientX - press.x, e.clientY - press.y) < 12;
  press = null;
  if (still) choose(squareUnder(scene.pick(e)));
}
function hover(e) {
  if (e.pointerType !== 'mouse' || e.buttons) return;
  const sq = squareUnder(scene.pick(e));
  const usable = myTurn() && sq
    && (game.get(sq)?.color === human || (selected && canReach(selected, sq)) || sq === hinted()?.slice(2, 4));
  canvas.style.cursor = usable ? 'pointer' : 'default';
}

// ---------- 시작 ----------
function layout() {
  const portrait = innerHeight > innerWidth;
  const side = $('side').getBoundingClientRect();
  scene.layout({
    portrait,
    insets: portrait ? { right: 0, bottom: side.height } : { right: innerWidth - side.left, bottom: 0 },
  });
}

async function main() {
  if (demo) game.load(demo.fen);
  else load();
  engine = Engine.inBrowser();
  engine.onerror = () => { engineFailed = true; if (scene) refresh(); };
  scene = await createScene(canvas);

  // OrbitControls보다 먼저 받아야 시점을 돌릴지 여기서 정할 수 있다
  canvas.addEventListener('pointerdown', down, { capture: true });
  canvas.addEventListener('pointermove', hover);
  canvas.addEventListener('pointerup', up);
  canvas.addEventListener('pointercancel', () => { press = null; });

  $('hint').onclick = askHint;
  $('undo').onclick = undo;
  $('result').onclick = () => $('result').classList.remove('show');
  $('view').onclick = () => scene.toggleOverhead();
  $('view').disabled = $('new').disabled = false;
  $('promotion').onclick = (e) => {
    const piece = e.target.dataset.piece;
    if (piece) play({ from: promoting.from, to: promoting.to, promotion: piece });
  };

  const dialog = $('setup');
  const showLevel = () => { $('levelOut').textContent = `${$('level').value}단계`; };
  $('level').oninput = showLevel;
  $('new').onclick = () => {
    dialog.querySelector(`[name=side][value=${human}]`).checked = true;
    $('level').value = level;
    showLevel();
    dialog.returnValue = '';
    dialog.showModal();
  };
  dialog.onclose = () => {
    if (dialog.returnValue === 'start') {
      startGame(dialog.querySelector('[name=side]:checked').value, Number($('level').value));
    }
  };

  layout();
  addEventListener('resize', layout);
  scene.setSide(human);
  scene.arrange(targets(new Chess()), { instant: true });
  refresh();
  scene.setMarks({});

  const button = $('play');
  button.hidden = false;
  button.focus({ focusVisible: false });
  document.body.classList.add('ready');
  button.onclick = async () => {
    button.disabled = true;
    unlockSound();
    swell();
    document.body.classList.add('leaving');
    const seated = scene.enter();
    await new Promise((r) => setTimeout(r, 1500));
    // 두던 판이 있으면 카메라가 올라오는 동안 말들이 그 자리로 간다
    const settled = scene.arrange(targets());
    await Promise.all([seated, settled]);
    $('intro').remove();
    $('side').inert = false;
    document.body.classList.remove('title', 'leaving');
    refresh();
    canvas.style.pointerEvents = 'auto';
    if (demo) setTimeout(() => play(demo.move), 900);
    else if (game.isCheckmate()) scene.topple(loserKing());
    else if (!game.isGameOver() && game.turn() !== human) reply();
  };
  if (demo) setTimeout(() => button.click(), 1500);
  if (import.meta.env.DEV) window.__chess = { game, scene };
}

main().catch((err) => {
  console.error(err);
  $('loading').textContent = '판을 불러오지 못했어요. 새로고침해 주세요.';
});
