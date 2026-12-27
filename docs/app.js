(() => {
  const SOURCE_URL = window.location.protocol.startsWith("http")
    ? new URL("./source.json", window.location.href).href
    : "https://dam-creator.github.io/CampusBoard/source.json";
  const BEIJING_HEALTH_URL = "https://47.94.250.140/byra/api/health.json";
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* ------------------------------------------------------------------------
     1. LIVING FLUID WEBGL BACKDROP (Voyager-inspired silk caustics + rings)
     ------------------------------------------------------------------------ */
  function initFluidBackdrop() {
    const canvas = document.getElementById("fluid-canvas");
    if (!canvas) return;

    const gl = canvas.getContext("webgl", { alpha: false, antialias: false, powerPreference: "low-power" });
    if (!gl) {
      initFallbackCanvas(canvas);
      return;
    }

    const vertSrc = `
      attribute vec2 a_pos;
      void main() {
        gl_Position = vec4(a_pos, 0.0, 1.0);
      }
    `;

    const fragSrc = `
      precision highp float;
      uniform vec2 u_res;
      uniform float u_time;
      uniform float u_scroll;
      uniform vec2 u_pointer;

      float hash(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
      }

      float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
          mix(hash(i + vec2(0.0, 0.0)), hash(i + vec2(1.0, 0.0)), u.x),
          mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
          u.y
        );
      }

      float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.52;
        mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
        for (int i = 0; i < 4; i++) {
          v += a * noise(p);
          p = rot * p * 2.02 + vec2(1.7, 9.2);
          a *= 0.5;
        }
        return v;
      }

      void main() {
        vec2 uv = gl_FragCoord.xy / u_res.xy;
        vec2 p = (gl_FragCoord.xy - 0.5 * u_res.xy) / min(u_res.x, u_res.y);

        float t = u_time * 0.24;
        vec2 ptr = (u_pointer - 0.5) * 0.34;
        vec2 q = p * 1.35 + vec2(ptr.x, -ptr.y + u_scroll * 0.68);

        // Dual-pass domain-warped liquid mercury & Voyager aurora caustics
        vec2 warp1 = vec2(
          fbm(q + vec2(t * 0.85, -t * 0.52)),
          fbm(q + vec2(-t * 0.62, t * 0.74) + vec2(4.1, 1.9))
        );
        vec2 warp2 = vec2(
          fbm(q + 1.8 * warp1 + vec2(1.7, 3.2) - t * 0.35),
          fbm(q + 1.8 * warp1 + vec2(6.3, 2.8) + t * 0.30)
        );
        float field = fbm(q + 2.35 * warp2 + vec2(u_scroll * 0.42, -t * 0.4));

        // Luminous flowing optical silk crests
        float crest = pow(clamp(1.0 - abs(field - 0.51) * 3.1, 0.0, 1.0), 2.1);
        float ribbon = smoothstep(0.24, 0.84, field);
        float filament = pow(clamp(1.0 - abs(warp2.x - 0.52) * 5.0, 0.0, 1.0), 3.0);

        // Voyager-inspired obsidian cosmos with living glacial cobalt, pearl silver & iridescent indigo
        vec3 obsidian = vec3(0.025, 0.032, 0.052);
        vec3 deepCobalt = mix(vec3(0.09, 0.22, 0.46), vec3(0.15, 0.20, 0.44), sin(u_scroll * 2.8) * 0.5 + 0.5);
        vec3 cyanGlint = vec3(0.36, 0.72, 1.0);
        vec3 pearlSilver = vec3(0.84, 0.90, 0.98);
        vec3 irisViolet = vec3(0.54, 0.58, 0.98);

        vec3 col = obsidian;
        col = mix(col, deepCobalt, ribbon * 0.66);
        col += mix(pearlSilver, cyanGlint, 0.48 + 0.38 * sin(u_scroll * 3.5 + uv.x * 2.4 + t)) * crest * 0.42;
        col += mix(cyanGlint, irisViolet, uv.y) * filament * 0.20;

        // Subtle Voyager concentric orbital radar waves radiating from upper-right
        vec2 ringOrigin = p - vec2(0.34 - ptr.x * 0.45, 0.22 - u_scroll * 0.26);
        float dist = length(ringOrigin);
        float rings = smoothstep(0.978, 1.0, cos(dist * 32.0 - t * 2.8)) * exp(-dist * 1.55) * 0.16;
        col += vec3(0.72, 0.86, 1.0) * rings;

        // Luminous upper atmospheric horizon glow
        float bloom = exp(-length(p - vec2(-0.08 + ptr.x * 0.2, 0.44)) * 1.45) * 0.22;
        col += mix(cyanGlint, pearlSilver, 0.4) * bloom;

        // Gentle film grain to prevent gradient banding on OLED displays
        float grain = (hash(gl_FragCoord.xy + fract(u_time)) - 0.5) * 0.014;
        col += grain;

        gl_FragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
      }
    `;

    function compile(type, source) {
      const s = gl.createShader(type);
      gl.shaderSource(s, source);
      gl.compileShader(s);
      return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : null;
    }

    const vs = compile(gl.VERTEX_SHADER, vertSrc);
    const fs = compile(gl.FRAGMENT_SHADER, fragSrc);
    if (!vs || !fs) {
      initFallbackCanvas(canvas);
      return;
    }

    const prog = gl.createProgram();
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
      initFallbackCanvas(canvas);
      return;
    }
    gl.useProgram(prog);

    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    const posLoc = gl.getAttribLocation(prog, "a_pos");
    gl.enableVertexAttribArray(posLoc);
    gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);

    const uRes = gl.getUniformLocation(prog, "u_res");
    const uTime = gl.getUniformLocation(prog, "u_time");
    const uScroll = gl.getUniformLocation(prog, "u_scroll");
    const uPtr = gl.getUniformLocation(prog, "u_pointer");

    let targetPtr = { x: 0.5, y: 0.4 };
    let smoothPtr = { x: 0.5, y: 0.4 };
    let smoothScroll = 0;

    function resize() {
      const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
      canvas.width = Math.floor(window.innerWidth * dpr);
      canvas.height = Math.floor(window.innerHeight * dpr);
      gl.viewport(0, 0, canvas.width, canvas.height);
    }
    resize();
    window.addEventListener("resize", resize, { passive: true });
    window.addEventListener("pointermove", (e) => {
      targetPtr.x = e.clientX / Math.max(window.innerWidth, 1);
      targetPtr.y = e.clientY / Math.max(window.innerHeight, 1);
    }, { passive: true });

    const start = performance.now();
    function frame(now) {
      const maxScroll = Math.max(document.documentElement.scrollHeight - window.innerHeight, 1);
      const scrollNorm = window.scrollY / maxScroll;
      smoothScroll += (scrollNorm - smoothScroll) * 0.08;
      smoothPtr.x += (targetPtr.x - smoothPtr.x) * 0.06;
      smoothPtr.y += (targetPtr.y - smoothPtr.y) * 0.06;

      gl.uniform2f(uRes, canvas.width, canvas.height);
      gl.uniform1f(uTime, reducedMotion ? 1.4 : (now - start) * 0.001);
      gl.uniform1f(uScroll, smoothScroll);
      gl.uniform2f(uPtr, smoothPtr.x, smoothPtr.y);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

      if (!reducedMotion) requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);
  }

  function initFallbackCanvas(canvas) {
    const ctx = canvas.getContext("2d");
    if (!ctx) return;
    function draw(now) {
      const w = window.innerWidth;
      const h = window.innerHeight;
      if (canvas.width !== w) canvas.width = w;
      if (canvas.height !== h) canvas.height = h;
      const t = (now || 0) * 0.0004;
      ctx.fillStyle = "#06070a";
      ctx.fillRect(0, 0, w, h);
      const g1 = ctx.createRadialGradient(
        w * (0.35 + 0.14 * Math.sin(t)), h * (0.28 + 0.1 * Math.cos(t * 0.8)), 20,
        w * 0.5, h * 0.4, Math.max(w, h) * 0.72
      );
      g1.addColorStop(0, "rgba(130, 178, 255, 0.24)");
      g1.addColorStop(0.5, "rgba(210, 224, 245, 0.07)");
      g1.addColorStop(1, "rgba(6, 7, 10, 0)");
      ctx.fillStyle = g1;
      ctx.fillRect(0, 0, w, h);
      if (!reducedMotion) requestAnimationFrame(draw);
    }
    requestAnimationFrame(draw);
  }

  // Both previews share one chrome template. Only the home preview has live tab buttons.
  function mountChrome(phone, onSelect) {
    const chrome = document.getElementById("phone-chrome").content.cloneNode(true);
    const bar = chrome.querySelector(".liquid-bar");
    const pill = bar.querySelector(".liquid-tab-pill");
    const tabs = Array.from(bar.querySelectorAll(".ios-tab"), (label, index) => {
      if (!onSelect) return label;
      const button = document.createElement("button");
      button.type = "button";
      button.className = label.className;
      button.append(...label.childNodes);
      button.addEventListener("click", () => onSelect(index));
      label.replaceWith(button);
      return button;
    });
    phone.querySelector(".phone-screen").append(chrome);
    let current = -1;
    let stretch;
    return (index) => {
      if (current === index) return;
      pill.style.transform = "translate3d(" + index * 100 + "%,0,0)";
      if (current >= 0 && !reducedMotion) {
        stretch?.cancel();
        stretch = pill.animate([
          { scale: "1 1" }, { scale: "1.27 .85", offset: .34 },
          { scale: ".94 1.05", offset: .74 }, { scale: "1 1" }
        ], { duration: 570, easing: "ease-in-out" });
      }
      current = index;
      tabs.forEach((tab, i) => {
        tab.classList.toggle("is-current", i === index);
        if (onSelect) tab.setAttribute("aria-pressed", i === index);
      });
    };
  }

  // Keep elapsed time local to each phone. Offscreen previews never race ahead.
  function previewClock(phone, advance) {
    const control = document.querySelector('[aria-controls="' + phone.id + '"]');
    const label = control.getAttribute("aria-label");
    let visible = false;
    let paused = false;
    let held = false;
    let frameId;
    let previous;
    function frame(now) {
      advance(Math.min(100, now - previous));
      previous = now;
      frameId = requestAnimationFrame(frame);
    }
    function refresh() {
      cancelAnimationFrame(frameId);
      const running = !reducedMotion && visible && !paused && !held && !document.hidden;
      phone.classList.toggle("is-paused", !running);
      if (running) {
        previous = performance.now();
        frameId = requestAnimationFrame(frame);
      }
    }
    control.addEventListener("click", () => {
      paused = !paused;
      control.classList.toggle("resume", paused);
      control.setAttribute("aria-label", paused ? label.replace("Pause", "Play") : label);
      if (control.textContent) control.textContent = paused ? "Play preview" : "Pause preview";
      refresh();
    });
    new IntersectionObserver(([entry]) => {
      visible = entry.isIntersecting;
      refresh();
    }, { threshold: .15 }).observe(phone);
    document.addEventListener("visibilitychange", refresh);
    return (value) => {
      held = value;
      refresh();
    };
  }

  function selectButton(buttons, active) {
    buttons.forEach((button) => {
      button.classList.toggle("is-active", button === active);
      button.setAttribute("aria-pressed", button === active);
    });
  }

  function initHeroPhone() {
    const phone = document.getElementById("hero-phone");
    const modes = document.querySelectorAll(".mode-btn");
    const scroller = phone.querySelector(".hero-scroll-track");
    const pages = [...phone.querySelectorAll(".hero-page")];
    const tourStart = 13400;
    const tabDuration = 2550;
    const loop = tourStart + (pages.length - 1) * tabDuration;
    let elapsed = 0;
    let showing = -1;
    let scrollRange = 0;
    let interacted = false;
    let hovering = false;
    let touching = false;
    let idle;
    const setTab = mountChrome(phone, (index) => {
      interact();
      preview(index);
    });

    function preview(index) {
      if (showing === index) return;
      showing = index;
      setTab(index);
      pages.forEach((page, i) => {
        page.classList.toggle("is-active", i === index);
        page.classList.toggle("is-before", i < index);
        page.inert = i !== index;
        page.setAttribute("aria-hidden", i !== index);
      });
    }
    preview(0);
    const measure = new ResizeObserver(() => {
      scrollRange = Math.max(0, scroller.scrollHeight - scroller.clientHeight);
    });
    measure.observe(scroller);
    measure.observe(scroller.firstElementChild);
    const ease = (t) => (1 - Math.cos(Math.PI * t)) / 2;
    const hold = previewClock(phone, (delta) => {
      elapsed = (elapsed + delta) % loop;
      const t = elapsed;
      if (t >= tourStart) {
        preview(1 + Math.floor((t - tourStart) / tabDuration));
        return;
      }
      preview(0);
      const progress = t < 1800 ? 0 : t < 8400 ? ease((t - 1800) / 6600)
        : t < 9900 ? 1 : t < 12700 ? 1 - ease((t - 9900) / 2800) : 0;
      scroller.scrollTop = progress * scrollRange;
    });

    function release() {
      clearTimeout(idle);
      if (hovering || touching || phone.querySelector(":focus-visible")) return;
      if (!interacted) return hold(false);
      idle = setTimeout(() => {
        // Rejoin the upward leg at the actual scroll offset, without a jump.
        const fraction = scrollRange ? Math.min(1, Math.max(0, scroller.scrollTop / scrollRange)) : 0;
        elapsed = showing ? tourStart + (showing - 1) * tabDuration
          : fraction ? 9900 + 2800 * Math.acos(2 * fraction - 1) / Math.PI : 0;
        if (showing) scroller.scrollTop = 0;
        interacted = false;
        hold(false);
      }, 3200);
    }
    function interact() {
      interacted = true;
      hold(true);
      release();
    }
    phone.addEventListener("pointerenter", (e) => {
      if (e.pointerType === "mouse") {
        hovering = true;
        clearTimeout(idle);
        hold(true);
      }
    });
    phone.addEventListener("pointerleave", (e) => {
      if (e.pointerType === "mouse") { hovering = false; release(); }
    });
    phone.addEventListener("touchstart", () => { touching = true; interact(); }, { passive: true });
    for (const name of ["touchend", "touchcancel"]) {
      phone.addEventListener(name, () => { touching = false; release(); }, { passive: true });
    }
    scroller.addEventListener("wheel", interact, { passive: true });
    scroller.addEventListener("scroll", () => { if (interacted) release(); }, { passive: true });
    phone.addEventListener("focusin", interact);
    phone.addEventListener("focusout", () => requestAnimationFrame(release));
    phone.addEventListener("keydown", interact);
    modes.forEach((btn) => btn.addEventListener("click", () => {
      selectButton(modes, btn);
      phone.dataset.heroMode = btn.dataset.heroMode;
    }));
  }

  // Use one locally rendered exposure for the lens and the saved photograph.
  function drawBoard(phone) {
    const canvas = phone.querySelector(".viewfinder canvas");
    const ctx = canvas.getContext("2d");
    const light = ctx.createRadialGradient(300, 220, 80, 450, 450, 900);
    light.addColorStop(0, "#4c625d");
    light.addColorStop(1, "#122420");
    ctx.fillStyle = light;
    ctx.fillRect(0, 0, 900, 1200);
    ctx.lineCap = "round";
    for (let i = 0; i < 500; i++) {
      const x = Math.random() * 1200 - 200, y = Math.random() * 1200;
      ctx.strokeStyle = i % 3 ? "#d2ead203" : "#091b1609";
      ctx.lineWidth = 1 + Math.random() * 34;
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.quadraticCurveTo(x + 180, y - 20, x + 305, y + 80);
      ctx.stroke();
    }
    ctx.translate(55, 160);
    ctx.rotate(-.038);
    ctx.font = '52px "Kaiti SC", "STKaiti", serif';
    ctx.fillStyle = "#f1e7ac";
    ctx.fillText("§ 6.2   采样定理", 0, 0);
    ctx.fillStyle = "#f1f4ea";
    ctx.font = 'italic 54px "Times New Roman", serif';
    ctx.fillText("x(t)   ⇄   X( f )", 20, 115);
    ctx.fillText("xₛ(t) = Σ x(nT) δ(t − nT)", 25, 220);
    ctx.strokeStyle = "#eff4ebdb";
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.moveTo(-20, 485); ctx.lineTo(745, 485);
    ctx.lineTo(724, 475); ctx.moveTo(745, 485); ctx.lineTo(724, 495);
    ctx.moveTo(355, 510); ctx.lineTo(355, 300);
    for (const x of [85, 355, 625]) {
      ctx.moveTo(x - 95, 485);
      ctx.lineTo(x, 340);
      ctx.lineTo(x + 95, 485);
    }
    ctx.stroke();
    ctx.font = 'italic 38px "Times New Roman", serif';
    ctx.fillText("−fₛ", 48, 535); ctx.fillText("0", 345, 535);
    ctx.fillText("fₛ", 610, 535); ctx.fillText("f", 746, 475);
    ctx.font = 'italic 60px "Times New Roman", serif';
    ctx.fillText("T = 1 / fₛ", 50, 705);
    ctx.fillStyle = "#f4e6a4";
    ctx.fillText("fₛ > 2B", 465, 705);
    ctx.strokeStyle = "#f4e6a4";
    ctx.strokeRect(403, 623, 310, 120);
    const exposure = ctx.getImageData(0, 0, 900, 1200);
    const pixels = exposure.data;
    for (let i = 0; i < pixels.length; i += 4) {
      const grain = (Math.random() - .51) * (pixels[i] > 150 ? 110 : 24);
      for (let j = i; j < i + 3; j++) pixels[j] += grain;
    }
    ctx.putImageData(exposure, 0, 0);
    phone.querySelector(".new-photo canvas").getContext("2d")
      .drawImage(canvas, 0, 150, 900, 900, 0, 0, 360, 360);
  }

  function initNotebooks() {
    const phone = document.getElementById("notebook-phone");
    const steps = document.querySelectorAll("#notebooks .step-controls button");
    const selectTab = mountChrome(phone);
    const typed = document.getElementById("typed-note");
    const note = "复习第六章 · 采样与调制\n\n带宽为 B 的低通信号，采样频率要高于 2B，避免频谱混叠。\n\n周三答疑前，重做习题 6.4。";
    const durations = [3400, 6400, 7800, 5400];
    const spring = "cubic-bezier(.22,.92,.32,1.07)";
    const smooth = "cubic-bezier(.36,0,.18,1)";
    let step, elapsed, length, boardReady;
    const cues = [];
    phone.querySelectorAll(".keys").forEach(row => {
      row.replaceChildren(...Array.from(row.textContent, key => {
        const cap = document.createElement("span");
        cap.textContent = key;
        return cap;
      }));
    });

    // Seek all effects on the same local clock. No delayed callbacks survive a jump.
    function cue(selector, start, duration, frames, easing = smooth, fill = "both") {
      const effect = phone.querySelector(selector).animate(frames, { duration, fill, easing });
      effect.pause();
      cues.push({ effect, start, duration });
    }
    function tap(x, y, at) {
      const target = { left: x + "%", top: y + "%" };
      cue(".touch-cursor", at - 510, 950, [
        { ...target, opacity: 0, transform: "translate(6cqw,10cqw)" },
        { ...target, opacity: 1, transform: "none", offset: .43 },
        { ...target, opacity: 1, transform: "scale(.72)", offset: .6 },
        { ...target, opacity: 0, transform: "scale(1.1)" }
      ], "linear", "none");
      cue(".touch-ripple", at, 370, [
        { opacity: 1, transform: "scale(.8)" }, { opacity: 0, transform: "scale(2.8)" }
      ], "ease-out", "none");
    }

    function sequence() {
      if (step === 1) {
        cue(".nb-home", 470, 550, [
          { opacity: 1, transform: "none" }, { opacity: 0, transform: "translateX(-10%)" }
        ]);
        tap(54.87, 39.65, 2840);
        cue(".class-press", 2840, 540, { opacity: [0, 1, .55], transform: ["none", "scale(.96)", "none"] });
      } else if (step === 2) {
        if (!boardReady) { drawBoard(phone); boardReady = true; }
        tap(26.35, 37, 1560);
        cue(".nb-camera", 1790, 2760, [
          { transform: "translateY(102%)", easing: smooth },
          { transform: "none", offset: .2 },
          { transform: "none", offset: .8, easing: smooth },
          { transform: "translateY(102%)" }
        ], "linear");
        cue(".viewfinder canvas", 2200, 1480, { transform: ["scale(1.05)", "none"], filter: ["blur(3px)", "blur(0)"] });
        cue(".focus-box", 2510, 800, { opacity: [1, 1, 0], transform: ["scale(1.25)", "none", "none"] });
        tap(50, 89.46, 3510);
        cue(".shutter", 3490, 280, { transform: ["none", "scale(.84)", "none"] });
        cue(".shutter-flash", 3590, 310, [{ opacity: 0 }, { opacity: 1, offset: .12 }, { opacity: 0 }], "linear");
        cue(".new-photo", 4370, 720, [
          { opacity: 0, transform: "translate(-26cqw,-22cqw) scale(1.75) rotate(-5deg)" },
          { opacity: 1, transform: "none" }
        ], spring);
        cue(".photo-total", 4900, 260, { opacity: [0, 1] });
        cue(".sync-glint", 4930, 990, { backgroundPosition: ["100% 0", "0% 0"] });
      } else if (step === 3) {
        tap(50.9, 30, 1040);
        cue(".nb-notes", 1190, 440, { opacity: [0, 1], transform: ["translateX(5%)", "none"] });
        tap(50, 44.1, 2130);
        cue(".nb-editor", 2300, 660, { transform: ["translateY(102%)", "none"] }, spring);
        cue(".keyboard", 2510, 580, { transform: ["translateY(105%)", "none"] }, spring);
        cue(".save-status", 6630, 400, { opacity: [0, 1] });
      } else {
        cue(".touch-cursor", 1250, 2630, [
          { left: "88%", top: "62%", opacity: 0 },
          { left: "82%", top: "53%", opacity: 1, offset: .19 },
          { left: "82%", top: "53%", opacity: 1, transform: "scale(.8)", offset: .4, easing: smooth },
          { left: "82%", top: "38.1%", opacity: 1, transform: "scale(.9)", offset: .83 },
          { left: "82%", top: "38.1%", opacity: 0 }
        ], "linear");
        cue(".touch-ripple", 1740, 600, { opacity: [1, 0], transform: ["none", "scale(2.7)"] });
        cue(".digital", 2030, 1690, [
          { transform: "none", boxShadow: "0 0 0 #0000", easing: spring },
          { transform: "scale(1.03)", boxShadow: "0 3cqw 8cqw #000b", offset: .16, easing: smooth },
          { transform: "translateY(-30.38462cqw) scale(1.03)", boxShadow: "0 3cqw 8cqw #000b", offset: .83, easing: spring },
          { transform: "translateY(-30.38462cqw)", boxShadow: "0 0 0 #0000" }
        ], "linear");
        cue(".communication", 2650, 650, { transform: ["none", "translateY(30.38462cqw)"] }, spring);
        cue(".sort-switch", 2350, 320, { opacity: [0, 1] });
      }
    }
    function render() {
      selectTab(step === 1 && elapsed < 470 ? 0 : step === 4 ? 3 : 2);
      for (const { effect, start, duration } of cues) {
        const time = Math.max(-1, Math.min(duration, elapsed - start));
        if (effect.currentTime !== time) effect.currentTime = time;
      }
      if (step === 3) {
        const chars = Math.max(0, Math.min(note.length, Math.floor((elapsed - 2990) / 55)));
        if (length !== chars) {
          length = chars;
          typed.textContent = note.slice(0, chars);
        }
      }
    }
    function jump(number, still = false) {
      cues.splice(0).forEach(({ effect }) => effect.cancel());
      step = number;
      elapsed = still ? durations[step - 1] - 1 : 0;
      phone.dataset.step = step;
      selectButton(steps, steps[step - 1]);
      sequence();
      render();
    }
    steps.forEach(btn => btn.addEventListener("click", () => {
      jump(Number(btn.dataset.step), reducedMotion || !!document.querySelector('[aria-controls="notebook-phone"].resume'));
    }));
    jump(1, reducedMotion);
    previewClock(phone, delta => {
      elapsed += delta;
      if (elapsed >= durations[step - 1]) jump(step % 4 + 1);
      else render();
    });
  }

  function initFeedDemo() {
    const picker = document.getElementById("college-picker");
    const chips = document.querySelectorAll("[data-feed-filter]");
    const card = document.querySelector(".headline-preview");
    // Illustrative headlines, separate from the live service probe.
    const colleges = [
      ["Information & Communication", "Three teams take top honors in the student awards", "See the winning projects and meet the students behind them."],
      ["Electronic Engineering", "Winter electronics design challenge opens", "Form a team, choose a circuit brief and reserve a lab bench."],
      ["Computer Science", "Men’s volleyball team wins the campus final", "Read the final set recap and see the match highlights."],
      ["Cyberspace Security", "Seminar on AI risk and governance", "Join the discussion on evaluating and managing risks in AI systems."],
      ["Artificial Intelligence", "Student research showcase announces finalists", "Explore the shortlisted projects before the poster session."],
      ["Intelligent Engineering & Automation", "Robotics lab opens for winter workshops", "Reserve a place for hands-on sessions with the lab’s robots."],
      ["Integrated Circuits", "Chip design teams receive national awards", "Meet the award recipients and explore their chip designs."],
      ["School of Future Technology", "Winter maker camp opens for applications", "Check the workshop dates and materials list before signing up."],
      ["Outstanding Engineers", "Meet the mentors behind the industry projects", "Find a project adviser and book a short introduction."],
      ["Economics & Management", "Campus entrepreneurship finalists announced", "Explore the ventures heading to the final pitch session."],
      ["Mathematical Sciences", "Student forum on applied mathematics", "See the speaker schedule and submit a question for the panel."],
      ["Physics", "An evening with the campus astronomy club", "Check the observing location and the plan for cloudy weather."],
      ["Digital Media & Design", "Winter photography exhibition opens", "Browse student portfolios and find the gallery opening hours."],
      ["Humanities", "Volunteers wanted for the New Year book drive", "Choose a collection point and sign up for a sorting shift."],
      ["Marxism", "Student essay award winners announced", "Read the selected essays and the judges’ comments."],
      ["International School", "Sign up for the winter exchange program", "Review the available destinations and application checklist."],
      ["Queen Mary Hainan", "Join the intercollegiate volleyball tournament", "Register a team and check the first round fixtures."],
      ["Optoelectronics", "Research talk on next-generation optical networks", "Explore how optical links can carry more data over longer distances."],
      ["Century College", "Winter games registration opens", "Choose an event and check the timetable for your team."],
      ["Software Engineering", "Open-source projects take the stage at the student forum", "Explore the student repositories and try a first contribution."]
    ];
    colleges.forEach(([name]) => picker.add(new Option(name)));
    function show(key) {
      const [source, title, summary] = key === "all"
        ? ["Volunteer BUPT", "Welcome the new year as a campus volunteer", "Choose a shift and meet the coordinators at the campus welcome desk."]
        : key === "lecture" ? ["AI College", "21st Student Academic Forum — Frontier AI Systems", "Explore the program and reserve a seat for the research talks."]
        : colleges[picker.selectedIndex];
      card.querySelector("p").textContent = summary;
      card.querySelector("small").textContent = source;
      card.querySelector("strong").textContent = title;
      selectButton(chips, Array.from(chips).find((chip) => chip.dataset.feedFilter === key));
    }
    picker.addEventListener("change", () => show("college"));
    chips.forEach((chip) => chip.addEventListener("click", () => show(chip.dataset.feedFilter)));
    show("college");
  }

  /* ------------------------------------------------------------------------
     4. CHAPTER 02: INTERACTIVE 3-MODULE ACADEMICS SHOWCASE
     ------------------------------------------------------------------------ */
  function initAcademicsDemo() {
    const tabBtns = Array.from(document.querySelectorAll("[data-acad-tab]"));
    const panels = Array.from(document.querySelectorAll("[data-acad-panel]"));
    const toastText = document.getElementById("course-toast-text");
    const icsBtn = document.getElementById("demo-ics-btn");
    const icsStatus = document.getElementById("demo-ics-status");
    const gpaCounter = document.getElementById("gpa-counter");
    const avgCounter = document.getElementById("avg-counter");
    let userTouched = false;
    let currentIdx = 0;

    function animateNumber(el, target, decimals) {
      if (!el) return;
      if (reducedMotion) {
        el.textContent = target.toFixed(decimals);
        return;
      }
      const start = performance.now();
      const dur = 680;
      function step(now) {
        const p = Math.min((now - start) / dur, 1);
        const eased = 1 - Math.pow(1 - p, 3);
        el.textContent = (target * eased).toFixed(decimals);
        if (p < 1) requestAnimationFrame(step);
      }
      requestAnimationFrame(step);
    }

    function activate(tabName) {
      currentIdx = Math.max(0, tabBtns.findIndex((b) => b.getAttribute("data-acad-tab") === tabName));
      selectButton(tabBtns, tabBtns[currentIdx]);
      panels.forEach((p) => p.classList.toggle("is-active", p.getAttribute("data-acad-panel") === tabName));
      if (tabName === "grades") {
        animateNumber(gpaCounter, 3.40, 2);
        animateNumber(avgCounter, 87.0, 1);
      }
    }

    activate("timetable");
    tabBtns.forEach((btn) => {
      btn.addEventListener("click", () => {
        userTouched = true;
        activate(btn.getAttribute("data-acad-tab"));
      });
    });

    document.querySelectorAll("[data-course]").forEach((block) => {
      block.addEventListener("click", () => {
        userTouched = true;
        const parts = (block.getAttribute("data-course") || "").split("|");
        if (toastText) toastText.textContent = parts.join(" · ");
      });
    });

    if (icsBtn && icsStatus) {
      icsBtn.addEventListener("click", () => {
        userTouched = true;
        icsBtn.textContent = "3 exams · .ics preview";
        icsStatus.textContent = "Ready for Apple Calendar (.ics)";
        setTimeout(() => {
          icsBtn.textContent = "Preview .ics Export";
          icsStatus.textContent = "RFC 5545 · Asia/Shanghai";
        }, 2600);
      });
    }

    // Gentle auto-cycle while visible until user interacts
    if (!reducedMotion) {
      setInterval(() => {
        if (userTouched) return;
        const sec = document.getElementById("academics");
        if (!sec) return;
        const rect = sec.getBoundingClientRect();
        if (rect.top < window.innerHeight && rect.bottom > 0) {
          const next = tabBtns[(currentIdx + 1) % tabBtns.length];
          if (next) activate(next.getAttribute("data-acad-tab"));
        }
      }, 5400);
    }
  }

  /* ------------------------------------------------------------------------
     5. CHAPTER 03: CHOREOGRAPHED NOTICE -> TASK TRANSFORMATION
     ------------------------------------------------------------------------ */
  function initActionDemo() {
    const trigger = document.getElementById("act-trigger");
    const btnLabel = document.getElementById("act-btn-label");
    const pulse = document.getElementById("act-pulse");
    const taskCard = document.getElementById("act-task");
    const checkBtn = document.getElementById("act-check");
    const taskBody = taskCard?.querySelector(".task-body");
    const ddl = document.getElementById("act-ddl");
    const stateText = document.getElementById("act-state-text");
    const replayBtn = document.getElementById("act-replay");
    if (!trigger || !taskCard) return;

    let timers = [];
    const clearTimers = () => {
      timers.forEach(clearTimeout);
      timers = [];
    };

    function resetState() {
      clearTimers();
      trigger.classList.remove("is-captured");
      if (btnLabel) btnLabel.textContent = "Add to Local Tasks";
      pulse?.classList.remove("is-firing");
      taskCard.classList.remove("is-glowing");
      checkBtn?.classList.remove("is-done");
      taskBody?.classList.remove("is-done");
      if (ddl) ddl.textContent = "3d left";
      if (stateText) stateText.textContent = "Auto-filled title, campus & deadline";
    }

    function playSequence() {
      resetState();
      trigger.classList.add("is-captured");
      if (btnLabel) btnLabel.textContent = "Added to Tasks ✓";
      if (pulse) {
        void pulse.offsetWidth;
        pulse.classList.add("is-firing");
      }
      timers.push(setTimeout(() => {
        taskCard.classList.add("is-glowing");
        if (stateText) stateText.textContent = "Saved on device · Due Dec 28";
      }, 420));
      timers.push(setTimeout(() => {
        checkBtn?.classList.add("is-done");
        taskBody?.classList.add("is-done");
        if (ddl) ddl.textContent = "Done";
        if (stateText) stateText.textContent = "Marked complete on device";
      }, 1650));
    }

    trigger.addEventListener("click", playSequence);
    replayBtn?.addEventListener("click", playSequence);
    checkBtn?.addEventListener("click", () => {
      const done = checkBtn.classList.toggle("is-done");
      taskBody?.classList.toggle("is-done", done);
      if (ddl) ddl.textContent = done ? "Done" : "3d left";
    });

    // Trigger once automatically when scrolled into view
    if (reducedMotion) return;
    const observer = new IntersectionObserver((entries) => {
      if (entries.some((e) => e.isIntersecting)) {
        timers.push(setTimeout(playSequence, 500));
        observer.disconnect();
      }
    }, { threshold: 0.45 });
    observer.observe(taskCard);
  }

  /* ------------------------------------------------------------------------
     7. INSTALL MODAL, CLIPBOARD COPY & LIVE CHECKSUM LOADER
     ------------------------------------------------------------------------ */
  function initInstallAndReveal() {
    if (reducedMotion) document.querySelector(".pipe-svg")?.pauseAnimations();
    const modal = document.getElementById("install-modal");
    const updateModal = document.getElementById("update-modal");
    const openBtns = document.querySelectorAll("[data-open-install]");
    const closeBtns = document.querySelectorAll("[data-close-install]");
    const openUpdateBtns = document.querySelectorAll("[data-open-update]");
    const closeUpdateBtns = document.querySelectorAll("[data-close-update]");
    const shaEl = document.getElementById("sha256-value");

    let liveIpaName = "CampusBoard-2.5.0.ipa";
    let liveIpaHref = "./downloads/CampusBoard-2.5.0.ipa";
    let liveIpaSize = "2.5 MB";
    let liveIpaVersion = "2.5.0";
    let liveIpaSha = "";

    let liveApkName = "Byra-Android-2.5.0.apk";
    let liveApkHref = "./downloads/Byra-Android-2.5.0.apk";
    let liveApkSize = "Direct APK";
    let liveApkVersion = "2.5.0";
    let liveApkSha = "";

    const isAndroidUA = /Android/i.test(navigator.userAgent);
    let activePlatform = isAndroidUA ? "android" : "ios";

    const modalDlBtn = document.getElementById("modal-dl-btn");
    const modalDlTitle = document.getElementById("modal-dl-title");
    const modalDlMeta = document.getElementById("modal-dl-meta");
    const modalDlTag = document.getElementById("modal-dl-tag");
    const modalSubtitle = document.getElementById("modal-subtitle");

    function syncModalDownload(isAndroidTab) {
      if (!modalDlBtn) return;
      if (isAndroidTab) {
        modalDlBtn.setAttribute("href", liveApkHref);
        modalDlBtn.setAttribute("download", liveApkName);
        if (modalDlTitle) modalDlTitle.textContent = "下载最新 Android 安装包";
        if (modalDlMeta) modalDlMeta.textContent = `${liveApkName} · ${liveApkSize}`;
        if (modalDlTag) modalDlTag.textContent = `v${liveApkVersion}`;
        if (modalSubtitle) modalSubtitle.textContent = `Android 8+ · v${liveApkVersion} · ${liveApkSize} · 永久免签`;
      } else {
        modalDlBtn.setAttribute("href", liveIpaHref);
        modalDlBtn.setAttribute("download", liveIpaName);
        if (modalDlTitle) modalDlTitle.textContent = "下载最新 iOS 安装包";
        if (modalDlMeta) modalDlMeta.textContent = `${liveIpaName} · ${liveIpaSize}`;
        if (modalDlTag) modalDlTag.textContent = `v${liveIpaVersion}`;
        if (modalSubtitle) modalSubtitle.textContent = `iOS 17+ · v${liveIpaVersion} · ${liveIpaSize} · 自动续签`;
      }
    }

    function applyPlatform(platform) {
      activePlatform = platform === "android" ? "android" : "ios";
      const isAnd = activePlatform === "android";
      document.querySelectorAll("[data-platform-select]").forEach((btn) => {
        const active = btn.getAttribute("data-platform-select") === activePlatform;
        btn.classList.toggle("is-active", active);
        btn.setAttribute("aria-pressed", String(active));
      });
      document.querySelectorAll("[data-platform-cta]").forEach((el) => {
        el.textContent = isAnd ? "Install APK" : "Install";
      });
      document.querySelectorAll("[data-platform-os]").forEach((el) => {
        el.textContent = isAnd ? "Android 8+" : "iOS 17+";
      });
      document.querySelectorAll("[data-live-size]").forEach((el) => {
        el.textContent = isAnd ? liveApkSize : liveIpaSize;
      });
      document.querySelectorAll("[data-platform-install-title]").forEach((el) => {
        el.textContent = isAnd ? "Install on Android" : "Install on iPhone";
      });
      document.querySelectorAll("[data-platform-install-desc]").forEach((el) => {
        el.textContent = isAnd
          ? "Direct signed APK — zero sideloading tools, never expires, in-app 1-tap updates."
          : "Follow the Chinese guide for SideStore or Sideloadly.";
      });
      if (shaEl) {
        const sha = isAnd ? liveApkSha : liveIpaSha;
        if (sha) shaEl.textContent = sha;
      }
      syncModalDownload(isAnd);
    }

    document.querySelectorAll("[data-platform-select]").forEach((btn) => {
      btn.addEventListener("click", () => {
        applyPlatform(btn.getAttribute("data-platform-select"));
      });
    });

    function openModal() {
      closeUpdateModal();
      selectGuideTab(activePlatform === "android" ? "android" : "phone");
      modal?.classList.add("is-open");
      modal?.setAttribute("aria-hidden", "false");
      document.body.style.overflow = "hidden";
    }
    function closeModal() {
      modal?.classList.remove("is-open");
      modal?.setAttribute("aria-hidden", "true");
      if (!updateModal?.classList.contains("is-open")) document.body.style.overflow = "";
    }
    function openUpdateModal() {
      closeModal();
      updateModal?.classList.add("is-open");
      updateModal?.setAttribute("aria-hidden", "false");
      document.body.style.overflow = "hidden";
      document.getElementById("update-sheet-scroll")?.scrollTo({ top: 0 });
    }
    function closeUpdateModal() {
      updateModal?.classList.remove("is-open");
      updateModal?.setAttribute("aria-hidden", "true");
      if (!modal?.classList.contains("is-open")) document.body.style.overflow = "";
    }

    openBtns.forEach((b) => b.addEventListener("click", openModal));
    closeBtns.forEach((b) => b.addEventListener("click", closeModal));
    openUpdateBtns.forEach((b) => b.addEventListener("click", openUpdateModal));
    closeUpdateBtns.forEach((b) => b.addEventListener("click", closeUpdateModal));
    modal?.addEventListener("click", (e) => { if (e.target === modal) closeModal(); });
    updateModal?.addEventListener("click", (e) => { if (e.target === updateModal) closeUpdateModal(); });
    window.addEventListener("keydown", (e) => {
      if (e.key === "Escape") { closeModal(); closeUpdateModal(); }
    });

    function formatMB(bytes) {
      if (!bytes || isNaN(bytes)) return "2.4 MB";
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    }

    function hydrateFromSource(data) {
      const versions = data?.apps?.[0]?.versions;
      const latest = versions?.[0];
      if (!latest) return;

      const ver = latest.version || "2.5.0";
      const build = latest.buildVersion || "13";
      const sizeStr = formatMB(latest.size);
      const fileName = `CampusBoard-${ver}.ipa`;
      const relHref = `./downloads/${fileName}`;
      liveIpaName = fileName;
      liveIpaHref = relHref;
      liveIpaSize = sizeStr;
      liveIpaVersion = ver;
      if (latest.sha256) liveIpaSha = latest.sha256;

      if (latest.sha256 && shaEl && activePlatform === "ios") shaEl.textContent = latest.sha256;

      document.querySelectorAll("[data-live-version-short]").forEach((el) => {
        el.textContent = ver.split(".").slice(0, 2).join(".");
      });
      document.querySelectorAll("[data-live-version-text]").forEach((el) => {
        el.textContent = `v${ver}`;
      });
      document.querySelectorAll("[data-live-version-badge]").forEach((el) => {
        el.textContent = `v${ver} · Build ${build}`;
      });
      document.querySelectorAll("[data-live-version-tag]").forEach((el) => {
        el.textContent = `v${ver} · iOS ${latest.minOSVersion || "17.0"}+`;
      });
      document.querySelectorAll("[data-live-size]").forEach((el) => {
        el.textContent = sizeStr;
      });
      document.querySelectorAll("[data-live-ipa-name]").forEach((el) => {
        el.textContent = fileName;
      });
      document.querySelectorAll("[data-live-ipa-meta]").forEach((el) => {
        el.textContent = `${fileName} · ${sizeStr}`;
      });
      document.querySelectorAll("[data-live-download]").forEach((el) => {
        el.setAttribute("href", relHref);
        el.setAttribute("download", fileName);
      });
      if (latest.date) {
        const d = latest.date.slice(0, 10);
        document.querySelectorAll("[data-live-release-date]").forEach((el) => {
          el.textContent = `Released ${d}`;
        });
      }
      const title = document.getElementById("release-title");
      const short = ver.split(".").slice(0, 2).join(".");
      title.textContent = "Byra " + short + (short === "2.7" ? " — Byra Pulse Dual-Model AI & Smart Alerts" : short === "2.6" ? " — Personalized Welcome & Zero-Flicker Node" : short === "2.5" ? " — Beijing Fast Node & Android Companion" : short === "2.3" ? " — Sorted Course Notebooks & Live Photos Sync" : "");
      const english = (text) => text && !/[一-龥]/.test(text);
      if (english(latest.localizedDescription)) {
        document.querySelectorAll("[data-live-notes]").forEach((el) => {
          el.textContent = latest.localizedDescription;
        });
      }
      applyPlatform(activePlatform);

      const logEl = document.getElementById("changelog-list");
      if (logEl && Array.isArray(versions) && versions.length) {
        logEl.innerHTML = "";
        versions.slice(0, 4).forEach((v, idx) => {
          const item = document.createElement("div");
          item.className = "changelog-item";
          const meta = document.createElement("div");
          meta.className = "changelog-meta";
          const strong = document.createElement("strong");
          strong.textContent = `v${v.version}`;
          const span = document.createElement("span");
          const dStr = (v.date || "").slice(0, 10);
          span.textContent = `Build ${v.buildVersion || "—"}${idx === 0 ? " · Latest" : dStr ? " · " + dStr : ""}`;
          meta.append(strong, span);
          const p = document.createElement("p");
          if (idx === 0) {
            p.textContent = `Current release · ${formatMB(v.size)} · SideStore OTA ready.`;
          } else {
            p.textContent = english(v.localizedDescription) ? v.localizedDescription : "Release update.";
          }
          item.append(meta, p);
          logEl.appendChild(item);
        });
      }
    }

    async function checkLiveServices() {
      const otaDot = document.getElementById("svc-dot-ota");
      const otaMsg = document.getElementById("svc-msg-ota");
      const otaMs = document.getElementById("svc-ms-ota");
      const feedDot = document.getElementById("svc-dot-feed");
      const feedMsg = document.getElementById("svc-msg-feed");
      const feedMs = document.getElementById("svc-ms-feed");
      const mOta = document.getElementById("modal-svc-ota");
      const mOtaMs = document.getElementById("modal-svc-ota-ms");
      const mFeed = document.getElementById("modal-svc-feed");
      const mFeedMs = document.getElementById("modal-svc-feed-ms");

      // 1. Live OTA source.json manifest probe
      const t0 = performance.now();
      try {
        const res = await fetch(`./source.json?t=${Date.now()}`, { cache: "no-store" });
        const ms = Math.max(1, Math.round(performance.now() - t0));
        if (res.ok) {
          const data = await res.json();
          hydrateFromSource(data);
          const v = data?.apps?.[0]?.versions?.[0];
          const label = v ? `Online · v${v.version} (Build ${v.buildVersion}) ready` : "Online · Manifest verified";
          otaDot?.classList.remove("is-checking", "is-warn");
          otaDot?.classList.add("is-ok");
          if (otaMsg) otaMsg.textContent = label;
          if (otaMs) otaMs.textContent = `${ms}ms`;
          if (mOta) mOta.textContent = v ? `更新源在线 · v${v.version} (Build ${v.buildVersion})` : "更新源在线";
          if (mOtaMs) mOtaMs.textContent = `${ms}ms ✓`;
        } else {
          throw new Error(`HTTP ${res.status}`);
        }
      } catch {
        otaDot?.classList.remove("is-checking", "is-ok");
        otaDot?.classList.add("is-warn");
        if (otaMsg) otaMsg.textContent = "Cached fallback active";
        if (otaMs) otaMs.textContent = "—";
        if (mOta) mOta.textContent = "更新源暂未响应，可直接点上方下载";
        if (mOtaMs) mOtaMs.textContent = "重试";
      }

      // 2. Hydrate Android APK manifest (non-blocking)
      try {
        const aRes = await fetch(`./android-release.json?t=${Date.now()}`, { cache: "no-store" });
        if (aRes.ok) {
          const aData = await aRes.json();
          if (aData.version) liveApkVersion = aData.version;
          if (aData.fileName) {
            liveApkName = aData.fileName;
            liveApkHref = `./downloads/${aData.fileName}`;
          }
          if (aData.size) liveApkSize = formatMB(aData.size);
          if (aData.sha256) liveApkSha = aData.sha256;
          document.querySelectorAll("[data-live-apk-version]").forEach((el) => { el.textContent = `v${liveApkVersion}`; });
          document.querySelectorAll("[data-live-apk-name]").forEach((el) => { el.textContent = liveApkName; });
          document.querySelectorAll("[data-live-apk-download]").forEach((el) => {
            el.setAttribute("href", liveApkHref);
            el.setAttribute("download", liveApkName);
          });
          applyPlatform(activePlatform);
        }
      } catch {}

      // 3. Live Beijing BUPT Aggregator health probe (CORS-enabled)
      const f0 = performance.now();
      try {
        const hRes = await fetch(`${BEIJING_HEALTH_URL}?t=${Date.now()}`, { cache: "no-store" });
        const fms = Math.max(1, Math.round(performance.now() - f0));
        if (hRes.ok) {
          const h = await hRes.json();
          feedDot?.classList.remove("is-checking", "is-warn");
          feedDot?.classList.add("is-ok");
          if (feedMsg) feedMsg.textContent = `Beijing Node · ${h.ok_sections}/${h.total_sections} BUPT sections · ${h.total_articles} cached`;
          if (feedMs) feedMs.textContent = `${fms}ms`;
          if (mFeed) mFeed.textContent = `北京节点在线 · ${h.ok_sections}/${h.total_sections} 栏目 · ${h.total_articles} 条缓存`;
          if (mFeedMs) mFeedMs.textContent = `${fms}ms ✓`;
          return;
        }
      } catch {}

      feedDot?.classList.remove("is-checking", "is-warn", "is-ok");
      if (feedMsg) feedMsg.textContent = "10 university sections · See individual status in Byra";
      if (feedMs) feedMs.textContent = "Direct";
      if (mFeed) mFeed.textContent = "请在 Byra 的「各栏目状态」查看 10 个栏目";
      if (mFeedMs) mFeedMs.textContent = "直连";

    }

    document.getElementById("recheck-services-btn")?.addEventListener("click", checkLiveServices);
    document.getElementById("modal-recheck-btn")?.addEventListener("click", checkLiveServices);
    checkLiveServices();

    async function copyText(text, btn, feedback = "Copied ✓") {
      try {
        await navigator.clipboard.writeText(text);
      } catch {
        const ta = document.createElement("textarea");
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        document.execCommand("copy");
        ta.remove();
      }
      const target = btn.querySelector(".copy-state") || btn;
      const orig = target.textContent;
      target.textContent = feedback;
      setTimeout(() => { target.textContent = orig; }, 1900);
    }

    document.querySelectorAll("[data-copy-source]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const isZh = btn.closest("#install-modal") !== null || btn.closest("#update-modal") !== null;
        copyText(SOURCE_URL, btn, isZh ? "已复制 ✓" : "Copied ✓");
      });
    });

    const feedbackBox = document.getElementById("install-feedback");
    const sheetScroll = document.getElementById("sheet-scroll");
    const isIOS = /iPhone|iPad|iPod/i.test(navigator.userAgent)
      || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);

    function showFeedback(html) {
      if (!feedbackBox) return;
      feedbackBox.innerHTML = html;
      feedbackBox.hidden = false;
      sheetScroll?.scrollTo({ top: 0, behavior: "smooth" });
    }

    // Illustrated Chinese install route tabs inside the Install drawer
    const guideTabs = document.querySelectorAll("[data-guide-tab]");
    const guidePanels = document.querySelectorAll("[data-guide-panel]");
    function selectGuideTab(key) {
      guideTabs.forEach((t) => t.classList.toggle("is-active", t.getAttribute("data-guide-tab") === key));
      guidePanels.forEach((p) => p.classList.toggle("is-active", p.getAttribute("data-guide-panel") === key));
      syncModalDownload(key === "android");
      sheetScroll?.scrollTo({ top: 0, behavior: "smooth" });
    }
    guideTabs.forEach((tab) => {
      tab.addEventListener("click", () => {
        const key = tab.getAttribute("data-guide-tab");
        selectGuideTab(key);
      });
    });

    applyPlatform(activePlatform);
    selectGuideTab(activePlatform === "android" ? "android" : "phone");

    // Live guidance when clicking Download .ipa or .apk
    document.querySelectorAll("[data-ipa-download]").forEach((link) => {
      link.addEventListener("click", () => {
        if (link.closest("#update-modal")) return;
        const isApk = (link.getAttribute("download") || "").endsWith(".apk");
        if (!modal?.classList.contains("is-open")) openModal();
        if (isApk) {
          selectGuideTab("android");
          showFeedback(`已开始下载 <b>${liveApkName}</b>！下载完成后直接点击安装包并允许「安装未知应用」即可永久使用。`);
        } else {
          showFeedback(isIOS
            ? `已开始下载 <b>${liveIpaName}</b>！弹窗点「下载」后会存到 <b>文件 App → 下载项</b>，直接按下面第 2 步导入即可（已有旧版直接覆盖不丢数据）。`
            : `已开始下载 <b>${liveIpaName}</b> 到电脑「下载」文件夹！如果要用电脑装到手机，切到上方 <b>「电脑 3 步装」</b> 拖进去即可。`);
        }
      });
    });
    document.querySelectorAll("[data-apk-download]").forEach((link) => {
      link.addEventListener("click", () => {
        applyPlatform("android");
        if (!modal?.classList.contains("is-open")) openModal();
        selectGuideTab("android");
        showFeedback(`已开始下载 <b>${liveApkName}</b>！下载完成后直接点击安装包即可完成安装（无需电脑、永久免签）。`);
      });
    });

    // Smart scheme launcher for SideStore / AltStore: NEVER silently fails if app isn't installed!
    document.querySelectorAll("[data-scheme-launch]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const app = btn.getAttribute("data-scheme-launch");
        const appName = app === "altstore" ? "AltStore" : "SideStore";
        const schemeUrl = `${app}://source?url=${encodeURIComponent(SOURCE_URL)}`;

        if (!isIOS) {
          if (!modal?.classList.contains("is-open")) openModal();
          showFeedback(`当前是电脑浏览器，无法直接拉起手机里的 <b>${appName}</b>。请用 iPhone 浏览器打开本页再点，或切到上方 <b>「用电脑装（Sideloadly）」</b>。`);
          return;
        }

        let switched = false;
        const onHide = () => { switched = true; };
        document.addEventListener("visibilitychange", onHide, { once: true });
        window.location.href = schemeUrl;

        setTimeout(() => {
          document.removeEventListener("visibilitychange", onHide);
          if (!switched) {
            if (!modal?.classList.contains("is-open")) openModal();
            showFeedback(`未检测到手机已装 <b>${appName}</b>。请点第 2 步下方的「还没装过 SideStore？」先准备一次，或用电脑切到「用电脑装 (Sideloadly)」。`);
          }
        }, 900);
      });
    });
    document.querySelectorAll("[data-copy-sha]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const val = shaEl?.textContent?.trim();
        if (/^[a-f0-9]{64}$/i.test(val)) copyText(val, btn);
      });
    });

    // Scroll reveal choreography
    const revealEls = document.querySelectorAll(".reveal");
    if (reducedMotion) {
      revealEls.forEach((el) => el.classList.add("is-visible"));
    } else {
      const io = new IntersectionObserver((entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add("is-visible");
            io.unobserve(entry.target);
          }
        });
      }, { threshold: 0.14, rootMargin: "0px 0px -30px 0px" });
      revealEls.forEach((el) => io.observe(el));
    }
  }

  /* ------------------------------------------------------------------------
     1.5. BYRA PULSE · TOUCH-CURSOR, REAL TYPING & HANDS-ON INTERACTIVE CINEMA
     ------------------------------------------------------------------------ */
  function initPulseShowcase() {
    const device = document.getElementById("pulse-device");
    const screen = document.getElementById("pulse-screen");
    if (!device || !screen) return;

    const personas = {
      freshman: {
        profile: "Freshman · SICE · Comm. Eng.",
        shieldTitle: "Filtered 1 irrelevant DDL",
        droppedTitle: "Faculty Medical Reimbursement",
        cards: [
          { src: "SICE", reason: "✦ Major Match", score: "98%", title: "Communication Lab Open Day & Hardware Track" },
          { src: "Academic Affairs", reason: "✦ +0.5 Credit", score: "4d left", title: "Undergraduate Innovation Credit Submission" },
          { src: "BUPT Official", reason: "✦ Campus-wide", score: "Today", title: "Winter Break Campus Shuttle Schedule" }
        ],
        alerts: [
          { badge: "DDL NUDGE", title: "⏳ Due tomorrow · SICE", copy: "Innovation Credit closes tomorrow at 20:00 — 3 min to lock it in ✨" },
          { badge: "SICE DROP", title: "✦ New in Your College", copy: "Communication Lab Open Day just opened 40 freshman seats." },
          { badge: "BYRA DISPATCH", title: "📣 Live from Beijing Node", copy: "Neural ranking & smart opt-in alerts are now active across 33 channels." }
        ]
      },
      grad: {
        profile: "Grad Year 1 · CS · AI Systems",
        shieldTitle: "Filtered 2 irrelevant DDLs",
        droppedTitle: "Faculty Reimbursement & Freshman Intro",
        cards: [
          { src: "AI Colloquium", reason: "✦ AI Direction", score: "99%", title: "Frontier Multimodal & Reasoning Seminar" },
          { src: "BUPT Career", reason: "✦ Grad R&D", score: "3d left", title: "2027 Spring AI Systems Internship Track" },
          { src: "Graduate School", reason: "✦ Grad Stage", score: "Today", title: "Spring Thesis Proposal & Credit Audit" }
        ],
        alerts: [
          { badge: "CAREER DDL", title: "🔥 Last day · BUPT Career", copy: "Spring AI Systems Internship closes tonight — jump straight in 🎯" },
          { badge: "AI SEMINAR", title: "✦ CS & AI Drop", copy: "Frontier Multimodal Seminar starts tomorrow at 14:00 in Teach Bldg 3." },
          { badge: "BYRA DISPATCH", title: "📣 Live from Beijing Node", copy: "Graduate DDL shield active — faculty & undergrad noise stays muted." }
        ]
      }
    };

    const stepBtns = document.querySelectorAll("[data-pulse-step]");
    const personaBtns = document.querySelectorAll("[data-pulse-persona]");
    const quickAskBtns = document.querySelectorAll("[data-pulse-quick-ask]");
    const playBtn = document.getElementById("pulse-play-toggle");
    const fireBtn = document.getElementById("pulse-fire-alert");

    const homeSpark = document.getElementById("pulse-home-spark");
    const sheetBell = document.getElementById("pulse-sheet-bell");
    const sheetClose = document.getElementById("pulse-sheet-close");
    const sheetPersona = document.getElementById("pulse-sheet-persona");
    const profileText = document.getElementById("pulse-profile-text");
    const islandLabel = document.getElementById("pulse-island-label");
    const askForm = document.getElementById("pulse-ask-form");
    const askInput = document.getElementById("pulse-ask-input");
    const askSend = document.getElementById("pulse-ask-send");
    const feedView = document.getElementById("pulse-feed-view");
    const qaView = document.getElementById("pulse-qa-view");
    const backFeedBtn = document.getElementById("pulse-back-feed");
    const qaMs = document.getElementById("pulse-qa-ms");
    const qaText = document.getElementById("pulse-qa-text");
    const hitDays = document.getElementById("pulse-hit-days");
    const hitSrc = document.getElementById("pulse-hit-src");
    const hitTitle = document.getElementById("pulse-hit-title");
    const addTaskBtn = document.getElementById("pulse-add-task");
    const taskCountEl = document.getElementById("ph-task-count");
    const shieldTitle = document.getElementById("pulse-shield-title");
    const shieldToggle = document.getElementById("pulse-shield-toggle");
    const droppedRow = document.getElementById("pulse-dropped-row");
    const droppedTitle = document.getElementById("pulse-dropped-title");
    const cards = Array.from(document.querySelectorAll("#pulse-feed-list .ps-card"));
    const kbd = document.getElementById("pulse-keyboard");
    const kbdKeys = Array.from(document.querySelectorAll("#pulse-keyboard .ps-keys span"));
    const banner = document.getElementById("pulse-notif-banner");
    const notifBadge = document.getElementById("pulse-notif-badge");
    const notifTitle = document.getElementById("pulse-notif-title");
    const notifCopy = document.getElementById("pulse-notif-copy");
    const cursor = document.getElementById("pulse-cursor");

    let step = 1;
    let currentKey = "freshman";
    let alertIdx = 0;
    let showAllDropped = false;
    let paused = reducedMotion;
    let timers = [];

    function clearTimers() {
      timers.forEach((id) => clearTimeout(id));
      timers = [];
    }

    function later(fn, ms) {
      const id = setTimeout(fn, ms);
      timers.push(id);
      return id;
    }

    function moveCursorTo(el) {
      if (!cursor || !el) return;
      const sr = screen.getBoundingClientRect();
      const er = el.getBoundingClientRect();
      if (!sr.width || !er.width) return;
      const x = er.left - sr.left + er.width / 2 - 14;
      const y = er.top - sr.top + er.height / 2 - 14;
      cursor.classList.add("is-shown");
      cursor.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
    }

    function tapAt(el, afterMs, cb) {
      moveCursorTo(el);
      later(() => {
        cursor?.classList.add("is-tapping");
        el?.classList.add("is-pressed");
        later(() => {
          cursor?.classList.remove("is-tapping");
          el?.classList.remove("is-pressed");
          cb?.();
        }, 240);
      }, afterMs);
    }

    function hideCursor() {
      cursor?.classList.remove("is-shown", "is-tapping");
    }

    function setStepUI(n) {
      step = n;
      device.setAttribute("data-step", String(n));
      stepBtns.forEach((b) => {
        const active = Number(b.getAttribute("data-pulse-step")) === n;
        b.setAttribute("aria-pressed", String(active));
      });
    }

    function applyPersona(key, animate = true) {
      if (!personas[key]) return;
      currentKey = key;
      const data = personas[key];
      device.setAttribute("data-persona", key);
      personaBtns.forEach((b) => b.classList.toggle("is-active", b.getAttribute("data-pulse-persona") === key));
      if (profileText) profileText.textContent = data.profile;
      if (shieldTitle) shieldTitle.textContent = showAllDropped ? "Showing all campus DDLs" : data.shieldTitle;
      if (droppedTitle) droppedTitle.textContent = data.droppedTitle;
      cards.forEach((card, i) => {
        const item = data.cards[i];
        if (!item) return;
        if (animate) card.classList.add("is-shuffling");
        later(() => {
          const s = card.querySelector("[data-f-src]");
          const r = card.querySelector("[data-f-reason]");
          const sc = card.querySelector("[data-f-score]");
          const t = card.querySelector("[data-f-title]");
          if (s) s.textContent = item.src;
          if (r) r.textContent = item.reason;
          if (sc) sc.textContent = item.score;
          if (t) t.textContent = item.title;
          card.classList.remove("is-shuffling");
        }, animate ? 100 + i * 55 : 0);
      });
    }

    function answerQuery(rawQ) {
      const q = (rawQ || "").trim() || "Any deadlines for me?";
      const low = q.toLowerCase();
      let ms = "19 ms";
      let ans = `Matched 2 relevant DDLs for ${personas[currentKey].profile.replace(/\.$/, "")}. Auto-hid faculty-only notices.`;
      let days = "1";
      let unit = "day";
      let src = "Academic Affairs · Dec 28";
      let title = "Undergraduate Innovation Credit";

      if (low.includes("ai") || low.includes("seminar") || low.includes("career") || low.includes("intern") || low.includes("招聘") || low.includes("讲座")) {
        ms = "21 ms";
        ans = "Found 3 high-signal matches in CS & AI. Closest action: Spring AI Systems Internship track.";
        days = "3";
        unit = "days";
        src = "BUPT Career · Dec 30";
        title = "2027 Spring AI Systems Internship";
      } else if (low.includes("shuttle") || low.includes("bus") || low.includes("班车")) {
        ms = "16 ms";
        ans = "Shahe ↔ Xitucheng winter timetable updated: last shuttle departs at 21:30 daily.";
        days = "NEW";
        unit = "info";
        src = "BUPT Logistics · Today";
        title = "Winter Break Shuttle Timetable";
      }

      if (qaMs) qaMs.textContent = ms;
      if (qaText) qaText.textContent = ans;
      if (hitDays) hitDays.innerHTML = `<strong>${days}</strong><span>${unit}</span>`;
      if (hitSrc) hitSrc.textContent = src;
      if (hitTitle) hitTitle.textContent = title;
      if (islandLabel) islandLabel.textContent = `BGE · ${ms}`;
      if (feedView) feedView.hidden = true;
      if (qaView) qaView.hidden = false;
      addTaskBtn?.classList.remove("is-added");
      if (addTaskBtn) addTaskBtn.textContent = "+ Task";
    }

    function showSmartAlert(idx) {
      const list = personas[currentKey].alerts;
      const item = list[idx % list.length];
      if (!banner) return;
      banner.classList.remove("is-visible");
      device.classList.add("is-alerting");
      if (islandLabel) islandLabel.textContent = "Smart Alert";
      later(() => {
        if (notifBadge) notifBadge.textContent = item.badge;
        if (notifTitle) notifTitle.textContent = item.title;
        if (notifCopy) notifCopy.textContent = item.copy;
        banner.classList.add("is-visible");
      }, 140);
      later(() => device.classList.remove("is-alerting"), 950);
    }

    function playStep(n, autoAdvance = true) {
      clearTimers();
      setStepUI(n);
      banner?.classList.remove("is-visible");
      kbd?.classList.remove("is-open");
      askForm?.classList.remove("is-focused");

      if (n === 1) {
        // Step 01: Start on Home -> Cursor glides to top-right ✨ -> Tap -> Pulse Sheet rises!
        device.classList.remove("is-sheet-open");
        if (feedView) feedView.hidden = false;
        if (qaView) qaView.hidden = true;
        if (askInput) askInput.value = "";
        if (islandLabel) islandLabel.textContent = "Today";
        applyPersona("freshman", false);
        showAllDropped = false;
        droppedRow?.classList.remove("is-collapsed");
        if (shieldToggle) shieldToggle.textContent = "Show all";

        later(() => {
          tapAt(homeSpark, 520, () => {
            device.classList.add("is-sheet-open");
            if (islandLabel) islandLabel.textContent = "BGE · 18ms";
          });
        }, 280);
        if (autoAdvance && !paused) later(() => playStep(2, true), 3600);
      } else if (n === 2) {
        // Step 02: Inside Pulse -> Cursor taps Profile Pill -> Switches Persona -> Collapses irrelevant DDL + Shuffles Cards!
        device.classList.add("is-sheet-open");
        if (feedView) feedView.hidden = false;
        if (qaView) qaView.hidden = true;
        if (askInput) askInput.value = "";
        showAllDropped = false;
        droppedRow?.classList.remove("is-collapsed");
        if (shieldToggle) shieldToggle.textContent = "Show all";
        applyPersona("freshman", false);

        later(() => {
          tapAt(sheetPersona, 480, () => {
            applyPersona("grad", true);
            if (islandLabel) islandLabel.textContent = "BGE · 21ms";
            later(() => droppedRow?.classList.add("is-collapsed"), 750);
          });
        }, 260);
        if (autoAdvance && !paused) later(() => playStep(3, true), 4200);
      } else if (n === 3) {
        // Step 03: Tap Ask Input -> Keyboard slides up -> Real character-by-character typing -> Tap Send -> Tap + Task ✓!
        device.classList.add("is-sheet-open");
        if (feedView) feedView.hidden = false;
        if (qaView) qaView.hidden = true;
        if (askInput) askInput.value = "";

        const phrase = currentKey === "grad" ? "AI seminars & internships" : "Any deadlines for me?";
        later(() => {
          tapAt(askInput, 420, () => {
            askForm?.classList.add("is-focused");
            kbd?.classList.add("is-open");
            hideCursor();
            let i = 0;
            function typeNext() {
              if (i <= phrase.length) {
                if (askInput) askInput.value = phrase.slice(0, i);
                const ch = (phrase[i - 1] || "").toUpperCase();
                const k = kbdKeys.find((el) => el.textContent === ch);
                if (k) {
                  k.classList.add("is-hit");
                  later(() => k.classList.remove("is-hit"), 110);
                }
                i += 1;
                later(typeNext, 58);
              } else {
                tapAt(askSend, 260, () => {
                  kbd?.classList.remove("is-open");
                  askForm?.classList.remove("is-focused");
                  answerQuery(phrase);
                  later(() => {
                    tapAt(addTaskBtn, 460, () => {
                      addTaskBtn?.classList.add("is-added");
                      if (addTaskBtn) addTaskBtn.textContent = "✓ Added";
                      if (taskCountEl) taskCountEl.textContent = "3";
                    });
                  }, 320);
                });
              }
            }
            later(typeNext, 260);
          });
        }, 220);
        if (autoAdvance && !paused) later(() => playStep(4, true), 5600);
      } else {
        // Step 04: Tap Bell -> Returns to Home -> Lively iOS Notification Banner drops smoothly from Dynamic Island!
        device.classList.add("is-sheet-open");
        later(() => {
          tapAt(sheetBell, 420, () => {
            hideCursor();
            device.classList.remove("is-sheet-open");
            later(() => showSmartAlert(alertIdx++), 320);
          });
        }, 200);
        if (autoAdvance && !paused) later(() => playStep(1, true), 4500);
      }
    }

    function pauseForUser() {
      paused = true;
      clearTimers();
      hideCursor();
      kbd?.classList.remove("is-open");
      syncPlayBtn();
    }

    function syncPlayBtn() {
      if (!playBtn) return;
      playBtn.textContent = paused ? "Resume preview" : "Pause preview";
      playBtn.setAttribute("aria-label", paused ? "Resume Byra Pulse preview" : "Pause Byra Pulse preview");
    }

    // Step buttons
    stepBtns.forEach((btn) => {
      btn.addEventListener("click", () => {
        const target = Number(btn.getAttribute("data-pulse-step"));
        playStep(target, !paused);
      });
    });

    // Direct hands-on interactions inside and beside the phone
    homeSpark?.addEventListener("click", () => {
      pauseForUser();
      setStepUI(1);
      device.classList.add("is-sheet-open");
    });

    sheetClose?.addEventListener("click", () => {
      pauseForUser();
      device.classList.remove("is-sheet-open");
    });

    sheetPersona?.addEventListener("click", () => {
      pauseForUser();
      setStepUI(2);
      device.classList.add("is-sheet-open");
      if (feedView) feedView.hidden = false;
      if (qaView) qaView.hidden = true;
      applyPersona(currentKey === "freshman" ? "grad" : "freshman", true);
    });

    personaBtns.forEach((btn) => {
      btn.addEventListener("click", () => {
        pauseForUser();
        setStepUI(2);
        device.classList.add("is-sheet-open");
        if (feedView) feedView.hidden = false;
        if (qaView) qaView.hidden = true;
        applyPersona(btn.getAttribute("data-pulse-persona"), true);
      });
    });

    shieldToggle?.addEventListener("click", () => {
      pauseForUser();
      showAllDropped = !showAllDropped;
      droppedRow?.classList.toggle("is-collapsed", !showAllDropped);
      shieldToggle.textContent = showAllDropped ? "Hide" : "Show all";
      if (shieldTitle) shieldTitle.textContent = showAllDropped ? "Showing all campus DDLs" : personas[currentKey].shieldTitle;
    });

    askInput?.addEventListener("focus", () => {
      pauseForUser();
      setStepUI(3);
      device.classList.add("is-sheet-open");
    });

    askForm?.addEventListener("submit", (e) => {
      e.preventDefault();
      pauseForUser();
      setStepUI(3);
      device.classList.add("is-sheet-open");
      answerQuery(askInput?.value);
    });

    quickAskBtns.forEach((btn) => {
      btn.addEventListener("click", () => {
        pauseForUser();
        const q = btn.getAttribute("data-pulse-quick-ask") || "";
        setStepUI(3);
        device.classList.add("is-sheet-open");
        if (askInput) askInput.value = q;
        answerQuery(q);
      });
    });

    addTaskBtn?.addEventListener("click", () => {
      pauseForUser();
      const added = addTaskBtn.classList.toggle("is-added");
      addTaskBtn.textContent = added ? "✓ Added" : "+ Task";
      if (taskCountEl) taskCountEl.textContent = added ? "3" : "2";
    });

    backFeedBtn?.addEventListener("click", () => {
      pauseForUser();
      if (feedView) feedView.hidden = false;
      if (qaView) qaView.hidden = true;
      if (askInput) askInput.value = "";
    });

    const triggerManualAlert = () => {
      pauseForUser();
      setStepUI(4);
      device.classList.remove("is-sheet-open");
      showSmartAlert(alertIdx++);
    };
    fireBtn?.addEventListener("click", triggerManualAlert);
    sheetBell?.addEventListener("click", triggerManualAlert);

    playBtn?.addEventListener("click", () => {
      paused = !paused;
      syncPlayBtn();
      if (paused) { clearTimers(); hideCursor(); kbd?.classList.remove("is-open"); }
      else playStep(step, true);
    });

    syncPlayBtn();
    applyPersona("freshman", false);
    if (reducedMotion) {
      device.classList.add("is-sheet-open");
    } else {
      const io = new IntersectionObserver((entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          playStep(1, true);
          io.disconnect();
        }
      }, { threshold: 0.25 });
      io.observe(device);
    }
  }

  function initWebAppLinks() {
    const isBeijingNode = window.location.hostname === "47.94.250.140";
    const href = isBeijingNode ? "/app/" : "./app/";
    document.querySelectorAll("[data-webapp-link]").forEach((el) => {
      el.setAttribute("href", href);
    });
  }

  initFluidBackdrop();
  initHeroPhone();
  initPulseShowcase();
  initFeedDemo();
  initAcademicsDemo();
  initActionDemo();
  initNotebooks();
  initInstallAndReveal();
  initWebAppLinks();
})();
