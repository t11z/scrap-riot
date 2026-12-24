// Runs in the game's page before anything else (see drive.mjs). Records
// what the page sends to the speakers, whichever of its sound outputs it
// comes from (the engine has one, the music another), notes when the game
// prints a line that a check run looks for, and times the page's work for
// each picture during a measuring run.
(() => {
  if (window.__probe) {
    return;
  }
  const P = { mix: null, rate: 0, t0: -1, marks: [], recording: true, over: 0, frames: 0, peak: 0 };
  // What the page did with its sound, for finding out why none is heard.
  P.seen = { contexts: 0, routed: 0, connects: 0, starts: 0, modules: [], nodes: {}, sources: [] };
  P.gains = [];
  window.__probe = P;

  // The page's own work for each picture (the time inside the callback that
  // draws it, without the graphics card's part) and how far apart the
  // pictures are. Counted between the game's lines "bench start" and
  // "bench done".
  P.loop = { on: false, work: [], gap: [], last: -1 };
  const raf = window.requestAnimationFrame;
  window.requestAnimationFrame = function (callback) {
    return raf.call(window, (t) => {
      const t0 = performance.now();
      try {
        callback(t);
      } finally {
        const L = P.loop;
        if (L.on) {
          L.work.push(performance.now() - t0);
          if (L.last >= 0) {
            L.gap.push(t0 - L.last);
          }
          L.last = t0;
        }
      }
    });
  };
  const plainLog = console.log;
  console.log = (...a) => {
    const text = a.join(' ');
    if (text.startsWith('bench start')) {
      P.loop.on = true;
    } else if (text.startsWith('bench done')) {
      P.loop.on = false;
    }
    plainLog.apply(console, a);
  };

  // Every call the game makes to the graphics card during a measuring run,
  // counted by name; questions to the card also by what they ask for. Only
  // when the driver asks for it (--calls): counting slows the page down.
  P.calls = {};
  // Milliseconds the page waited in each kind of question.
  P.waits = {};
  // Every drawing program the game had the card build: when, what sets it
  // apart, and how long the page waited for it, from handing in its first
  // part to knowing that it is built.
  P.programs = [];
  if (window.__probeCalls && window.WebGL2RenderingContext) {
    const proto = WebGL2RenderingContext.prototype;
    const sources = new WeakMap();
    const parts = new WeakMap();
    const entries = new WeakMap();
    const shaderSource = proto.shaderSource;
    proto.shaderSource = function (shader, source) {
      sources.set(shader, String(source));
      return shaderSource.call(this, shader, source);
    };
    const handedIn = new WeakMap();
    const compileShader = proto.compileShader;
    proto.compileShader = function (shader) {
      handedIn.set(shader, performance.now());
      return compileShader.call(this, shader);
    };
    const attachShader = proto.attachShader;
    proto.attachShader = function (program, shader) {
      const list = parts.get(program) ?? [];
      list.push(shader);
      parts.set(program, list);
      return attachShader.call(this, program, shader);
    };
    const linkProgram = proto.linkProgram;
    proto.linkProgram = function (program) {
      const text = (parts.get(program) ?? []).map((sh) => sources.get(sh) ?? '').join('\n');
      const defines = [...new Set((text.match(/^#define +[A-Z0-9_]+.*$/gm) ?? []).map((d) => d.replace('#define ', '').trim()))];
      const own = [...new Set(text.match(/\bm_[a-z0-9_]+/g) ?? [])];
      const since = Math.min(performance.now(), ...(parts.get(program) ?? []).map((sh) => handedIn.get(sh) ?? Infinity));
      const entry = { at: Math.round(performance.now()), since, known: false, chars: text.length, defines: defines.slice(0, 40), own: own.slice(0, 16), wait: 0 };
      entries.set(program, entry);
      P.programs.push(entry);
      return linkProgram.call(this, program);
    };
    const getProgramParameter = proto.getProgramParameter;
    proto.getProgramParameter = function (program, name) {
      const result = getProgramParameter.call(this, program, name);
      const entry = entries.get(program);
      // 0x8B82 is LINK_STATUS, the question that is answered only once the
      // program is built.
      if (entry && !entry.known && name === 0x8B82) {
        entry.known = true;
        entry.wait = performance.now() - entry.since;
      }
      return result;
    };
    const asks = new Set(['getParameter', 'getProgramParameter', 'getShaderParameter', 'getError', 'getUniform',
      'getBufferParameter', 'getFramebufferAttachmentParameter', 'getTexParameter', 'checkFramebufferStatus',
      'getSyncParameter', 'clientWaitSync', 'readPixels', 'getBufferSubData', 'getActiveUniform', 'getUniformLocation',
      'getProgramInfoLog', 'getShaderInfoLog', 'getIndexedParameter', 'getActiveUniformBlockParameter',
      'getActiveUniforms', 'getUniformBlockIndex', 'getAttribLocation', 'getExtension', 'finish', 'flush']);
    for (const name of Object.getOwnPropertyNames(proto)) {
      const d = Object.getOwnPropertyDescriptor(proto, name);
      if (!d || typeof d.value !== 'function' || name === 'constructor') {
        continue;
      }
      const real = d.value;
      const detailed = asks.has(name);
      proto[name] = function (...a) {
        if (P.loop.on) {
          let key = name;
          if (detailed) {
            const arg = name === 'getParameter' || name === 'getExtension' ? a[0] : a[1];
            if (typeof arg === 'number') {
              key = `${name} 0x${arg.toString(16)}`;
            } else if (typeof arg === 'string') {
              key = `${name} ${arg}`;
            }
          }
          P.calls[key] = (P.calls[key] ?? 0) + 1;
          if (detailed) {
            const t0 = performance.now();
            const result = real.apply(this, a);
            P.waits[key] = (P.waits[key] ?? 0) + performance.now() - t0;
            return result;
          }
        }
        return real.apply(this, a);
      };
    }
  }
  const Orig = window.AudioContext || window.webkitAudioContext;
  if (!Orig) {
    return;
  }
  let ctx = null;
  const connect = AudioNode.prototype.connect;
  // Listens in on one sound output, on the browser's sound thread: it hands
  // over everything in pieces, each with the number of its first sample, so a
  // busy page delays the recording but loses nothing. Its address holds the
  // whole module, which works in a page opened from a folder as well.
  const PIECE = 4096;
  const listener = `data:text/javascript,${encodeURIComponent(`
    registerProcessor('probe-tap', class extends AudioWorkletProcessor {
      constructor() {
        super();
        this.piece = new Float32Array(${PIECE * 2});
        this.filled = 0;
      }
      process(inputs) {
        const l = inputs[0][0];
        const r = inputs[0][1] ?? l;
        for (let i = 0; i < 128; i++) {
          this.piece[2 * (this.filled + i)] = l ? l[i] : 0;
          this.piece[2 * (this.filled + i) + 1] = r ? r[i] : 0;
        }
        this.filled += 128;
        if (this.filled === ${PIECE}) {
          this.port.postMessage({ first: currentFrame + 128 - ${PIECE}, piece: this.piece });
          this.filled = 0;
        }
        return true;
      }
    });`)}`;
  const addTap = window.AudioWorklet ? AudioWorklet.prototype.addModule : null;
  // One for each output: where its sound goes in, and what came of it. A
  // stretch is a run of pieces without a gap and the moment, by the page's
  // clock, at which its first sample reached the speakers.
  const taps = new Map();

  function listen(c) {
    const tap = { into: c.createGain(), stretches: [], next: -1 };
    taps.set(c, tap);
    const take = (first, piece) => {
      if (!P.recording) {
        return;
      }
      const clock = c.getOutputTimestamp();
      const at = clock.performanceTime + (first / c.sampleRate - clock.contextTime) * 1000;
      let stretch = tap.stretches[tap.stretches.length - 1];
      // A pause of the output does not count its samples on.
      if (!stretch || first !== tap.next || Math.abs(at - stretch.at - stretch.pieces.length * PIECE / c.sampleRate * 1000) > 100) {
        stretch = { at, first, pieces: [] };
        tap.stretches.push(stretch);
      }
      stretch.pieces.push(piece);
      tap.next = first + PIECE;
      for (const v of piece) {
        if (v > P.peak || -v > P.peak) {
          P.peak = Math.abs(v);
        }
      }
      if (c === ctx) {
        if (P.t0 < 0) {
          P.t0 = first / c.sampleRate;
        }
        P.frames += PIECE;
      }
    };
    const put_in = (node) => {
      tap.node = node;
      connect.call(tap.into, node);
      connect.call(node, c.destination);
    };
    if (!addTap) {
      // A page without https gets no sound modules. The older way listens on
      // the page's own thread and misses what plays while that is busy.
      const node = c.createScriptProcessor(PIECE, 2, 2);
      node.onaudioprocess = ({ inputBuffer, playbackTime }) => {
        const piece = new Float32Array(PIECE * 2);
        for (let side = 0; side < 2; side++) {
          const heard = inputBuffer.getChannelData(side);
          for (let i = 0; i < PIECE; i++) {
            piece[2 * i + side] = heard[i];
          }
        }
        take(Math.round(playbackTime * c.sampleRate), piece);
      };
      put_in(node);
      return;
    }
    addTap.call(c.audioWorklet, listener).then(() => {
      const node = new AudioWorkletNode(c, 'probe-tap', { numberOfOutputs: 1 });
      node.port.onmessage = ({ data }) => take(data.first, data.piece);
      put_in(node);
    });
  }

  function Wrapped(...args) {
    if (ctx !== null) {
      // All at the same rate, so that they can be laid over one another.
      args[0] = { ...args[0], sampleRate: ctx.sampleRate };
    }
    const c = new Orig(...args);
    P.seen.contexts++;
    if (ctx === null) {
      ctx = c;
      P.rate = c.sampleRate;
    }
    listen(c);
    return c;
  }
  Wrapped.prototype = Orig.prototype;
  Object.setPrototypeOf(Wrapped, Orig);
  window.AudioContext = Wrapped;
  if (window.webkitAudioContext) {
    window.webkitAudioContext = Wrapped;
  }

  AudioNode.prototype.connect = function (dest, ...rest) {
    P.seen.connects++;
    const kind = `${this.constructor.name} > ${dest && dest.constructor ? dest.constructor.name : typeof dest}`;
    P.seen.nodes[kind] = (P.seen.nodes[kind] ?? 0) + 1;
    if (taps.has(this.context) && dest === this.context.destination) {
      P.seen.routed++;
      connect.call(this, taps.get(this.context).into, ...rest);
    }
    return connect.call(this, dest, ...rest);
  };

  const start = AudioBufferSourceNode.prototype.start;
  AudioBufferSourceNode.prototype.start = function (...a) {
    P.seen.starts++;
    if (P.seen.sources.length < 24) {
      const b = this.buffer;
      let peak = 0;
      if (b) {
        const d = b.getChannelData(0);
        for (let i = 0; i < d.length; i += 5) {
          peak = Math.max(peak, Math.abs(d[i]));
        }
      }
      P.seen.sources.push({
        when: a[0],
        offset: a[1],
        now: +this.context.currentTime.toFixed(3),
        frames: b ? b.length : -1,
        channels: b ? b.numberOfChannels : -1,
        rate: b ? b.sampleRate : -1,
        peak: +peak.toFixed(4),
        speed: +this.playbackRate.value.toFixed(3),
      });
    }
    return start.apply(this, a);
  };
  const createGain = BaseAudioContext.prototype.createGain;
  BaseAudioContext.prototype.createGain = function () {
    const g = createGain.call(this);
    if (P.gains.length < 2000) {
      P.gains.push(g);
    }
    return g;
  };
  // A tone straight to the speakers: does the recording hear anything at all?
  P.beep = () => {
    const o = ctx.createOscillator();
    o.frequency.value = 440;
    const g = createGain.call(ctx);
    g.gain.value = 0.25;
    connect.call(o, g);
    g.connect(ctx.destination);
    o.start();
    o.stop(ctx.currentTime + 0.3);
  };
  if (window.AudioWorklet) {
    const addModule = AudioWorklet.prototype.addModule;
    AudioWorklet.prototype.addModule = function (url, ...a) {
      const entry = { url: String(url).split('/').pop(), state: 'waiting', at: performance.now() };
      P.seen.modules.push(entry);
      const promise = addModule.call(this, url, ...a);
      promise.then(
        () => {
          entry.state = 'loaded';
          entry.took = Math.round(performance.now() - entry.at);
        },
        (err) => {
          entry.state = `failed: ${err}`;
        }
      );
      return promise;
    };
  }

  P.state = () => (ctx === null ? 'none' : ctx.state);
  P.mark = (text) => {
    P.marks.push({ text, ctx: ctx === null ? -1 : ctx.currentTime, state: P.state(), perf: performance.now() });
  };
  const log = console.log;
  console.log = (...a) => {
    const text = a.join(' ');
    if (/^(soundtest|sound |bench|audio )/.test(text)) {
      P.mark(text);
    }
    log.apply(console, a);
  };

  // Ends the recording and lays the outputs over one another, as the
  // speakers do. It begins with the first sample of the first output and has
  // so many frames. With `only` it is that output alone, counted from 0.
  // Returns how many outputs there are.
  P.finish = (frames, only = -1) => {
    P.recording = false;
    P.mix = new Int16Array(0);
    if (frames <= 0) {
      return 0;
    }
    P.frames = frames;
    const begin = taps.get(ctx).stretches[0].at;
    const sum = new Float32Array(frames * 2);
    const outputs = [...taps.values()].filter((tap, i) => only < 0 || i === only);
    for (const { stretches } of outputs) {
      for (const stretch of stretches) {
        let to = Math.round((stretch.at - begin) / 1000 * P.rate) * 2;
        for (const piece of stretch.pieces) {
          for (let i = 0; i < piece.length; i++, to++) {
            if (to >= 0 && to < sum.length) {
              sum[to] += piece[i];
            }
          }
        }
      }
    }
    P.peak = 0;
    P.over = 0;
    P.mix = new Int16Array(sum.length);
    for (let i = 0; i < sum.length; i++) {
      const v = Math.abs(sum[i]);
      P.peak = Math.max(P.peak, v);
      // Anything beyond full scale is cut off at the speakers.
      P.over += v > 1 ? 1 : 0;
      P.mix[i] = Math.max(-1, Math.min(1, sum[i])) * 32767;
    }
    return taps.size;
  };

  // The finished recording as 16-bit stereo, base64 in pieces of `size`
  // frames.
  P.take = (from, size) => {
    const part = P.mix.subarray(from * 2, (from + size) * 2);
    const bytes = new Uint8Array(part.buffer, part.byteOffset, part.byteLength);
    let binary = '';
    for (let i = 0; i < bytes.length; i += 0x8000) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    }
    return btoa(binary);
  };
})();
