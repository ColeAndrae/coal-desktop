import WebKit

// Private WebKit world, independent of filtering and Dark Reader. Controls
// live inside the player so that Full Screen and theatre mode take them along.
enum WebPlayback {
    // Only the watch-page script needs access to the site's MediaSource.
    // Keep input, rendering and all browser APIs in the isolated world.
    static let tempo = Bundle.main.url(forResource:"youtube-audio",withExtension:"js")
        .flatMap { try? String(contentsOf:$0,encoding:.utf8) }
        .map { WKUserScript(source:$0,injectionTime:.atDocumentStart,forMainFrameOnly:true,in:.page) }
    static let speed = speedScript(showOverlay: UserDefaults.standard.bool(forKey:"showYouTubeSpeedOverlay"))

    static func speedScript(showOverlay:Bool) -> WKUserScript {
        WKUserScript(source:#"""
    (() => {
      if (!/^(?:www\.|m\.)?youtube(?:-nocookie)?\.com$/i.test(location.hostname)) return;
      const showOverlay = \#(showOverlay);
      const ads = '.ad-showing,.ad-interrupting';
      const editing = 'input,textarea,select,[role="textbox"],[role="searchbox"],[role="combobox"],[role="slider"],[role="dialog"]';
      const host = document.createElement('div');
      host.setAttribute('data-coal-speed', '');
      const root = host.attachShadow({mode:'open'});
      const style = document.createElement('style');
      style.textContent = `
        :host {
          position: absolute !important; top: 12px !important; left: 12px !important;
          z-index: 80 !important; width: max-content !important;
        }
        #panel {
          all: initial;
          display: flex; align-items: center; padding: 2px; border-radius: 7px;
          background: rgba(16,18,22,.74); color: white; opacity: .54;
          font: 500 12px/1 "Roboto Mono",ui-monospace,Menlo,monospace;
          font-variant-numeric: tabular-nums; direction: ltr;
          user-select: none; -webkit-user-select: none; transition: opacity .1s;
        }
        :host([hidden]) { display: none !important }
        :host([expanded]) #panel, :host([lit]) #panel { opacity: 1 }
        button {
          all: unset; height: 24px; min-width: 25px; text-align: center;
          border-radius: 5px; cursor: pointer; color: inherit; font: inherit;
        }
        #rate { min-width: 46px; padding: 0 3px }
        button:hover, button:focus-visible { background: #ffffff21; color: #a0ded7 }
        button:focus-visible { outline: 1px solid #8abeb7 }
        button + button { display: none; font-size: 16px }
        :host([expanded]) button { display: block }
        @media (prefers-reduced-motion: reduce) { #panel { transition: none } }
      `;
      // YouTube resets background, padding and font on the host element.
      const panel = document.createElement('div');
      panel.id = 'panel';
      root.append(style, panel);
      let player, video, timer, pending, lastStep = -Infinity;
      // Request WebKit's interactive audio latency during adjustments. No
      // nodes or media connections: the player owns pitch, volume and output.
      let clock, release;
      function releaseClock() {
        clearTimeout(release);
        if (!clock) return;
        clock.close().catch(() => {});
        clock = null;
      }
      function adjustClock() {
        try {
          if (!clock) clock = new AudioContext({latencyHint:'interactive'});
          if (clock.state === 'suspended') clock.resume().catch(() => {});
          clearTimeout(release);
          release = setTimeout(releaseClock, 3500);
        } catch { /* Speed controls also work without Web Audio. */ }
      }
      window.addEventListener('pagehide',releaseClock);
      function cancel() {
        if (!pending) return;
        clearTimeout(pending.timer);
        pending = null;
      }
      function valid() {
        return video?.isConnected && player?.contains(video) && !player.matches(ads) &&
          video.playbackRate !== 16 && watchPage();
      }
      // On this WebKit build, crossing exactly 1 stalls the picture for
      // ~200 ms. The adjacent JS double (Math.fround(...) === 1) keeps
      // pitch correction warm. Only prime streams, once at metadata load.
      function normalRate() {
        return video.preservesPitch && video.currentSrc.startsWith('blob:') &&
          !video.webkitCurrentPlaybackTargetIsWireless ? 1 + Number.EPSILON : 1;
      }
      function prepareStream() {
        if (!valid() || pending || video.playbackRate !== 1 || video.defaultPlaybackRate !== 1) return;
        const normal = normalRate();
        if (normal !== 1) {
          try { video.playbackRate = normal; } catch {}
        }
      }
      function apply() {
        const request = pending;
        cancel();
        if (request && valid() && request.base === video.playbackRate &&
            request.url === location.href && request.source === video.currentSrc &&
            request.rate !== video.playbackRate) {
          try { video.playbackRate = request.rate; } catch {}
        }
        draw();
      }
      function draw() {
        if (!video || !player) return;
        const hide = player.matches(ads) || video.playbackRate === 16;
        if (hide || (pending && pending.base !== video.playbackRate)) cancel();
        if (!showOverlay) return;
        if (host.hidden !== hide) host.hidden = hide;
        if (hide) return;
        const rate = pending?.rate ?? video.playbackRate;
        const value = rate.toFixed(2).replace(/(\.\d)0$/, '$1') + '×';
        if (label.textContent !== value) {
          label.textContent = value;
          label.setAttribute('aria-label', value + ' playback speed. Reset to normal');
        }
      }
      function change(delta) {
        if (!valid() || !video.getClientRects().length) return false;
        const base = video.playbackRate;
        const from = pending?.base === base ? pending.rate : base;
        const next = delta ? Math.round(from * 100 + delta) / 100 : 1;
        const rate = next === 1 ? normalRate() : Math.min(4, Math.max(0.25, next));
        const now = performance.now();
        const continuing = now - lastStep < 360;
        lastStep = delta ? now : -Infinity;
        cancel();
        // Apply each step immediately once the continuous clock owns
        // audio. Coalesce only during startup or with native playback.
        if (rate !== base) {
          pending = {base, rate, url:location.href, source:video.currentSrc};
          const smooth = !video.paused &&
            !video.dispatchEvent(new Event('coal-tempo',{cancelable:true}));
          if (!video.paused && !smooth) adjustClock();
          if (delta && !video.paused && (!smooth || video.audioTracks?.[0]?.enabled)) {
            pending.timer = setTimeout(apply, continuing ? 295 : 110);
          } else apply();
        }
        draw();
        if (!showOverlay) return true;
        host.setAttribute('lit','');
        clearTimeout(timer);
        timer = setTimeout(() => host.removeAttribute('lit'), 750);
        return true;
      }
      function button(id, caption, title, key, delta) {
        const el = document.createElement('button');
        el.id = id;
        el.type = 'button';
        el.textContent = caption;
        el.title = title + ' (' + key + ')';
        el.setAttribute('aria-label', title);
        el.setAttribute('aria-keyshortcuts', key);
        el.addEventListener('click', () => change(delta));
        panel.append(el);
        return el;
      }
      const label = button('rate','','Reset to 1×','R',0);
      button('slower','−','Slower by 0.1×','S',-10);
      button('faster','+','Faster by 0.1×','D',10);
      let hovered = false;
      function expand() {
        host.toggleAttribute('expanded', hovered || !!root.activeElement);
      }
      host.addEventListener('pointerenter', () => { hovered = true; expand(); });
      host.addEventListener('pointerleave', () => { hovered = false; expand(); });
      root.addEventListener('focusin', expand);
      root.addEventListener('focusout', () => queueMicrotask(expand));
      for (const type of ['pointerdown','pointerup','mousedown','mouseup','click','dblclick','touchstart','touchend']) {
        root.addEventListener(type, e => {
          e.stopPropagation();
          if (type === 'mousedown') e.preventDefault();
        });
      }

      function watchPage() {
        return /^\/(?:watch\/?$|(?:shorts|live|embed)\/)/.test(location.pathname);
      }
      const playerChanges = new MutationObserver(draw);
      function attach() {
        const next = watchPage() && (document.querySelector('ytd-reel-video-renderer[is-active] #shorts-player')
          || document.getElementById('movie_player') || document.querySelector('#player .html5-video-player'));
        const media = next && next.querySelector('video.html5-main-video');
        if (next !== player) {
          playerChanges.disconnect();
          player = next;
          if (player) playerChanges.observe(player,{attributes:true,attributeFilter:['class']});
        }
        if (video !== media) { cancel(); lastStep = -Infinity; }
        video = media;
        if (!media) { host.remove(); return; }
        if (showOverlay && host.parentNode !== player) player.append(host);
        draw();
      }
      // Reconnect on SPA navigation and media replacement. No polling or
      // per-frame callbacks, and no rate writes in response to YouTube's UI.
      new MutationObserver(() => {
        if (!video?.isConnected || (showOverlay && !host.isConnected) || !player.contains(video)) attach();
      }).observe(document,{childList:true,subtree:true});
      for (const name of ['yt-navigate-finish','yt-player-updated','yt-page-data-updated','fullscreenchange'])
        document.addEventListener(name, attach, true);
      for (const name of ['yt-navigate-start','emptied','pagehide'])
        window.addEventListener(name, e => {
          if (pending && (name !== 'emptied' || e.target === video)) { cancel(); draw(); }
        },true);
      for (const name of ['loadedmetadata','playing','ratechange']) {
        document.addEventListener(name, e => {
          if (e.target === video) draw();
          else if (e.target instanceof HTMLVideoElement) attach();
          if (name === 'loadedmetadata' && e.target === video) prepareStream();
        },true);
      }
      window.addEventListener('keydown', e => {
        if (e.defaultPrevented || e.isComposing || e.metaKey || e.ctrlKey || e.altKey || e.shiftKey) return;
        const key = e.key.toLowerCase();
        if (!['s','d','r'].includes(key) || !watchPage()) return;
        if (e.composedPath().some(n => n instanceof Element && (n.isContentEditable || n.matches(editing)))) return;
        if (!video?.isConnected) attach();
        if (change(key === 's' ? -10 : key === 'd' ? 10 : 0)) {
          e.preventDefault();
          e.stopImmediatePropagation();
        }
      }, true);
      attach();
    })();
    """#, injectionTime:.atDocumentStart, forMainFrameOnly:false, in:.defaultClient)
    }
}
