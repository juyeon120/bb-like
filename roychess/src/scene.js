import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { HDRLoader } from 'three/addons/loaders/HDRLoader.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { knock } from './sound.js';

// 길이 단위는 칸 하나. 실제 대회용 세트(칸 57.9mm)의 비율을 그대로 쓴다.
const SQUARE_METERS = 0.0579;
const BOARD = 4.62;
const base = import.meta.env.BASE_URL;

export const squareToXZ = (sq) => [sq.charCodeAt(0) - 97 - 3.5, 3.5 - (Number(sq[1]) - 1)];
const xzToSquare = (x, z) => {
  const f = Math.floor(x + 4);
  const r = Math.floor(4 - z);
  return f < 0 || f > 7 || r < 0 || r > 7 ? null : String.fromCharCode(97 + f) + (r + 1);
};
const ease = (t) => (t < 0.5 ? 2 * t * t : 1 - (-2 * t + 2) ** 2 / 2);

export async function createScene(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.15;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color('#150d09');
  const camera = new THREE.PerspectiveCamera(26, 1, 1, 120);

  // ---------- 재질 불러오기 ----------
  const loader = new THREE.TextureLoader();
  const aniso = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  const tex = async (file, color = true) => {
    const t = await loader.loadAsync(`${base}textures/${file}`);
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.anisotropy = aniso;
    if (color) t.colorSpace = THREE.SRGBColorSpace;
    return t;
  };
  const [walnut, maple, boxwood, tableMap, tableRough, normal, arm, hdr, gltf] = await Promise.all([
    tex('walnut.jpg'), tex('maple.jpg'), tex('boxwood.jpg'), tex('table.jpg'), tex('table_rough.jpg', false),
    tex('pieces_normal.jpg', false), tex('pieces_arm.jpg', false),
    new HDRLoader().loadAsync(`${base}textures/room.hdr`),
    new GLTFLoader().loadAsync(`${base}models/pieces.glb`),
    document.fonts.load('600 40px "Pretendard Variable"', 'abcdefgh12345678'),
  ]);
  normal.flipY = arm.flipY = false;

  hdr.mapping = THREE.EquirectangularReflectionMapping;
  scene.environment = hdr;
  scene.environmentIntensity = 0.62;

  // ---------- 조명: 왼쪽 위 창에서 드는 빛 ----------
  const sun = new THREE.DirectionalLight('#ffe9cf', 2.6);
  sun.position.set(-9, 15, -6);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -9, right: 9, top: 9, bottom: -9, near: 2, far: 34 });
  sun.shadow.radius = 3.5;
  sun.shadow.normalBias = 0.02;
  scene.add(sun);

  // 시작 화면에서만 켜는 역광. 상대 진영 뒤에서 비춰 말의 윤곽을 살린다
  const rim = new THREE.SpotLight('#ffc98f', 0, 0, 0.5, 0.7, 0);
  rim.castShadow = true;
  rim.shadow.mapSize.set(4096, 4096);
  rim.shadow.camera.near = 3;
  rim.shadow.camera.far = 30;
  rim.shadow.radius = 1.6;
  rim.shadow.normalBias = 0.02;
  scene.add(rim, rim.target);
  scene.fog = new THREE.FogExp2('#150d09', 0);

  // ---------- 탁자 ----------
  for (const t of [tableMap, tableRough]) t.repeat.set(5, 5);
  const table = new THREE.Mesh(
    new THREE.PlaneGeometry(90, 90),
    new THREE.MeshStandardMaterial({ map: tableMap, roughnessMap: tableRough, roughness: 1, envMapIntensity: 0.7 }),
  );
  table.rotation.x = -Math.PI / 2;
  table.position.y = -0.42;
  table.receiveShadow = true;
  scene.add(table);

  // ---------- 체스판 ----------
  const lacquer = { roughness: 0.42, clearcoat: 0.25, clearcoatRoughness: 0.3 };
  const wood = (map, color) => new THREE.MeshPhysicalMaterial({ map, color, ...lacquer });
  const walnutDark = wood(walnut, '#9a7560');
  const walnutFrame = wood(walnut, '#6d4a39');
  const mapleLight = wood(maple, '#f6dcb2');

  const body = new THREE.Mesh(new RoundedBoxGeometry(BOARD * 2, 0.42, BOARD * 2, 4, 0.05), walnutFrame);
  body.position.y = -0.214;
  body.castShadow = body.receiveShadow = true;
  scene.add(body);

  const quad = (pts, uvs, y) => {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pts.flatMap(([x, z]) => [x, y, z]), 3));
    g.setAttribute('normal', new THREE.Float32BufferAttribute(pts.flatMap(() => [0, 1, 0]), 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uvs.flat(), 2));
    g.setIndex([0, 1, 2, 0, 2, 3]);
    return g;
  };
  const tiles = { dark: [], light: [] };
  for (let f = 0; f < 8; f++) {
    for (let r = 0; r < 8; r++) {
      const x = f - 4;
      const z = r - 4;
      const g = 0.004;
      const [u, v, s] = [Math.random(), Math.random(), 0.11];
      const dark = (f + r) % 2 === 1;
      // 호두나무 결은 세로, 단풍나무 결은 가로라서 단풍나무만 돌려 결 방향을 맞춘다
      const uv = [[0, 0], [0, s], [s, s], [s, 0]].map(([a, b]) => (dark ? [u + a, v + b] : [u + b, v + a]));
      tiles[dark ? 'dark' : 'light'].push(
        quad([[x + g, z + g], [x + g, z + 1 - g], [x + 1 - g, z + 1 - g], [x + 1 - g, z + g]], uv, 0),
      );
    }
  }
  for (const [list, mat] of [[tiles.dark, walnutDark], [tiles.light, mapleLight]]) {
    const m = new THREE.Mesh(mergeGeometries(list), mat);
    m.receiveShadow = true;
    scene.add(m);
  }
  // 모서리를 45도로 맞댄 테두리와 가는 단풍나무 상감
  const ring = (inner, outer, mat, y) => {
    const sides = [];
    for (let i = 0; i < 4; i++) {
      const off = Math.random();
      const g = quad(
        [[-outer, outer], [outer, outer], [inner, inner], [-inner, inner]],
        [[off, -outer], [off, outer], [off + (outer - inner), inner], [off + (outer - inner), -inner]]
          .map(([a, b]) => [a * 0.11, b * 0.11]),
        y,
      );
      g.rotateY((i * Math.PI) / 2);
      sides.push(g);
    }
    const m = new THREE.Mesh(mergeGeometries(sides), mat);
    m.receiveShadow = true;
    scene.add(m);
  };
  ring(4, 4.045, mapleLight, 0);
  ring(4.045, BOARD - 0.05, walnutFrame, 0);

  const label = (text, x, z, flip) => {
    const c = document.createElement('canvas');
    c.width = c.height = 128;
    const g = c.getContext('2d');
    g.fillRect(0, 0, 128, 128);
    g.font = '600 84px "Pretendard Variable", sans-serif';
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillStyle = '#fff';
    g.fillText(text, 64, 67);
    const alphaMap = new THREE.CanvasTexture(c);
    alphaMap.anisotropy = aniso;
    const m = new THREE.Mesh(
      new THREE.PlaneGeometry(0.34, 0.34),
      new THREE.MeshStandardMaterial({ color: '#dcb98a', alphaMap, transparent: true, roughness: 0.5, polygonOffset: true, polygonOffsetFactor: -2 }),
    );
    m.rotation.set(-Math.PI / 2, 0, flip ? Math.PI : 0);
    m.position.set(x, 0.008, z);
    m.receiveShadow = true;
    scene.add(m);
  };
  for (let i = 0; i < 8; i++) {
    const file = String.fromCharCode(97 + i);
    label(file, i - 3.5, 4.3, false);
    label(file, i - 3.5, -4.3, true);
    label(String(i + 1), -4.3, 3.5 - i, false);
    label(String(i + 1), 4.3, 3.5 - i, true);
  }

  // ---------- 말 ----------
  const geometry = {};
  for (const node of gltf.scene.children) {
    const parts = [];
    node.updateMatrixWorld(true);
    node.traverse((o) => o.isMesh && parts.push(o.geometry));
    const g = mergeGeometries(parts.map((p) => (p.index ? p.toNonIndexed() : p)));
    g.scale(1 / SQUARE_METERS, 1 / SQUARE_METERS, 1 / SQUARE_METERS);
    // 통나무를 깎은 것처럼 결이 위아래로 이어지게, 앞에서 본 좌표를 그대로 무늬 좌표로 쓴다
    const p = g.attributes.position;
    const uv = new Float32Array(p.count * 2);
    for (let i = 0; i < p.count; i++) {
      uv[i * 2] = p.getY(i) * 0.14;
      uv[i * 2 + 1] = (p.getX(i) + p.getZ(i) * 0.35) * 0.14;
    }
    g.setAttribute('uv1', new THREE.BufferAttribute(uv, 2));
    geometry[node.name] = g;
  }

  const blobCanvas = document.createElement('canvas');
  blobCanvas.width = blobCanvas.height = 128;
  {
    const g = blobCanvas.getContext('2d');
    const grad = g.createRadialGradient(64, 64, 30, 64, 64, 62);
    grad.addColorStop(0, 'rgba(0,0,0,.75)');
    grad.addColorStop(0.45, 'rgba(0,0,0,.32)');
    grad.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = grad;
    g.fillRect(0, 0, 128, 128);
  }
  const blobMap = new THREE.CanvasTexture(blobCanvas);
  const blobGeo = new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2);

  const pieceMaterial = (color) => {
    const map = boxwood.clone();
    map.channel = 1;
    map.offset.set(Math.random(), Math.random());
    return new THREE.MeshPhysicalMaterial({
      map,
      color: color === 'w' ? '#f7d9a6' : '#4d332a',
      normalMap: normal,
      aoMap: arm,
      roughness: color === 'w' ? 0.4 : 0.34,
      clearcoat: 0.35,
      clearcoatRoughness: 0.25,
    });
  };

  const pieces = new Set();
  function makePiece(type, color) {
    const mesh = new THREE.Mesh(geometry[type], pieceMaterial(color));
    mesh.castShadow = mesh.receiveShadow = true;
    // 나이트는 옆얼굴이 보이게 조금 틀어 놓는다
    mesh.rotation.y = (color === 'w' ? Math.PI : 0) + (type === 'n' ? 0.7 : 0) + (Math.random() - 0.5) * 0.12;
    const radius = new THREE.Box3().setFromBufferAttribute(mesh.geometry.attributes.position).max.x;
    const blob = new THREE.Mesh(blobGeo, new THREE.MeshBasicMaterial({
      map: blobMap, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4,
    }));
    blob.scale.setScalar(radius * 2.9);
    const piece = { type, color, mesh, blob, upright: mesh.quaternion.clone(), place: null, anim: null };
    mesh.userData.piece = piece;
    scene.add(mesh, blob);
    pieces.add(piece);
    return piece;
  }
  function removePiece(piece) {
    scene.remove(piece.mesh, piece.blob);
    piece.mesh.material.map.dispose();
    piece.mesh.material.dispose();
    piece.blob.material.dispose();
    pieces.delete(piece);
  }
  const floorAt = (x, z) => (Math.abs(x) < BOARD && Math.abs(z) < BOARD ? 0 : -0.42);
  function settleBlob(piece) {
    const { x, y, z } = piece.mesh.position;
    const floor = floorAt(x, z);
    piece.blob.position.set(x, floor + 0.003, z);
    piece.blob.material.opacity = Math.max(0, 1 - (y - floor) * 2.2);
  }

  let portrait = false;
  let human = 'w';

  // ---------- 필요할 때만 그리기 ----------
  sun.shadow.autoUpdate = rim.shadow.autoUpdate = false;
  let shadowsDirty = true;
  let queued = false;
  const ticking = new Set();
  function invalidate() {
    if (queued) return;
    queued = true;
    requestAnimationFrame(frame);
  }
  function frame(now) {
    queued = false;
    for (const tick of [...ticking]) if (tick(now)) ticking.delete(tick);
    // 그림자는 말이 움직이거나 바뀐 프레임에만 다시 그린다
    if (shadowsDirty || [...pieces].some((p) => p.anim)) {
      sun.shadow.needsUpdate = true;
      if (title) rim.shadow.needsUpdate = true;
      shadowsDirty = false;
    }
    for (const p of pieces) settleBlob(p);
    renderer.render(scene, camera);
    if (ticking.size) invalidate();
  }
  function animate(duration, step, delay = 0) {
    return new Promise((resolve) => {
      let start;
      const tick = (now) => {
        start ??= now + delay;
        const t = Math.min(1, Math.max(0, (now - start) / duration));
        if (now >= start) step(t);
        if (t < 1) return false;
        resolve();
        return true;
      };
      ticking.add(tick);
      invalidate();
    });
  }

  // ---------- 말 옮기기 ----------
  // 잡힌 말은 판 옆 탁자에 늘어놓는다. 내가 잡은 말은 내 쪽, 상대가 잡은 말은 상대 쪽.
  function placeToPosition(place) {
    if (!place.startsWith('tray')) {
      const [x, z] = squareToXZ(place);
      return new THREE.Vector3(x, 0, z);
    }
    const [, color, n] = place.split(':');
    const mine = color !== human;
    const i = Number(n);
    const row = Math.floor(i / 8);
    const col = i % 8;
    const v = portrait
      ? new THREE.Vector3(-3.5 + col, -0.42, (mine ? 1 : -1) * (5.25 + row * 0.85))
      : new THREE.Vector3((mine ? 1 : -1) * (5.2 + row * 0.8), -0.42, (mine ? 1 : -1) * (3.9 - col * 0.9));
    return human === 'w' ? v : new THREE.Vector3(-v.x, v.y, -v.z);
  }

  function travel(piece, target, { delay = 0, quick = false, sound = true } = {}) {
    const from = piece.mesh.position.clone();
    const flat = Math.hypot(target.x - from.x, target.z - from.z);
    const token = (piece.anim = {});
    const offBoard = target.y < 0 || from.y < -0.1;
    const lift = quick ? 0 : offBoard || piece.type === 'n' ? 1.75 : 0.45;
    const duration = quick ? 110 : Math.min(720, 300 + flat * 55 + (offBoard ? 120 : 0));
    return animate(duration, (t) => {
      if (piece.anim !== token) return;
      const e = ease(t);
      piece.mesh.position.lerpVectors(from, target, e);
      piece.mesh.position.y += Math.sin(Math.PI * e) * lift;
      if (t === 1) {
        piece.anim = null;
        shadowsDirty = true;
        if (sound && from.distanceTo(target) > 0.05) knock(piece.type === 'p' ? 0.8 : 1);
      }
    }, delay);
  }

  // 지금 놓인 말들을 목표 배치로 옮긴다. 이동, 잡기, 캐슬링, 승격, 무르기, 새 게임이 모두 이걸 쓴다.
  // targets: [{ place, type, color }], prefer: 꼭 짝지을 [출발, 도착]
  function arrange(targets, { prefer, instant = false } = {}) {
    const free = new Set(pieces);
    const open = new Map(targets.map((t) => [t.place, t]));
    const moves = [];
    const take = (piece, t) => {
      free.delete(piece);
      open.delete(t.place);
      moves.push([piece, t]);
    };
    const same = (p, t) => p.type === t.type && p.color === t.color;
    if (prefer) {
      const t = open.get(prefer[1]);
      const p = [...free].find((q) => q.place === prefer[0]);
      if (t && p && same(p, t)) take(p, t);
    }
    for (const p of [...free]) {
      const t = open.get(p.place);
      if (t && same(p, t)) take(p, t);
    }
    for (const t of [...open.values()]) {
      const goal = placeToPosition(t.place);
      const p = [...free].filter((q) => same(q, t))
        .sort((a, b) => a.mesh.position.distanceTo(goal) - b.mesh.position.distanceTo(goal))[0];
      if (p) take(p, t);
    }
    for (const t of open.values()) {
      const p = makePiece(t.type, t.color);
      p.mesh.position.copy(placeToPosition(t.place));
      if (!instant) p.mesh.position.y += 0.6;
      moves.push([p, t]);
    }
    for (const p of free) removePiece(p);

    shadowsDirty = true;
    const capture = moves.some(([p, t]) => t.place.startsWith('tray') && p.place !== t.place);
    const running = [];
    for (const [piece, t] of moves) {
      const first = prefer && t.place === prefer[1];
      const goal = placeToPosition(t.place);
      const moved = piece.mesh.position.distanceTo(goal) > 0.001;
      piece.place = t.place;
      piece.mesh.quaternion.copy(piece.upright);
      if (instant) {
        piece.anim = null;
        piece.mesh.position.copy(goal);
      } else if (moved) {
        running.push(travel(piece, goal, { delay: first && capture ? 160 : 0 }));
      }
    }
    invalidate();
    return Promise.all(running);
  }

  const at = (sq) => [...pieces].find((p) => p.place === sq);
  function raise(sq, up) {
    const p = at(sq);
    if (!p) return;
    const [x, z] = squareToXZ(sq);
    travel(p, new THREE.Vector3(x, up ? 0.16 : 0, z), { quick: true, sound: !up });
  }
  // 진 쪽 킹을 옆으로 쓰러뜨린다. 되도록 빈 칸 쪽으로 넘긴다
  function topple(sq) {
    const king = at(sq);
    if (!king) return Promise.resolve();
    const [x, z] = squareToXZ(sq);
    // 누우면 두 칸 가까이 차지하므로 바로 옆과 그다음 칸을 본다
    const crowd = ([dx, dz]) => [1, 2].reduce((sum, n) => {
      const next = xzToSquare(x + dx * n, z + dz * n);
      return sum + (next ? Boolean(at(next)) : n === 1) * (n === 1 ? 2 : 1);
    }, 0);
    const [dx, dz] = [[1, 0], [-1, 0], [0, 1], [0, -1]].sort((a, b) => crowd(a) - crowd(b))[0];
    const axis = new THREE.Vector3(dz, 0, -dx);
    const turn = new THREE.Quaternion();
    const token = (king.anim = {});
    const radius = 0.36;
    return animate(900, (t) => {
      if (king.anim !== token) return;
      // 처음엔 천천히 기울다가 점점 빨리 넘어가고, 닿은 뒤 한 번 살짝 튄다
      const fall = t < 0.72 ? (t / 0.72) ** 2.6 : 1 - Math.sin(((t - 0.72) / 0.28) * Math.PI) * 0.05;
      const angle = (Math.PI / 2) * 0.97 * fall;
      king.mesh.quaternion.copy(king.upright).premultiply(turn.setFromAxisAngle(axis, angle));
      // 바닥 모서리를 축으로 돈다
      const slide = radius * (1 - Math.cos(angle));
      king.mesh.position.set(x + dx * slide, radius * Math.sin(angle), z + dz * slide);
      if (t >= 0.72 && !token.hit) { token.hit = true; knock(1.3); }
      if (t === 1) { king.anim = null; shadowsDirty = true; }
    }, 250);
  }

  // 승격할 말을 고르는 동안 폰을 마지막 칸에 세워 둔다
  function standOn(from, to) {
    const [x, z] = squareToXZ(to);
    travel(at(from), new THREE.Vector3(x, at(to) ? 1.7 : 0, z));
  }

  // ---------- 판 위 표시 ----------
  const marks = new THREE.Group();
  scene.add(marks);
  const markMat = (color, opacity) => new THREE.MeshBasicMaterial({
    color, opacity, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -3,
  });
  const MAT = {
    last: markMat('#c98a1e', 0.3),
    dot: markMat('#1d120c', 0.5),
    hint: markMat('#1f7a4d', 0.95),
    hintFill: markMat('#1f7a4d', 0.38),
    target: markMat('#f0b64a', 0.95),
    check: markMat('#a3211a', 0.5),
  };
  const frameShape = new THREE.Shape([[-0.49, -0.49], [0.49, -0.49], [0.49, 0.49], [-0.49, 0.49]].map(([a, b]) => new THREE.Vector2(a, b)));
  frameShape.holes.push(new THREE.Path([[-0.42, -0.42], [-0.42, 0.42], [0.42, 0.42], [0.42, -0.42]].map(([a, b]) => new THREE.Vector2(a, b))));
  const GEO = {
    fill: new THREE.PlaneGeometry(0.992, 0.992),
    dot: new THREE.CircleGeometry(0.13, 32),
    ring: new THREE.RingGeometry(0.4, 0.47, 48),
    frame: new THREE.ShapeGeometry(frameShape),
  };
  for (const g of Object.values(GEO)) g.rotateX(-Math.PI / 2);

  const ghostDepth = new THREE.MeshBasicMaterial({ colorWrite: false });
  const ghostMat = { w: null, b: null };
  for (const c of ['w', 'b']) {
    ghostMat[c] = pieceMaterial(c);
    Object.assign(ghostMat[c], { transparent: true, opacity: 0.5, depthFunc: THREE.LessEqualDepth });
  }

  function setMarks({ last, legal = [], captures = [], hint, target, check }) {
    marks.clear();
    const put = (geo, mat, sq, y = 0.002) => {
      const m = new THREE.Mesh(geo, mat);
      const [x, z] = squareToXZ(sq);
      m.position.set(x, y, z);
      marks.add(m);
    };
    last?.forEach((sq) => put(GEO.fill, MAT.last, sq));
    if (check) put(GEO.fill, MAT.check, check);
    legal.forEach((sq) => put(GEO.dot, MAT.dot, sq, 0.003));
    captures.forEach((sq) => put(GEO.ring, MAT.dot, sq, 0.003));
    if (hint) {
      put(GEO.frame, MAT.hint, hint.from, 0.004);
      put(GEO.fill, MAT.hintFill, hint.to, 0.004);
      put(GEO.frame, MAT.hint, hint.to, 0.005);
    }
    if (target) put(GEO.frame, MAT.target, target.to, 0.006);
    // 그 칸에 놓으면 어떤 모습인지 비치는 말로 미리 보여 준다
    const preview = target ?? hint;
    const mover = preview && at(preview.from);
    if (mover && !at(preview.to)) {
      const [x, z] = squareToXZ(preview.to);
      for (const [mat, order] of [[ghostDepth, 1], [ghostMat[mover.color], 2]]) {
        const g = new THREE.Mesh(geometry[mover.type], mat);
        g.position.set(x, 0, z);
        g.rotation.y = mover.mesh.rotation.y;
        g.renderOrder = order;
        marks.add(g);
      }
    }
    invalidate();
  }

  // ---------- 시점 ----------
  const controls = new OrbitControls(camera, canvas);
  controls.enabled = false;
  controls.enablePan = false;
  controls.maxPolarAngle = 1.25;
  controls.mouseButtons = { LEFT: THREE.MOUSE.ROTATE, MIDDLE: THREE.MOUSE.DOLLY, RIGHT: THREE.MOUSE.ROTATE };
  controls.touches = { ONE: null, TWO: THREE.TOUCH.DOLLY_ROTATE };
  controls.addEventListener('change', invalidate);

  let overhead = false;
  let insets = { right: 0, bottom: 0 };
  const seat = { position: new THREE.Vector3(), target: new THREE.Vector3() };
  function fit() {
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    if (!w || !h) return;
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    renderer.setSize(w, h, false);
    const innerW = w - insets.right;
    const innerH = h - insets.bottom;
    camera.aspect = w / h;
    camera.setViewOffset(w, h, insets.right / 2, insets.bottom / 2, w, h);

    const side = human === 'w' ? 1 : -1;
    const polar = overhead ? 0.0001 : portrait ? 0.42 : 0.54;
    const dir = new THREE.Vector3(0, Math.cos(polar), Math.sin(polar) * side);
    const X = portrait ? BOARD : 6.35;
    const Z = portrait ? 6.45 : BOARD;
    const points = [];
    for (const x of [-X, X]) for (const z of [-Z, Z]) for (const y of [-0.4, 0]) points.push([x, y, z]);
    for (const x of [-3.9, 3.9]) for (const z of [-3.9, 3.9]) points.push([x, 1.6, z]);

    // 여백을 뺀 영역에 판과 잡힌 말이 꼭 차도록 거리와 중심을 맞춘다
    const target = new THREE.Vector3();
    const v = new THREE.Vector3();
    let dist = 30;
    for (let i = 0; i < 24; i++) {
      camera.position.copy(dir).multiplyScalar(dist).add(target);
      camera.lookAt(target);
      camera.updateMatrixWorld();
      camera.updateProjectionMatrix();
      let [x0, x1, y0, y1] = [Infinity, -Infinity, Infinity, -Infinity];
      for (const p of points) {
        v.set(...p).project(camera);
        const px = ((v.x + 1) / 2) * w;
        const py = ((1 - v.y) / 2) * h;
        x0 = Math.min(x0, px); x1 = Math.max(x1, px);
        y0 = Math.min(y0, py); y1 = Math.max(y1, py);
      }
      const pad = portrait ? 10 : 22;
      dist *= Math.max((x1 - x0) / (innerW - pad * 2), (y1 - y0) / (innerH - pad * 2)) ** 0.9;
      const perPixel = (2 * dist * Math.tan((camera.fov * Math.PI) / 360)) / h;
      target.z += (((y0 + y1) / 2 - innerH / 2) * perPixel * side) / Math.max(0.5, Math.cos(polar)) * 0.8;
    }
    seat.position.copy(camera.position);
    seat.target.copy(target);
    controls.minDistance = dist * 0.45;
    controls.maxDistance = dist * 1.5;
    if (!title) {
      controls.target.copy(target);
      controls.update();
    }
    invalidate();
  }

  // ---------- 시작 화면 ----------
  // 낮은 눈높이에서 상대 킹을 마주 보다가, 시작하면 불이 켜지며 내 자리로 올라온다
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  let title = true;
  const DUST = 140;
  const dustSeed = Float32Array.from({ length: DUST * 4 }, () => Math.random());
  const dustGeo = new THREE.BufferGeometry();
  dustGeo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(DUST * 3), 3).setUsage(THREE.DynamicDrawUsage));
  const dustCanvas = document.createElement('canvas');
  dustCanvas.width = dustCanvas.height = 32;
  {
    const g = dustCanvas.getContext('2d');
    const grad = g.createRadialGradient(16, 16, 0, 16, 16, 16);
    grad.addColorStop(0, '#fff');
    grad.addColorStop(1, '#000');
    g.fillStyle = grad;
    g.fillRect(0, 0, 32, 32);
  }
  const dust = new THREE.Points(dustGeo, new THREE.PointsMaterial({
    color: '#ffcf9a', size: 0.035, map: new THREE.CanvasTexture(dustCanvas), transparent: true,
    blending: THREE.AdditiveBlending, depthWrite: false, fog: false,
  }));
  dust.frustumCulled = false;
  scene.add(dust);

  const NIGHT = new THREE.Color('#040201');
  const ROOM = new THREE.Color('#150d09');
  const backdrop = scene.background;
  scene.fog.color = backdrop; // 안개와 배경이 늘 같은 색이어야 탁자 끝이 티 나지 않는다

  const smooth = (t) => t * t * t * (t * (t * 6 - 15) + 10);
  let leaving = null; // { start, resolve }
  const shotPos = new THREE.Vector3();
  const shotTarget = new THREE.Vector3();
  const offset = new THREE.Vector3();
  const [sA, sB] = [new THREE.Spherical(), new THREE.Spherical()];

  function titleTick(now) {
    const side = human === 'w' ? 1 : -1;
    const t = calm ? 0 : now / 1000;
    let k = 0;
    if (leaving) {
      leaving.start ??= now;
      k = calm ? 1 : Math.min(1, (now - leaving.start) / 3000);
    }
    const e = smooth(k);

    shotTarget.set(0.5, portrait ? 0.62 : 0.72, -3.5 * side);
    shotPos.set(
      0.5 + (portrait ? 0.9 : 1.75) * side + Math.sin(t * 0.13) * 0.16,
      0.62 + Math.sin(t * 0.17 + 1) * 0.05,
      (portrait ? 2.1 : 1.35) * side,
    );
    // 내 자리까지는 직선이 아니라 호를 그리며 올라간다
    sA.setFromVector3(offset.subVectors(shotPos, shotTarget));
    sB.setFromVector3(offset.subVectors(seat.position, seat.target));
    sA.radius += (sB.radius - sA.radius) * e;
    sA.phi += (sB.phi - sA.phi) * e;
    sA.theta += (sB.theta - sA.theta) * e;
    camera.position.setFromSpherical(sA);
    shotTarget.lerp(seat.target, e);
    camera.position.add(shotTarget);
    const [w, h] = [canvas.clientWidth, canvas.clientHeight];
    camera.setViewOffset(w, h, (insets.right / 2) * e, (insets.bottom / 2) * e, w, h);
    camera.lookAt(shotTarget);
    camera.updateMatrixWorld();

    sun.intensity = 0.05 + 2.55 * e;
    scene.environmentIntensity = 0.05 + 0.57 * e;
    scene.fog.density = 0.075 * (1 - e);
    rim.intensity = 6.5 * (1 - e);
    backdrop.copy(NIGHT).lerp(ROOM, e);
    rim.position.set(-4.5 * side, 6.2, -13 * side);
    rim.target.position.set(0.5, 0, -2.2 * side);

    const p = dustGeo.attributes.position;
    for (let i = 0; i < DUST; i++) {
      const [a, b, c, d] = dustSeed.subarray(i * 4, i * 4 + 4);
      p.setXYZ(i,
        0.5 + (a - 0.5) * 7 + Math.sin(t * 0.1 + d * 40) * 0.3,
        ((b * 3.2 + t * 0.018 * (0.4 + c)) % 3.2) + 0.05,
        ((c - 0.5) * 6 - 2) * side + Math.cos(t * 0.08 + a * 40) * 0.3);
    }
    p.needsUpdate = true;
    dust.material.opacity = 0.55 * (1 - e);

    if (k < 1) return false;
    title = false;
    dust.visible = false;
    controls.target.copy(seat.target);
    controls.enabled = true;
    fit();
    leaving.resolve();
    return true;
  }
  ticking.add(titleTick);

  function layout(next) {
    insets = next.insets;
    const changed = portrait !== next.portrait;
    portrait = next.portrait;
    if (changed) {
      shadowsDirty = true;
      for (const p of pieces) if (p.place?.startsWith('tray')) p.mesh.position.copy(placeToPosition(p.place));
    }
    fit();
  }

  // ---------- 집기 ----------
  const ray = new THREE.Raycaster();
  const plane = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);
  function pick(event) {
    const box = canvas.getBoundingClientRect();
    ray.setFromCamera(new THREE.Vector2(
      ((event.clientX - box.left) / box.width) * 2 - 1,
      1 - ((event.clientY - box.top) / box.height) * 2,
    ), camera);
    const point = ray.ray.intersectPlane(plane, new THREE.Vector3());
    const hit = ray.intersectObjects([...pieces].map((p) => p.mesh), false)[0];
    const piece = hit?.object.userData.piece;
    return {
      point,
      floor: point && xzToSquare(point.x, point.z),
      piece: piece && !piece.place.startsWith('tray') ? piece.place : null,
      onBoard: Boolean(point && Math.abs(point.x) < BOARD && Math.abs(point.z) < BOARD),
    };
  }

  return {
    arrange, raise, standOn, topple, setMarks, pick, layout, controls,
    setSide(color) { human = color; shadowsDirty = true; fit(); },
    // 시작 화면에서 내 자리로 옮겨 앉는다
    enter: () => new Promise((resolve) => { leaving = { resolve }; invalidate(); }),
    toggleOverhead() { overhead = !overhead; fit(); return overhead; },
    // 화면 좌표를 구한다 (자동 점검용)
    project(sq) {
      const [x, z] = squareToXZ(sq);
      const v = new THREE.Vector3(x, 0, z).project(camera);
      return [((v.x + 1) / 2) * canvas.clientWidth, ((1 - v.y) / 2) * canvas.clientHeight];
    },
  };
}
