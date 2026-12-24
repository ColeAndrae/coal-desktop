// Keep one pitch-preserving clock for clear, standalone WebM/Opus audio.
// Operates only in memory, on the active watch page. No fetch or native bridge.
(() => {
  if (
    !/^(?:www\.|m\.)?youtube\.com$/.test(location.hostname) ||
    !window.MediaSource ||
    !window.AudioWorkletNode ||
    !window.SourceBuffer
  )
    return;

  // Waveform similarity overlap-add. Read at the original sample rate,
  // moving the next grain by the requested speed. Match both channels at
  // the same offset to retain stereo phase and crossfade each join.
  function install() {
    class Tempo extends AudioWorkletProcessor {
      constructor() {
        super();
        this.buffers = [];
        this.position = 0;
        this.speed = 1;
        this.next = -1;
        this.block = Math.round(sampleRate * 0.016);
        this.overlap = Math.round(sampleRate * 0.008);
        this.search = Math.round(sampleRate * 0.01);
        this.carry = [new Float32Array(this.overlap), new Float32Array(this.overlap)];
        this.out = [new Float32Array(this.block), new Float32Array(this.block)];
        this.index = this.block;
        this.fade = Float32Array.from(
          { length: this.overlap },
          (_, i) => 0.5 - 0.5 * Math.cos((Math.PI * i) / this.overlap),
        );
        this.port.onmessage = ({ data: d }) => {
          if (d.audio) {
            this.buffers.push(d);
            if (this.buffers.length > 3) this.buffers.shift();
            this.port.postMessage({
              key: d.key,
              begin: d.start / sampleRate,
              end: (d.start + d.audio[0].length) / sampleRate,
            });
          } else if (d.play) {
            const elapsed = Math.max(0, Math.min(0.04, currentTime - d.clock));
            const target = (d.at + elapsed * d.speed) * sampleRate;
            const drift = target - (this.position - (this.block - this.index));
            if (!this.playing || d.seek || Math.abs(drift) > sampleRate * 0.25) {
              this.position = target;
              this.next = -1;
              this.index = this.block;
              this.correction = 0;
            } else {
              // Small discrepancies must never make playback jump or repeat.
              this.correction =
                Math.abs(drift) < sampleRate * 0.015
                  ? 0
                  : Math.max(-0.035, Math.min(0.035, (drift / sampleRate) * 0.45));
            }
            this.speed = d.speed;
            this.playing = true;
          } else {
            this.playing = false;
          }
        };
      }
      // Evaluate every fourth sample, then refine the best lag at full
      // lag resolution. Prefer the exact continuation at normal speed.
      align(audio, want, lo, hi) {
        if (this.next < 0) return want;
        if (this.next >= lo && this.next <= hi && Math.abs(this.next - want) < 3) return this.next;
        const tail = this.carry[0],
          count = this.overlap;
        let best = want,
          high = -Infinity,
          ref = 0;
        for (let i = 0; i < count; i += 4) ref += tail[i] * tail[i];
        if (ref < 1e-10) return want;
        for (let step = 4; step >= 1; step -= 3) {
          const a = step === 4 ? lo : Math.max(lo, best - 4),
            b = step === 4 ? hi : Math.min(hi, best + 4);
          for (let j = a; j <= b; j += step) {
            let sum = 0,
              power = 0;
            for (let i = 0; i < count; i += 4) {
              const x = audio[j + i];
              sum += tail[i] * x;
              power += x * x;
            }
            const score = (2 * sum) / (ref + power) - (0.06 * Math.abs(j - want)) / this.search;
            if (score > high) {
              best = j;
              high = score;
            }
          }
        }
        return best;
      }
      grain() {
        const start = Math.round(this.position),
          n = this.block,
          k = this.overlap;
        let buf;
        for (const part of this.buffers)
          if (start >= part.start && start + n + k <= part.start + part.audio[0].length) buf = part;
        if (!buf) return false;
        const want = start - buf.start;
        if (this.next >= 0) this.next -= buf.start;
        const at = this.align(
          buf.audio[0],
          want,
          Math.max(0, want - this.search),
          Math.min(buf.audio[0].length - n - k, want + this.search),
        );
        for (let c = 0; c < 2; c++) {
          const input = buf.audio[c] || buf.audio[0],
            out = this.out[c],
            tail = this.carry[c];
          let i = 0;
          if (this.next >= 0)
            for (; i < k; i++) out[i] = tail[i] + (input[at + i] - tail[i]) * this.fade[i];
          // WebKit briefly fades the old track out. Start at zero to
          // avoid a step in the waveform at the handoff.
          else if (!this.started)
            for (; i < k; i++) out[i] = input[at + i] * Math.sqrt(i / k);
          for (; i < n; i++) out[i] = input[at + i];
          for (i = 0; i < k; i++) tail[i] = input[at + n + i];
        }
        this.started = true;
        this.next = buf.start + at + n;
        this.position += n * (this.speed + this.correction);
        this.index = 0;
        return true;
      }
      process(_, outputs) {
        const output = outputs[0];
        if (!this.playing || !output[0]) return true;
        for (let i = 0; i < output[0].length; i++) {
          if (this.index === this.block && !this.grain()) {
            this.playing = false;
            this.port.postMessage({ underrun: true });
            break;
          }
          for (let c = 0; c < output.length; c++) output[c][i] = this.out[c][this.index];
          this.index++;
        }
        return true;
      }
    }

    registerProcessor('tempo', Tempo);
  }

  // YouTube delivers the Opus initialization header followed by discrete
  // clusters. Accept only the known timestamp layout and a 1 ms scale.
  const sources = new WeakMap();
  const isWatch = () => location.pathname === '/watch';
  // Prepare the worklet before a keypress. Creating it mid-sentence
  // can itself interrupt the playback device. No decoded data, connections
  // or changes to track selection until a speed command.
  let active, primed;
  function prepare() {
    const ctx = new AudioContext({ latencyHint: 'interactive' });
    const url = URL.createObjectURL(
      new Blob(['(', install.toString(), ')()'], { type: 'text/javascript' }),
    );
    const loaded = ctx.audioWorklet
      .addModule(url)
      .then(
        () => true,
        () => false,
      )
      .finally(() => URL.revokeObjectURL(url));
    return { ctx, loaded };
  }
  function prime() {
    if (!active && !primed && isWatch()) {
      primed = prepare();
    }
  }
  function unprime() {
    if (primed) primed.ctx.close().catch(() => {});
    primed = null;
  }
  document.addEventListener('yt-navigate-start', unprime);
  window.addEventListener('pagehide', unprime);
  // WebKit may receive a whole cluster, a partial header, or a run of
  // clusters. Use the EBML element size, never scan inside Opus packets.
  const maxBytes = 512 * 1024;
  const magic = (a, b, c, d) => (bytes) =>
    bytes[0] === a && bytes[1] === b && bytes[2] === c && bytes[3] === d;
  const header = magic(0x1a, 0x45, 0xdf, 0xa3),
    cluster = magic(0x1f, 0x43, 0xb6, 0x75);
  function remember(info, bytes, at, offset) {
    if (bytes[at] !== 0xe7) return;
    const n = bytes[at + 1] - 128;
    if (!(n >= 1 && n <= 5) || at + 2 + n > bytes.length) return;
    let ms = 0;
    for (let i = 0; i < n; i++) ms = ms * 256 + bytes[at + 2 + i];
    const start = ms / 1000 + offset;
    info.parts = info.parts.filter((p) => p.start !== start).slice(-11);
    info.parts.push({ start, bytes: bytes.slice() });
    info.parts.sort((a, b) => a.start - b.start);
    if (active?.info === info) active.fill();
  }
  function append(info, bytes, offset) {
    if (header(bytes)) {
      if (active?.info === info) active.stop();
      info.header = bytes.length <= 8192 ? bytes.slice() : null;
      info.pending = null;
      info.parts = [];
      if (info.header) prime();
      return;
    }
    if (!info.header || !Number.isFinite(offset)) return;
    if (info.pending && !cluster(bytes) && info.offset === offset) {
      const joined = new Uint8Array(info.pending.length + bytes.length);
      joined.set(info.pending);
      joined.set(bytes, info.pending.length);
      bytes = joined;
    }
    info.pending = null;
    info.offset = offset;
    while (bytes.length) {
      if (bytes.length < 5) break;
      if (!cluster(bytes)) return;
      const n = Math.clz32(bytes[4]) - 23;
      if (n < 1 || n > 4) return;
      const at = 4 + n;
      if (bytes.length < at) break;
      let size = bytes[4] & (255 >> n);
      for (let i = 5; i < at; i++) size = size * 256 + bytes[i];
      const end = at + size;
      if (end > maxBytes) return;
      if (bytes.length < end) break;
      remember(info, bytes.subarray(0, end), at, offset);
      bytes = bytes.subarray(end);
    }
    if (bytes.length) info.pending = bytes.slice();
  }
  const add = MediaSource.prototype.addSourceBuffer;
  MediaSource.prototype.addSourceBuffer = function (type) {
    const buffer = add.apply(this, arguments);
    if (!/^audio\/webm\s*;\s*codecs=["']?opus["']?$/i.test(type)) return buffer;
    const info = { parts: [] };
    sources.set(buffer, info);
    const write = buffer.appendBuffer;
    buffer.addEventListener('abort', () => {
      info.pending = null;
    });
    buffer.appendBuffer = function (data) {
      const result = write.apply(this, arguments);
      try {
        if (isWatch() && data.byteLength && data.byteLength <= maxBytes) {
          append(
            info,
            new Uint8Array(data.buffer || data, data.byteOffset || 0, data.byteLength),
            buffer.timestampOffset,
          );
        } else info.pending = null;
      } catch {
        info.pending = null;
      }
      return result;
    };
    return buffer;
  };

  function eligible(v) {
    const player = document.getElementById('movie_player');
    return (
      isWatch() &&
      player?.contains(v) &&
      !player.matches('.ad-showing,.ad-interrupting') &&
      v.isConnected &&
      v.currentSrc.startsWith('blob:') &&
      v.audioTracks?.length === 1 &&
      !v.mediaKeys &&
      !v.webkitCurrentPlaybackTargetIsWireless &&
      v.preservesPitch &&
      v.playbackRate >= 0.25 &&
      v.playbackRate <= 4
    );
  }
  function start(v, track, info) {
    const { ctx, loaded } = primed || prepare();
    primed = null;
    const gain = ctx.createGain(),
      ready = new Map(),
      loading = new Set();
    const events = new AbortController();
    let node,
      owns = false,
      closed = false,
      running = !v.paused,
      timeout,
      waiting = false;
    const sr = ctx.sampleRate;
    const on = (target, type, fn) => target.addEventListener(type, fn, { signal: events.signal });
    function stop() {
      if (closed) return;
      closed = true;
      clearTimeout(timeout);
      events.abort();
      if (active?.stop === stop) active = null;
      if (node) {
        node.port.close();
        node.disconnect();
      }
      gain.disconnect();
      ctx.close().catch(() => {});
      if (owns && !track.enabled) track.enabled = true;
    }
    function valid() {
      return eligible(v) && v.audioTracks[0] === track && track.enabled !== owns;
    }
    function level() {
      gain.gain.value = v.muted ? 0 : v.volume;
    }
    function sync() {
      if (closed) return;
      if (!valid()) return stop();
      if (!node) return;
      if (v.paused || v.ended || waiting || v.seeking || !running || v.readyState < 2) {
        node.port.postMessage({ play: false });
        return;
      }
      const time = v.currentTime;
      let remaining = -Infinity;
      for (const { begin, end } of ready.values())
        if (begin <= time + 0.001) remaining = Math.max(remaining, end - time);
      if (remaining < Math.max(0.12, ((ctx.outputLatency || 0) + 0.06) * v.playbackRate)) {
        if (owns) stop();
        return;
      }
      if (ctx.state !== 'running') return stop();
      if (!owns) {
        // Do not change YouTube's mute/volume state. Turn off only
        // this native track once its replacement has acknowledged PCM.
        level();
        owns = true;
        track.enabled = false;
        if (track.enabled) return stop();
        clearTimeout(timeout);
      }
      node.port.postMessage({
        play: true,
        speed: v.playbackRate,
        at: time + Math.min(0.32, ctx.outputLatency || 0) * v.playbackRate,
        clock: ctx.currentTime,
      });
    }
    // Decode only the current and following cluster. Include the prior
    // packet history so Opus priming never leaves a seam between buffers.
    async function decode(part, previous) {
      const start = part.start;
      loading.add(start);
      try {
        const pieces = [info.header];
        if (previous) pieces.push(previous.bytes);
        pieces.push(part.bytes);
        const buf = await ctx.decodeAudioData(await new Blob(pieces).arrayBuffer());
        if (closed) return;
        if (buf.numberOfChannels < 1 || buf.numberOfChannels > 2 || buf.duration > 32 || buf.duration < 0.2)
          return stop();
        // Do not pair across a missing cluster. A wrong timeline must
        // never take over from the native audio track.
        if (previous && start - previous.start >= buf.duration) return stop();
        const offset = previous ? previous.start : start;
        const audio = Array.from({ length: buf.numberOfChannels }, (_, i) => buf.getChannelData(i).slice());
        const from = Math.round(offset * sr);
        node.port.postMessage(
          { audio, start: from, key: start },
          audio.map((a) => a.buffer),
        );
      } catch {
        if (!closed) stop();
      }
    }
    function fill() {
      if (closed || !node) return;
      const parts = info.parts;
      const i = parts.findLastIndex((p) => p.start <= v.currentTime + 0.005);
      if (i < 0) return;
      for (let j = i; j <= i + 1 && j < parts.length; j++) {
        const p = parts[j],
          prev = parts[j - 1];
        if (!ready.has(p.start) && !loading.has(p.start) && loading.size < 2)
          decode(p, prev && p.start - prev.start < 12 ? prev : null);
      }
    }
    active = { info, stop, fill, video: v };
    timeout = setTimeout(stop, 1800);
    Promise.all([ctx.resume(), loaded])
      .then(([, ok]) => {
        if (!ok) return stop();
        if (closed) return;
        node = new AudioWorkletNode(ctx, 'tempo', {
          numberOfInputs: 0,
          numberOfOutputs: 1,
          outputChannelCount: [2],
        });
        node.onprocessorerror = stop;
        node.port.onmessage = ({ data }) => {
          if (data.underrun) return stop();
          loading.delete(data.key);
          ready.set(data.key, data);
          if (ready.size > 3) ready.delete(ready.keys().next().value);
          sync();
        };
        node.connect(gain).connect(ctx.destination);
        fill();
      })
      .catch(stop);
    on(v, 'volumechange', level);
    on(v, 'playing', () => {
      running = true;
      waiting = false;
      fill();
      sync();
    });
    on(v, 'pause', () => {
      running = false;
      sync();
    });
    on(v, 'waiting', () => {
      waiting = true;
      sync();
    });
    // Return the native track before the player replaces its seek ranges.
    on(v, 'seeking', stop);
    on(v.audioTracks, 'change', () => {
      if (!valid()) stop();
    });
    on(v, 'emptied', stop);
    on(v, 'abort', stop);
    on(v, 'loadstart', stop);
    on(v, 'ratechange', () => sync());
    on(v, 'timeupdate', () => {
      fill();
      sync();
    });
    on(ctx, 'statechange', () => {
      if (owns && ctx.state !== 'running') stop();
    });
    for (const name of ['encrypted', 'ended', 'error', 'webkitcurrentplaybacktargetiswirelesschanged'])
      on(v, name, stop);
    on(window, 'pagehide', stop);
    on(document, 'yt-navigate-start', stop);
    on(document, 'yt-player-updated', () => {
      if (!valid()) stop();
    });
  }
  document.addEventListener(
    'coal-tempo',
    (e) => {
      const v = e.target;
      if (!(v instanceof HTMLVideoElement) || !eligible(v)) return;
      if (active && active.video !== v) active.stop();
      const track = v.audioTracks[0],
        info = sources.get(track.sourceBuffer);
      if (!info?.header || !info.parts.length || v.seeking || !Number.isFinite(v.duration)) return;
      if (!active && track.enabled && !v.paused && v.readyState >= 2) {
        try {
          start(v, track, info);
        } catch {
          active?.stop();
        }
      }
      if (active) e.preventDefault();
    },
    true,
  );
})();
