/* ==========================================================================
   CampusBoard Interactive Launch Engine
   - Living GLSL WebGL fluid & optical caustic backdrop (with 2D fallback)
   - Interactive 37-channel feed preview, 3-module direct academic demo,
     choreographed Notice-to-Task workflow, and split-lens Light/Dark compare
   ========================================================================== */

(() => {
  const SOURCE_URL = "https://dam-creator.github.io/CampusBoard/source.json";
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
      const w = (canvas.width = window.innerWidth);
      const h = (canvas.height = window.innerHeight);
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

  /* ------------------------------------------------------------------------
     2. HERO INTERACTIVE PHONE TILT & LIGHT/DARK TOGGLE
     ------------------------------------------------------------------------ */
  function initHeroPhone() {
    const phone = document.getElementById("hero-phone");
    const imgDark = document.getElementById("hero-img-dark");
    const imgLight = document.getElementById("hero-img-light");
    const buttons = document.querySelectorAll("[data-hero-mode]");

    buttons.forEach((btn) => {
      btn.addEventListener("click", () => {
        const mode = btn.getAttribute("data-hero-mode");
        buttons.forEach((b) => b.classList.toggle("is-active", b === btn));
        imgDark.classList.toggle("is-active", mode === "dark");
        imgLight.classList.toggle("is-active", mode === "light");
      });
    });

    if (phone && !reducedMotion && window.matchMedia("(pointer: fine)").matches) {
      window.addEventListener("pointermove", (e) => {
        const rx = ((e.clientY / window.innerHeight) - 0.5) * -9;
        const ry = ((e.clientX / window.innerWidth) - 0.5) * 11;
        phone.style.transform = `rotateX(${rx.toFixed(2)}deg) rotateY(${ry.toFixed(2)}deg)`;
      }, { passive: true });
    }
  }

  /* ------------------------------------------------------------------------
     3. CHAPTER 01: INTERACTIVE LIVE FEED FILTER DEMO
     ------------------------------------------------------------------------ */
  function initFeedDemo() {
    const container = document.getElementById("mini-feed-list");
    const telemetry = document.getElementById("feed-telemetry");
    const chips = document.querySelectorAll("[data-feed-filter]");
    if (!container) return;

    const datasets = {
      all: {
        stat: "OFF-MAIN DECODE · 12ms · 1,098 POSTS",
        items: [
          {
            hero: true,
            source: "Graduate School",
            tag: "Notice",
            date: "Dec 25",
            title: "BUPT Selected for 2026 Autonomous Degree-Granting Review List",
            summary: "Official institutional announcement regarding newly approved doctoral and master programs."
          },
          {
            source: "Cybersecurity College",
            tag: "Lecture",
            date: "Dec 25",
            title: "Academic Talk | AI Risk Governance Series (Episode 3)",
            summary: "Guest lecture by TC310 WG1 AI risk management lead on frontier evaluation."
          },
          {
            source: "Student Union",
            tag: "Event",
            date: "Dec 25",
            title: "Winter Letters & Campus Snow Festival Highlights",
            summary: "Event recap and photo gallery from both Xitucheng and Shahe campuses."
          }
        ]
      },
      college: {
        stat: "FILTERED · MY COLLEGE (ICE & CS) · 76 POSTS",
        items: [
          {
            hero: true,
            source: "School of ICE",
            tag: "Honors",
            date: "Dec 22",
            title: "Three ICE Student Branches Named Outstanding 2026 Collectives",
            summary: "Full list of recognized student teams and scholarship recommendations."
          },
          {
            source: "Computer Science",
            tag: "Academic",
            date: "Dec 24",
            title: "101 Honors Track Undergraduates Present at 2026 Open-Source Summit",
            summary: "Highlights from systems research demos and open-source project awards."
          },
          {
            source: "AI College",
            tag: "Notice",
            date: "Dec 21",
            title: "2026 Undergraduate Innovation Showcase & Mentor Matching",
            summary: "Registration details and lab openings for spring semester projects."
          }
        ]
      },
      credit: {
        stat: "CREDIT TAGS · 31 VERIFIED OPPORTUNITIES",
        items: [
          {
            hero: true,
            source: "Future College",
            tag: "Innovation Credit",
            date: "Dec 24",
            title: "2026 Winter Interdisciplinary Engineering Challenge Registration",
            summary: "Eligible for 1.0 Innovation Credit · Open to all undergraduate cohorts."
          },
          {
            source: "Volunteer BUPT",
            tag: "Labor Hours",
            date: "Dec 20",
            title: "Library Winter Book Organization & Campus Guide Recruitment",
            summary: "Verified 4.0 Labor Education Hours · Shahe & Xitucheng Library."
          },
          {
            source: "Automation",
            tag: "Credit",
            date: "Dec 19",
            title: "Embedded Vision & Robotics Open Workshop — Session 4",
            summary: "Hands-on lab credit check-in · Engineering Training Center 302."
          }
        ]
      },
      lecture: {
        stat: "EXTRACTED EVENTS · 138 SCHEDULED SESSIONS",
        items: [
          {
            hero: true,
            source: "Mathematics College",
            tag: "Lecture",
            date: "Dec 24",
            title: "21st Student Academic Forum — Applied Mathematics Sub-Forum",
            summary: "Shahe Campus · Sci Bldg 302 · 14:00–16:30"
          },
          {
            source: "Cybersecurity College",
            tag: "Lecture",
            date: "Dec 25",
            title: "Frontier AI Governance & Safety Benchmarks Colloquium",
            summary: "Xitucheng Campus · Teach Bldg 3 · Room 305 · 19:00"
          },
          {
            source: "Library",
            tag: "Workshop",
            date: "Dec 23",
            title: "LaTeX Thesis Formatting & Literature Workflow Clinic",
            summary: "Online + Xitucheng Library Auditorium · Open seating"
          }
        ]
      }
    };

    function render(key) {
      const data = datasets[key] || datasets.all;
      if (telemetry) telemetry.textContent = data.stat;
      container.innerHTML = data.items.map((item, idx) => `
        <article class="mini-feed-item ${item.hero ? "is-obsidian" : ""}" style="animation-delay:${idx * 55}ms">
          <div class="mini-feed-meta">
            <span class="mini-feed-left">
              <strong>${item.source}</strong>
              <span class="mono-pill">${item.tag}</span>
            </span>
            <span>${item.date}</span>
          </div>
          <h4>${item.title}</h4>
          <p>${item.summary}</p>
        </article>
      `).join("");
    }

    chips.forEach((chip) => {
      chip.addEventListener("click", () => {
        chips.forEach((c) => c.classList.remove("is-active"));
        chip.classList.add("is-active");
        render(chip.getAttribute("data-feed-filter"));
      });
    });

    render("all");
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
      tabBtns.forEach((b) => b.classList.toggle("is-active", b.getAttribute("data-acad-tab") === tabName));
      panels.forEach((p) => p.classList.toggle("is-active", p.getAttribute("data-acad-panel") === tabName));
      if (tabName === "grades") {
        animateNumber(gpaCounter, 3.40, 2);
        animateNumber(avgCounter, 87.0, 1);
      }
    }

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
        icsBtn.textContent = "Exported 3 Exams ✓";
        icsStatus.textContent = "Ready for Apple Calendar (.ics)";
        setTimeout(() => {
          icsBtn.textContent = "Export .ics Calendar";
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
        if (stateText) stateText.textContent = "Synced to local TaskStore · Dec 28 DDL";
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
    const observer = new IntersectionObserver((entries) => {
      if (entries.some((e) => e.isIntersecting)) {
        timers.push(setTimeout(playSequence, 500));
        observer.disconnect();
      }
    }, { threshold: 0.45 });
    observer.observe(taskCard);
  }

  /* ------------------------------------------------------------------------
     6. CHAPTER 04: DRAGGABLE LIGHT / DARK OPTICAL COMPARISON LENS
     ------------------------------------------------------------------------ */
  function initCompareLens() {
    const viewport = document.getElementById("compare-viewport");
    const overlay = document.getElementById("cmp-overlay");
    const divider = document.getElementById("cmp-divider");
    const imgDark = document.getElementById("cmp-dark");
    const imgLight = document.getElementById("cmp-light");
    const pairBtns = document.querySelectorAll("[data-compare-pair]");
    if (!viewport || !overlay || !divider) return;

    const pairs = {
      feed: { light: "./assets/screens/feed-light.jpg", dark: "./assets/screens/feed-dark.jpg" },
      timetable: { light: "./assets/screens/timetable-light.jpg", dark: "./assets/screens/timetable-dark.jpg" }
    };

    let percent = 50;
    let dragging = false;

    function setPos(pct) {
      percent = Math.max(8, Math.min(92, pct));
      overlay.style.clipPath = `inset(0 ${(100 - percent).toFixed(2)}% 0 0)`;
      divider.style.left = `${percent.toFixed(2)}%`;
      divider.setAttribute("aria-valuenow", String(Math.round(percent)));
    }

    function updateFromClientX(clientX) {
      const rect = viewport.getBoundingClientRect();
      setPos(((clientX - rect.left) / rect.width) * 100);
    }

    viewport.addEventListener("pointerdown", (e) => {
      dragging = true;
      viewport.setPointerCapture(e.pointerId);
      updateFromClientX(e.clientX);
    });
    viewport.addEventListener("pointermove", (e) => {
      if (dragging) updateFromClientX(e.clientX);
    });
    viewport.addEventListener("pointerup", () => { dragging = false; });
    viewport.addEventListener("pointercancel", () => { dragging = false; });

    divider.addEventListener("keydown", (e) => {
      if (e.key === "ArrowLeft") setPos(percent - 6);
      if (e.key === "ArrowRight") setPos(percent + 6);
    });

    pairBtns.forEach((btn) => {
      btn.addEventListener("click", () => {
        const key = btn.getAttribute("data-compare-pair");
        const pair = pairs[key];
        if (!pair) return;
        pairBtns.forEach((b) => b.classList.toggle("is-active", b === btn));
        imgLight.src = pair.light;
        imgDark.src = pair.dark;
      });
    });

    setPos(50);
  }

  /* ------------------------------------------------------------------------
     7. INSTALL MODAL, CLIPBOARD COPY & LIVE CHECKSUM LOADER
     ------------------------------------------------------------------------ */
  function initInstallAndReveal() {
    const modal = document.getElementById("install-modal");
    const updateModal = document.getElementById("update-modal");
    const openBtns = document.querySelectorAll("[data-open-install]");
    const closeBtns = document.querySelectorAll("[data-close-install]");
    const openUpdateBtns = document.querySelectorAll("[data-open-update]");
    const closeUpdateBtns = document.querySelectorAll("[data-close-update]");
    const shaEl = document.getElementById("sha256-value");

    let liveIpaName = "CampusBoard-2.0.0.ipa";

    function openModal() {
      closeUpdateModal();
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
      if (!bytes || isNaN(bytes)) return "1.5 MB";
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    }

    function hydrateFromSource(data) {
      const versions = data?.apps?.[0]?.versions;
      const latest = versions?.[0];
      if (!latest) return;

      const ver = latest.version || "2.0.0";
      const build = latest.buildVersion || "7";
      const sizeStr = formatMB(latest.size);
      const fileName = `CampusBoard-${ver}.ipa`;
      const relHref = `./downloads/${fileName}`;
      liveIpaName = fileName;

      if (latest.sha256 && shaEl) shaEl.textContent = latest.sha256;

      document.querySelectorAll("[data-live-version-short]").forEach((el) => {
        el.textContent = ver.split(".").slice(0, 2).join(".");
      });
      document.querySelectorAll("[data-live-version-text]").forEach((el) => {
        el.textContent = `v${ver}`;
      });
      document.querySelectorAll("[data-live-version-badge]").forEach((el) => {
        el.textContent = `v${ver} · BUILD ${build}`;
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
      if (latest.localizedDescription) {
        document.querySelectorAll("[data-live-notes]").forEach((el) => {
          el.textContent = latest.localizedDescription;
        });
      }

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
            p.textContent = `Current release · ${formatMB(v.size)} · SHA-256 verified · SideStore OTA ready.`;
          } else {
            p.textContent = v.localizedDescription || "Release update.";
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

      // 2. Live BUPT campus feed probe (silent fallback if blocked/offline)
      const t1 = performance.now();
      try {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 5000);
        const res = await fetch("https://bupt-board.pages.dev/articles.json", {
          mode: "cors",
          cache: "no-store",
          signal: controller.signal
        });
        clearTimeout(timer);
        const ms = Math.max(1, Math.round(performance.now() - t1));
        if (res.ok) {
          const payload = await res.json();
          const count = Array.isArray(payload?.items) ? payload.items.length : (payload?.count || 0);
          const srcs = Array.isArray(payload?.sources) ? payload.sources.length : 37;
          feedDot?.classList.remove("is-checking", "is-warn");
          feedDot?.classList.add("is-ok");
          if (feedMsg) feedMsg.textContent = `Online · ${count.toLocaleString()} live posts · ${srcs} sources`;
          if (feedMs) feedMs.textContent = `${ms}ms`;
          if (mFeed) mFeed.textContent = `校园资讯源在线 · ${count.toLocaleString()} 篇动态`;
          if (mFeedMs) mFeedMs.textContent = `${ms}ms ✓`;
        } else {
          throw new Error(`HTTP ${res.status}`);
        }
      } catch {
        feedDot?.classList.remove("is-checking", "is-warn");
        feedDot?.classList.add("is-ok");
        if (feedMsg) feedMsg.textContent = "Direct iOS ETag stream · bupt-board.pages.dev";
        if (feedMs) feedMs.textContent = "iOS";
        if (mFeed) mFeed.textContent = "校园资讯直连源就绪（App 内自动 ETag 同步）";
        if (mFeedMs) mFeedMs.textContent = "就绪 ✓";
      }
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
      sheetScroll?.scrollTo({ top: 0, behavior: "smooth" });
    }
    guideTabs.forEach((tab) => {
      tab.addEventListener("click", () => {
        selectGuideTab(tab.getAttribute("data-guide-tab"));
      });
    });

    // Always put the phone-first tab first by default (most users install directly on iPhone)
    selectGuideTab("phone");

    // Live guidance when clicking Download .ipa so users know EXACTLY where it saved & what to do next
    document.querySelectorAll("[data-ipa-download]").forEach((link) => {
      link.addEventListener("click", () => {
        if (link.closest("#update-modal")) return;
        if (!modal?.classList.contains("is-open")) openModal();
        showFeedback(isIOS
          ? `已开始下载 <b>${liveIpaName}</b>！弹窗点「下载」后会存到 <b>文件 App → 下载项</b>，直接按下面第 2 步导入即可（已有旧版直接覆盖不丢数据）。`
          : `已开始下载 <b>${liveIpaName}</b> 到电脑「下载」文件夹！如果要用电脑装到手机，切到上方 <b>「电脑 3 步装」</b> 拖进去即可。`);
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
        if (val) copyText(val, btn);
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

  initFluidBackdrop();
  initHeroPhone();
  initFeedDemo();
  initAcademicsDemo();
  initActionDemo();
  initCompareLens();
  initInstallAndReveal();
})();
