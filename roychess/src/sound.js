let ctx;
let noise;

export function unlockSound() {
  ctx ??= new AudioContext();
  if (ctx.state === 'suspended') ctx.resume();
}

// 펠트를 덧댄 나무 말이 나무판에 닿는 짧은 소리
export function knock(strength = 1) {
  if (!ctx || ctx.state !== 'running') return;
  const t = ctx.currentTime;
  const out = ctx.createGain();
  out.gain.value = 0.32 * strength;
  out.connect(ctx.destination);
  const pitch = 0.94 + Math.random() * 0.12;
  for (const [freq, gain, decay] of [[165, 0.9, 0.07], [410, 0.45, 0.04], [1050, 0.14, 0.018]]) {
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.frequency.value = freq * pitch;
    g.gain.setValueAtTime(gain, t);
    g.gain.exponentialRampToValueAtTime(0.0001, t + decay * 2.2);
    osc.connect(g).connect(out);
    osc.start(t);
    osc.stop(t + decay * 2.3);
  }
  if (!noise) {
    noise = ctx.createBuffer(1, ctx.sampleRate * 0.03, ctx.sampleRate);
    const d = noise.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / d.length) ** 4;
  }
  const src = ctx.createBufferSource();
  const filter = ctx.createBiquadFilter();
  src.buffer = noise;
  filter.type = 'lowpass';
  filter.frequency.value = 2400;
  src.connect(filter).connect(out);
  src.start(t);
}
