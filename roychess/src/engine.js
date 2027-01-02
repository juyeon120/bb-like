// UCI 엔진 하나를 차례대로 쓰기 위한 얇은 껍데기. post는 명령을 보내고, receive로 출력을 받는다.
export class Engine {
  constructor(post) {
    this.post = post;
    this.queue = Promise.resolve();
    this.job = null;
  }

  static inBrowser() {
    const worker = new Worker(`${import.meta.env.BASE_URL}engine/stockfish-19-lite-single.js`);
    const engine = new Engine((cmd) => worker.postMessage(cmd));
    worker.onmessage = (e) => engine.receive(String(e.data));
    worker.onerror = (e) => engine.onerror?.(e);
    engine.post('uci');
    return engine;
  }

  receive(line) {
    const job = this.job;
    if (!job) return;
    if (line.startsWith('info ') && line.includes(' pv ')) {
      if (/ (lowerbound|upperbound) /.test(line)) return;
      const n = Number(/ multipv (\d+)/.exec(line)?.[1] ?? 1);
      const [, kind, value] = / score (cp|mate) (-?\d+)/.exec(line);
      const v = Number(value);
      const score = kind === 'cp' ? v : Math.sign(v) * (10000 - Math.abs(v) * 10);
      job.lines[n - 1] = { move: / pv (\S+)/.exec(line)[1], score };
    } else if (line.startsWith('bestmove')) {
      this.job = null;
      const lines = job.lines.filter(Boolean).sort((a, b) => b.score - a.score);
      job.resolve({ best: line.split(' ')[1], lines });
    }
  }

  search(fen, options) {
    const run = () => new Promise((resolve) => {
      this.job = { lines: [], resolve };
      this.post(`setoption name MultiPV value ${options.multipv ?? 1}`);
      this.post(`position fen ${fen}`);
      this.post(options.depth ? `go depth ${options.depth}` : `go movetime ${options.movetime}`);
    });
    this.queue = this.queue.then(run);
    return this.queue;
  }

  stop() {
    if (this.job) this.post('stop');
  }
}
