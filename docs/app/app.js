(() => {
  const SERVER_ORIGIN = "https://47.94.250.140";
  const ARTICLES_PRIMARY = `${SERVER_ORIGIN}/byra/api/articles.json`;
  const ARTICLES_FALLBACK = "https://bupt-board.pages.dev/articles.json";
  const NOTICE_URL = `${SERVER_ORIGIN}/byra/api/notice.json`;
  const INTEL_FEED_URL = `${SERVER_ORIGIN}/v1/intel/feed`;
  const INTEL_ASK_URL = `${SERVER_ORIGIN}/v1/intel/ask`;
  const ACTIVITY_URL = `${SERVER_ORIGIN}/v1/activity`;
  const PROFILE_URL = `${SERVER_ORIGIN}/v1/profile`;
  const FEEDBACK_URL = `${SERVER_ORIGIN}/v1/feedback`;
  const APP_VERSION = "2.7.1";

  const GRADES = ["大一", "大二", "大三", "大四", "研一", "研二", "研三", "博士"];
  const MAJORS = {
    "信通院": ["通信工程", "信息工程", "电子信息科学与技术", "空间信息与数字技术"],
    "计算机院": ["计算机科学与技术", "软件工程", "数据科学与大数据", "人工智能"],
    "人工智能": ["人工智能", "智能医学工程", "信息工程", "自动化"],
    "电子院": ["电子信息工程", "电子科学与技术", "光电信息", "电磁场与无线技术"],
    "网安院": ["网络空间安全", "信息安全", "密码科学与技术"],
    "智自院": ["机械工程", "机器人工程", "物流工程", "测控技术与仪器"],
    "集电院": ["集成电路设计与集成系统", "微电子科学与工程"],
    "未来学院": ["元班·信息科技", "计算机类实验班", "通信工程实验班"],
    "卓工院": ["新一代电子信息技术", "人工智能工程", "网络安全工程"],
    "经管院": ["大数据管理与应用", "金融科技", "电子商务", "工商管理"],
    "数院": ["数学与应用数学", "信息与计算科学", "应用统计学"],
    "理院": ["应用物理学", "材料科学与工程"],
    "数媒院": ["数字媒体技术", "数字媒体艺术", "工业设计", "网络与新媒体"],
    "人文院": ["法学", "英语", "汉语言文学", "传播学"],
    "马院": ["马克思主义理论"],
    "国际学院": ["电信工程及管理", "物联网工程", "智能科学与技术"],
    "海南学院": ["信息工程", "数字媒体技术", "人工智能"],
    "光电院": ["光电信息科学与工程", "光通信与光网络"],
    "世纪学院": ["通信工程", "计算机科学与技术", "数字媒体艺术"]
  };

  const CHANNELS = [
    { name: "北京邮电大学", short: "北邮校讯", group: "official" },
    { name: "北邮微教务", short: "微教务", group: "official" },
    { name: "北邮研究生院", short: "研究生院", group: "official" },
    { name: "北京邮电大学学生处", short: "学生处", group: "official" },
    { name: "北邮就业创业", short: "就业创业", group: "official" },
    { name: "北京邮电大学图书馆", short: "图书馆", group: "official" },
    { name: "北邮图管会", short: "图管会", group: "official" },
    { name: "北京邮电大学资助中心", short: "资助中心", group: "official" },
    { name: "北邮信息与通信工程学院", short: "信通院", group: "college" },
    { name: "北邮电子工程学院", short: "电子院", group: "college" },
    { name: "北邮计语", short: "计算机院", group: "college" },
    { name: "北邮网络空间安全学院", short: "网安院", group: "college" },
    { name: "北邮人工智能学院", short: "人工智能", group: "college" },
    { name: "北邮智能工程与自动化学院", short: "智自院", group: "college" },
    { name: "北邮集成电路学院", short: "集电院", group: "college" },
    { name: "北京邮电大学未来学院", short: "未来学院", group: "college" },
    { name: "北京邮电大学卓越工程师学院", short: "卓工院", group: "college" },
    { name: "北京邮电大学经济管理学院", short: "经管院", group: "college" },
    { name: "北邮数学科学学院", short: "数院", group: "college" },
    { name: "北邮物理科学与技术学院", short: "理院", group: "college" },
    { name: "北邮数媒", short: "数媒院", group: "college" },
    { name: "北京邮电大学人文学院", short: "人文院", group: "college" },
    { name: "北邮马院", short: "马院", group: "college" },
    { name: "北京邮电大学国际学院", short: "国际学院", group: "college" },
    { name: "北京邮电大学玛丽女王海南学院", short: "海南学院", group: "college" },
    { name: "北邮光电信息学院", short: "光电院", group: "college" },
    { name: "北京邮电大学世纪学院", short: "世纪学院", group: "college" },
    { name: "北京邮电大学学生会", short: "校学生会", group: "campus" },
    { name: "北邮青年", short: "北邮青年", group: "campus" },
    { name: "志愿北邮", short: "志愿北邮", group: "campus" },
    { name: "北邮学生社团", short: "学生社团", group: "campus" },
    { name: "北邮足协", short: "北邮足协", group: "campus" },
    { name: "北邮后勤部", short: "后勤部", group: "campus" },
    { name: "北邮校医院", short: "校医院", group: "campus" },
    { name: "北邮人论坛bbs", short: "北邮人论坛", group: "campus" },
    { name: "北邮阳光邮子", short: "阳光邮子", group: "campus" }
  ];
  const CHANNEL_MAP = Object.fromEntries(CHANNELS.map((c) => [c.name, c]));
  const COLLEGES = CHANNELS.filter((c) => c.group === "college");

  const OFFICIAL_SHORTCUTS = [
    { acc: "北京邮电大学", label: "校讯", svg: `<svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor"><path d="M12 3 2 8v2h20V8L12 3ZM4 12v6H2v2h20v-2h-2v-6h-3v6h-3v-6h-4v6H7v-6H4Z"/></svg>` },
    { acc: "北邮微教务", label: "微教务", svg: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"><rect x="3" y="4" width="18" height="17" rx="3.5"/><path d="M8 2.5v3.5M16 2.5v3.5M3.5 9.5h17"/></svg>` },
    { acc: "北京邮电大学图书馆", label: "图书馆", svg: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/></svg>` },
    { acc: "北邮就业创业", label: "就业", svg: `<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9"><rect x="3" y="7" width="18" height="13" rx="2.5"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg>` },
    { acc: "北邮研究生院", label: "研院", svg: `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round"><path d="m22 10-10-5-10 5 10 5 10-5Z"/><path d="M6 12v5c3 2 9 2 12 0v-5"/></svg>` }
  ];

  const BUPT_PERIODS = [
    ["1", "08:00"], ["2", "08:50"], ["3", "09:50"], ["4", "10:40"],
    ["5", "11:30"], ["6", "13:00"], ["7", "13:50"], ["8", "14:45"],
    ["9", "15:40"], ["10", "16:35"], ["11", "18:30"], ["12", "19:20"]
  ];

  const DEFAULT_SCHEDULE = [
    { id: "c1", name: "通信原理", day: 1, start: 1, span: 2, room: "教三 305", teacher: "周老师", dark: true },
    { id: "c2", name: "计算机网络", day: 1, start: 3, span: 2, room: "教一 302", teacher: "林老师", dark: false },
    { id: "c3", name: "数字电路", day: 2, start: 3, span: 2, room: "实验楼 201", teacher: "陈老师", dark: false },
    { id: "c4", name: "通信原理", day: 3, start: 1, span: 2, room: "教三 305", teacher: "周老师", dark: true },
    { id: "c5", name: "大学物理", day: 4, start: 6, span: 2, room: "教四 112", teacher: "吴老师", dark: true },
    { id: "c6", name: "数据结构", day: 5, start: 3, span: 2, room: "教三 401", teacher: "赵老师", dark: false }
  ];

  const lsGet = (k, d) => {
    try { const v = localStorage.getItem(k); return v === null ? d : JSON.parse(v); } catch { return d; }
  };
  const lsSet = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch {} };

  function uuidv4() {
    if (crypto?.randomUUID) return crypto.randomUUID().toLowerCase();
    return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, (c) => {
      const r = (Math.random() * 16) | 0;
      return (c === "x" ? r : (r & 0x3) | 0x8).toString(16);
    });
  }

  function beijingDateStr(d = new Date()) {
    const utc = d.getTime() + d.getTimezoneOffset() * 60000;
    const bj = new Date(utc + 8 * 3600000);
    return `${bj.getFullYear()}-${String(bj.getMonth() + 1).padStart(2, "0")}-${String(bj.getDate()).padStart(2, "0")}`;
  }

  function detectBrowserModel() {
    const ua = navigator.userAgent || "";
    const os = /iPhone|iPad|iPod/i.test(ua) ? "iOS" : /Android/i.test(ua) ? "Android" : /Macintosh/i.test(ua) ? "macOS" : /Windows/i.test(ua) ? "Windows" : "Web";
    const br = /MicroMessenger/i.test(ua) ? "WeChat" : /Edg/i.test(ua) ? "Edge" : /Chrome/i.test(ua) ? "Chrome" : /Safari/i.test(ua) ? "Safari" : /Firefox/i.test(ua) ? "Firefox" : "Browser";
    return `${br} · ${os}`;
  }

  function currentTermId() {
    const d = new Date();
    const y = d.getFullYear(), m = d.getMonth() + 1;
    if (m >= 8) return `${y}-${y + 1}-1`;
    if (m === 1) return `${y - 1}-${y}-1`;
    return `${y - 1}-${y}-2`;
  }

  function termLabel(id) {
    const p = id.split("-");
    const s = p[2] === "1" ? "秋季" : p[2] === "2" ? "春季" : "夏季";
    return `${p[0]}-${p[1]} ${s}`;
  }

  const state = {
    tab: 0,
    theme: lsGet("byra.web.theme", window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"),
    profile: lsGet("byra.web.profile", { nickname: "", grade: "", college: "北邮信息与通信工程学院", major: "" }),
    follows: new Set(lsGet("byra.web.follows", ["北邮信息与通信工程学院"])),
    metrics: lsGet("byra.web.metrics", true),
    alerts: lsGet("byra.web.alerts", false),
    smartSort: lsGet("byra.web.smartSort", true),
    todayFilter: "smart",
    search: "",
    channelGroup: "college",
    drillChannel: null,
    acadTab: "timetable",
    schedule: lsGet("byra.web.schedule", DEFAULT_SCHEDULE),
    exams: lsGet("byra.web.exams", []),
    articles: [],
    intel: null,
    rankOrder: new Map(),
    rankReason: new Map(),
    showAllDDLs: false,
    agentTab: 0,
    agentReply: null,
    tasks: lsGet("byra.web.tasks", []),
    nbTerm: lsGet("byra.web.nbTerm", currentTermId()),
    nbCourses: lsGet("byra.web.nbCourses", { [currentTermId()]: ["通信原理", "数据结构", "计算机网络"] }),
    nbNotes: lsGet("byra.web.nbNotes", {}),
    nbSortManual: lsGet("byra.web.nbSortManual", false),
    nbActiveCourse: null,
    nbActiveTab: "lecture",
    lastSync: null,
    notice: null
  };

  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s || "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  function collegeShort(full = state.profile.college) {
    return CHANNEL_MAP[full]?.short || (full || "未设置").slice(0, 8);
  }

  function applyTheme(t) {
    state.theme = t === "dark" ? "dark" : "light";
    document.documentElement.setAttribute("data-theme", state.theme);
    lsSet("byra.web.theme", state.theme);
  }

  // Exact iOS FeedModels.swift pickCoverCandidates (JPG first, skips GIF/decorative footer QR)
  function pickCoverCandidates(rawImgs) {
    const clean = (rawImgs || [])
      .map((u) => String(u || "").replace(/^http:\/\//, "https://"))
      .filter((u) => u.startsWith("https://"));
    if (!clean.length) return [];
    const pool = clean.length >= 4 ? clean.slice(0, -1) : clean;
    const rank = (u) => {
      const s = u.toLowerCase();
      if (s.includes("_gif/") || s.includes("wx_fmt=gif") || s.endsWith(".gif")) return 3;
      if (s.includes("_jpg/") || s.includes("wx_fmt=jpeg") || s.includes("wx_fmt=jpg") || s.endsWith(".jpg") || s.endsWith(".jpeg")) return 0;
      if (s.includes("_png/") || s.includes("wx_fmt=png") || s.endsWith(".png")) return 1;
      return 2;
    };
    return pool
      .map((u, idx) => ({ u, idx, r: rank(u) }))
      .filter((x) => x.r < 3)
      .sort((a, b) => (a.r !== b.r ? a.r - b.r : a.idx - b.idx))
      .map((x) => x.u)
      .slice(0, 4);
  }

  // IndexedDB for local notebook photos
  let idbPromise = null;
  function openPhotoDB() {
    if (idbPromise) return idbPromise;
    idbPromise = new Promise((resolve, reject) => {
      const req = indexedDB.open("byra-web-photos", 1);
      req.onupgradeneeded = () => {
        if (!req.result.objectStoreNames.contains("photos")) req.result.createObjectStore("photos", { keyPath: "id" });
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
    return idbPromise;
  }
  async function getPhotosFor(term, course, bucket) {
    try {
      const db = await openPhotoDB();
      return await new Promise((resolve) => {
        const req = db.transaction("photos", "readonly").objectStore("photos").getAll();
        req.onsuccess = () => {
          const rows = (req.result || []).filter((p) => p.term === term && p.course === course && p.bucket === bucket);
          rows.sort((a, b) => b.createdAt - a.createdAt);
          resolve(rows);
        };
        req.onerror = () => resolve([]);
      });
    } catch { return []; }
  }
  async function getAllPhotoCounts(term) {
    try {
      const db = await openPhotoDB();
      return await new Promise((resolve) => {
        const req = db.transaction("photos", "readonly").objectStore("photos").getAll();
        req.onsuccess = () => {
          const map = {};
          for (const p of req.result || []) if (p.term === term) map[p.course] = (map[p.course] || 0) + 1;
          resolve(map);
        };
        req.onerror = () => resolve({});
      });
    } catch { return {}; }
  }
  async function savePhotoRecord(rec) {
    const db = await openPhotoDB();
    return new Promise((resolve, reject) => {
      const tx = db.transaction("photos", "readwrite");
      tx.objectStore("photos").put(rec);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  }
  async function deletePhotoRecord(id) {
    const db = await openPhotoDB();
    return new Promise((resolve) => {
      const tx = db.transaction("photos", "readwrite");
      tx.objectStore("photos").delete(id);
      tx.oncomplete = () => resolve();
    });
  }
  function compressImageFile(file) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const img = new Image();
        img.onload = () => {
          const scale = Math.min(1, 1280 / Math.max(img.width, img.height));
          const c = document.createElement("canvas");
          c.width = Math.round(img.width * scale);
          c.height = Math.round(img.height * scale);
          c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
          resolve(c.toDataURL("image/jpeg", 0.78));
        };
        img.onerror = reject;
        img.src = reader.result;
      };
      reader.onerror = reject;
      reader.readAsDataURL(file);
    });
  }

  // Deduplicated Web Telemetry (`platform: "web"`)
  function getWebDeviceId() {
    let id = lsGet("byra.web.deviceId", "");
    if (!id) { id = uuidv4(); lsSet("byra.web.deviceId", id); }
    return id;
  }
  function getWebCohort() {
    let c = lsGet("byra.web.cohort", "");
    if (!c) { c = beijingDateStr(); lsSet("byra.web.cohort", c); }
    return c;
  }
  function rotatingToken(scope, periodKey) {
    const k = `byra.web.tok.${scope}`;
    const saved = lsGet(k, null);
    if (saved && saved.p === periodKey && saved.v) return saved.v;
    const v = uuidv4();
    lsSet(k, { p: periodKey, v });
    return v;
  }
  function isLocalDevHost() {
    const h = window.location.hostname;
    return h === "localhost" || h === "127.0.0.1" || h === "";
  }
  async function computeWebFingerprint() {
    try {
      const tz = Intl.DateTimeFormat().resolvedOptions().timeZone || "";
      const raw = [
        screen.width, screen.height, window.devicePixelRatio || 1,
        screen.colorDepth || 24, navigator.hardwareConcurrency || 0,
        navigator.maxTouchPoints || 0, navigator.language || "", tz,
        navigator.platform || ""
      ].join("|");
      if (crypto?.subtle) {
        const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(raw));
        return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, "0")).join("").slice(0, 32);
      }
      let h1 = 0x811c9dc5, h2 = 0x9e3779b9;
      for (let i = 0; i < raw.length; i++) {
        h1 = Math.imul(h1 ^ raw.charCodeAt(i), 16777619) >>> 0;
        h2 = Math.imul(h2 ^ raw.charCodeAt(i), 2246822519) >>> 0;
      }
      return (h1.toString(16).padStart(8, "0") + h2.toString(16).padStart(8, "0")).repeat(2);
    } catch { return ""; }
  }
  async function reportWebTelemetry(force = false) {
    if (!state.metrics || isLocalDevHost()) return;
    const nowMs = Date.now();
    const lastTs = Number(lsGet("byra.web.lastPingTs", 0) || 0);
    if (!force && nowMs - lastTs < 60000) return;
    const day = beijingDateStr();
    const d = new Date();
    const weekKey = `${d.getFullYear()}-W${Math.ceil(((d - new Date(d.getFullYear(), 0, 1)) / 86400000 + 1) / 7)}`;
    const webFp = await computeWebFingerprint();
    try {
      const r = await fetch(ACTIVITY_URL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          day,
          version: APP_VERSION,
          daily: rotatingToken("d", day),
          weekly: rotatingToken("w", weekKey),
          monthly: rotatingToken("m", day.slice(0, 7)),
          device_id: getWebDeviceId(),
          platform: "web",
          device_model: detectBrowserModel(),
          college: collegeShort(),
          cohort: getWebCohort(),
          academics_logged_in: false,
          web_fp: webFp
        })
      });
      if (r.status === 204 || r.ok) lsSet("byra.web.lastPingTs", nowMs);
    } catch {}
  }
  async function syncWebProfile() {
    if (!state.metrics || isLocalDevHost()) return;
    const webFp = await computeWebFingerprint();
    try {
      await fetch(PROFILE_URL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          device_id: getWebDeviceId(),
          profile_id: getWebDeviceId(),
          nickname: (state.profile.nickname || "").trim() || "邮苑同学",
          grade: state.profile.grade || "",
          major: state.profile.major || "",
          avatar_symbol: "globe.asia.australia",
          avatar_b64: "",
          platform: "web",
          device_model: detectBrowserModel(),
          version: APP_VERSION,
          college: collegeShort(),
          registered_day: getWebCohort(),
          academics_logged_in: false,
          web_fp: webFp
        })
      });
    } catch {}
  }

  // Dynamic Island Toast + Optional Web Notification
  let toastTimer = null;
  function showToast(badge, title, body, alsoOS = false) {
    $("toast-badge").textContent = badge;
    $("toast-title").textContent = title;
    $("toast-body").textContent = body;
    $("live-toast").hidden = false;
    if (toastTimer) clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { $("live-toast").hidden = true; }, 4400);
    if (alsoOS && state.alerts && "Notification" in window && Notification.permission === "granted") {
      try { new Notification(title, { body, icon: "./icon-dark.png" }); } catch {}
    }
  }

  async function enableSmartAlertsFromUserGesture() {
    if ("Notification" in window && Notification.permission === "default") {
      try { await Notification.requestPermission(); } catch {}
    }
    state.alerts = true;
    lsSet("byra.web.alerts", true);
    lsSet("byra.web.alertPrompted", true);
    $("toggle-alerts").checked = true;
    closeSheet("alert-prompt-sheet");
    const topDDL = state.intel?.deadlines?.[0];
    if (topDDL) {
      showToast("智脑提醒", topDDL.days_left <= 1 ? `🔥 最后一天 · ${topDDL.account}` : `⏳ ${topDDL.days_left} 天后截止 · ${topDDL.account}`, topDDL.alert_copy || topDDL.title, true);
    } else {
      showToast("智脑提醒", "✦ 邮苑智脑提醒已开启", "专属 DDL、本院上新与重要速报将准时送达 ✨", true);
    }
  }

  function maybeShowFirstVisitAlertPrompt() {
    if (state.alerts || lsGet("byra.web.alertPrompted", false)) return;
    if (document.querySelector(".sheet-backdrop.is-open")) return;
    openSheet("alert-prompt-sheet");
  }

  // Data Loaders
  function normalizeArticles(raw) {
    const items = Array.isArray(raw) ? raw : (raw.items || []);
    return items.map((a) => {
      const ts = Number(a.ts || 0);
      let dateStr = (a.time || "").slice(0, 10);
      if (!dateStr && ts > 0) dateStr = beijingDateStr(new Date(ts > 1e11 ? ts : ts * 1000));
      const cleanSummary = String(a.digest || a.body || "")
        .replace(/\[(?:图|图片|视频|音频)\]/g, " ")
        .replace(/\s+/g, " ")
        .trim()
        .slice(0, 110);
      const covers = pickCoverCandidates(a.imgs);
      const imgs = (a.imgs || [])
        .map((u) => String(u || "").replace(/^http:\/\//, "https://"))
        .filter((u) => u.startsWith("https://"));
      const acc = a.account || a.talker || "校园公众号";
      const ch = CHANNEL_MAP[acc] || { name: acc, short: acc, group: acc.includes("学院") ? "college" : "official" };
      const tags = (a.tags || []).filter((t) => !String(t).includes("·"));
      return {
        id: String(a.id || a.url || `${acc}|${a.title}`),
        title: String(a.title || "").trim(),
        account: acc,
        short: ch.short,
        date: dateStr || "—",
        stamp: dateStr ? dateStr.slice(5).replace("-", ".") : "—",
        url: String(a.url || "").replace(/^http:\/\//, "https://"),
        summary: cleanSummary === a.title ? "" : cleanSummary,
        body: String(a.body || "").replace(/\[(?:图|图片)\]/g, "").trim(),
        cover: covers[0] || "",
        imgs: imgs.slice(0, 8),
        tags,
        search: `${a.title} ${acc} ${ch.short} ${cleanSummary} ${tags.join(" ")}`.toLowerCase()
      };
    }).filter((x) => x.title);
  }

  async function loadArticles() {
    let raw = null;
    try {
      const r = await fetch(ARTICLES_PRIMARY, { cache: "no-cache" });
      if (!r.ok) throw new Error(r.status);
      raw = await r.json();
    } catch {
      try {
        const r2 = await fetch(ARTICLES_FALLBACK, { cache: "no-cache" });
        if (r2.ok) raw = await r2.json();
      } catch {}
    }
    if (!raw) {
      $("feed-list").innerHTML = `<div class="glass-card"><span class="muted-line">暂无法连接节点，请稍后刷新。</span></div>`;
      return;
    }
    state.articles = normalizeArticles(raw);
    state.lastSync = new Date();
    renderToday();
    renderChannels();
    renderServicesStats();
  }

  async function loadIntel() {
    const qs = new URLSearchParams();
    if (state.profile.grade) qs.set("grade", state.profile.grade);
    const cs = collegeShort();
    if (cs && cs !== "未设置") qs.set("college", cs);
    if (state.profile.major) qs.set("major", state.profile.major);
    if (state.follows.size) qs.set("follows", Array.from(state.follows).slice(0, 30).join(","));
    if (state.showAllDDLs) qs.set("all_ddls", "1");
    try {
      const r = await fetch(`${INTEL_FEED_URL}?${qs.toString()}`, { cache: "no-store" });
      if (!r.ok) throw new Error(r.status);
      state.intel = await r.json();
      state.rankOrder = new Map();
      state.rankReason = new Map();
      (state.intel.home_ranking || []).forEach((item, idx) => {
        state.rankOrder.set(item.id, idx);
        if (item.reason) state.rankReason.set(item.id, item.reason);
      });
      renderTodayFeed();
      renderAgentSheet();
    } catch {}
  }

  async function loadNotice() {
    try {
      const r = await fetch(NOTICE_URL, { cache: "no-store" });
      if (!r.ok) return;
      const n = await r.json();
      if (n.active && n.id && n.title && n.id !== lsGet("byra.web.dismissedNotice", "")) {
        state.notice = n;
        $("notice-title").textContent = n.title;
        $("notice-text").textContent = n.body || "";
        const lnk = $("notice-link");
        if (n.url && n.url.startsWith("https://")) { lnk.href = n.url; lnk.hidden = false; }
        else lnk.hidden = true;
        $("notice-banner").hidden = false;
        if (lsGet("byra.web.lastBroadcast", "") !== n.id) {
          lsSet("byra.web.lastBroadcast", n.id);
          if (state.alerts) showToast("Byra 速报", n.title, n.body || "查看最新服务动态", true);
        }
      }
    } catch {}
  }

  // ==================== RENDERING: TODAY ====================
  function renderToday() {
    const focus = state.articles.find((a) => a.account === "北京邮电大学") || state.articles[0];
    if (focus) {
      $("focus-kicker").textContent = `FOCUS · ${focus.short}`;
      $("focus-title").textContent = focus.title;
      $("focus-stamp").textContent = focus.stamp;
      $("bento-focus-open").onclick = () => openReader(focus);
    }
    const cutoff = new Date(Date.now() - 7 * 86400000).toISOString().slice(0, 10);
    const recent7d = state.articles.filter((a) => a.date >= cutoff).length;
    const chCount = new Set(state.articles.map((a) => a.account)).size;
    $("stat-7d").textContent = String(recent7d);
    $("stat-channels").textContent = `${chCount || 33} 个活跃频道`;

    renderBentoTasks();
    renderTodayChips();
    renderTodayFeed();
  }

  function renderBentoTasks() {
    const pending = state.tasks.filter((t) => !t.done);
    $("stat-pending").textContent = String(pending.length);
    const box = $("bento-task-list");
    if (!pending.length) {
      box.innerHTML = `<span class="muted-line">暂无待办 · 去添加 +</span>`;
      return;
    }
    box.innerHTML = pending.slice(0, 3).map((t) =>
      `<div class="bento-task-row"><span>○ ${esc(t.title)}</span><small>${esc(dueShort(t.due))}</small></div>`
    ).join("");
  }

  function renderTodayChips() {
    const cs = collegeShort();
    const list = [
      { id: "smart", label: "✦ 智能" },
      { id: "latest", label: "最新" },
      ...(cs && cs !== "未设置" ? [{ id: "college", label: `★ ${cs}` }] : []),
      { id: "following", label: `关注 ${state.follows.size}` },
      { id: "通知", label: "通知" },
      { id: "讲座", label: "讲座" },
      { id: "活动", label: "活动" },
      { id: "志愿", label: "志愿" },
      { id: "创新学分", label: "创新学分" },
      { id: "劳动学时", label: "劳动学时" }
    ];
    $("today-chips").innerHTML = list.map((c) =>
      `<button type="button" class="chip ${state.todayFilter === c.id ? "is-active" : ""}" data-tfilter="${esc(c.id)}">${esc(c.label)}</button>`
    ).join("");
  }

  function filteredArticles() {
    const q = state.search.trim().toLowerCase();
    let list = state.articles.filter((a) => {
      if (q && !a.search.includes(q)) return false;
      const f = state.todayFilter;
      if (f === "smart" || f === "latest") return true;
      if (f === "college") return a.account === state.profile.college;
      if (f === "following") return state.follows.has(a.account);
      if (f === "通知") return /通知|公告|公示|安排|指南/.test(a.title);
      if (f === "讲座") return /讲座|论坛|报告|公开课|沙龙/.test(a.title);
      if (f === "活动") return /活动|大赛|竞赛|招募|工作坊/.test(a.title);
      if (f === "志愿") return a.account === "志愿北邮" || /志愿|公益/.test(a.title);
      return a.search.includes(f.toLowerCase());
    });
    const smartOn = state.todayFilter === "smart" && !q && state.rankOrder.size > 0;
    if (smartOn) {
      list = [...list].sort((a, b) => {
        const ra = state.rankOrder.has(a.id) ? state.rankOrder.get(a.id) : 999999;
        const rb = state.rankOrder.has(b.id) ? state.rankOrder.get(b.id) : 999999;
        return ra !== rb ? ra - rb : b.date.localeCompare(a.date);
      });
    }
    return { list, smartOn };
  }

  function renderArticleCardHTML(a, smartReason = "") {
    const badge = smartReason
      ? `<span class="fc-tag is-smart">✦ ${esc(smartReason)}</span>`
      : `<span class="fc-tag">动态</span>`;
    const cover = a.cover ? `<img class="fc-cover" src="${esc(a.cover)}" alt="" loading="lazy" referrerpolicy="no-referrer" onerror="this.remove()" />` : "";
    return `<article class="glass-card feed-card" data-open-article="${esc(a.id)}">
      <div class="fc-meta">
        <span class="fc-source">${esc(a.short)}</span>
        ${badge}
        <span class="fc-date">${esc(a.stamp)}</span>
      </div>
      <h3 class="fc-title">${esc(a.title)}</h3>
      ${a.summary ? `<p class="fc-summary">${esc(a.summary)}</p>` : ""}
      ${cover}
    </article>`;
  }

  function renderTodayFeed() {
    const { list, smartOn } = filteredArticles();
    $("feed-eyebrow").textContent = smartOn ? "智能优选" : state.todayFilter === "college" ? collegeShort() : "校园动态";
    $("feed-count").textContent = `全部 ${list.length.toLocaleString()} 篇`;
    if (!list.length) {
      $("feed-list").innerHTML = `<div class="glass-card"><span class="muted-line">暂无匹配资讯</span></div>`;
      return;
    }
    $("feed-list").innerHTML = list.slice(0, 60).map((a) =>
      renderArticleCardHTML(a, smartOn ? (state.rankReason.get(a.id) || "") : "")
    ).join("");
  }

  // ==================== RENDERING: CHANNELS (Exact iOS 1:1) ====================
  function renderChannels() {
    const todayStr = beijingDateStr();
    const recent48 = new Date(Date.now() - 2 * 86400000).toISOString().slice(0, 10);

    // 5 Official Shortcuts
    $("official-shortcuts").innerHTML = OFFICIAL_SHORTCUTS.map((s) => {
      const hasRecent = state.articles.some((a) => a.account === s.acc && a.date >= recent48);
      return `<button type="button" class="shortcut-btn" data-open-channel="${esc(s.acc)}">
        <span class="shortcut-ico">${s.svg}${hasRecent ? `<i class="shortcut-dot"></i>` : ""}</span>
        <span>${esc(s.label)}</span>
      </button>`;
    }).join("");

    const primary = state.profile.college || "北邮信息与通信工程学院";
    const pPosts = state.articles.filter((a) => a.account === primary);
    const pToday = pPosts.filter((a) => a.date === todayStr).length;
    $("my-college-name").textContent = primary;
    $("my-college-badge").textContent = pToday > 0 ? `今日 +${pToday}` : `${pPosts.length} 篇`;

    if (state.drillChannel) {
      $("channel-directory").hidden = true;
      $("channel-drill").hidden = false;
      const ch = CHANNEL_MAP[state.drillChannel] || { name: state.drillChannel, short: state.drillChannel, group: "official" };
      const posts = state.articles.filter((a) => a.account === state.drillChannel);
      $("drill-group").textContent = `${ch.group === "college" ? "各大学院" : ch.group === "campus" ? "校园生活" : "学校官方"} · ${posts.length} 篇`;
      $("drill-name").textContent = state.drillChannel;
      const followed = state.follows.has(state.drillChannel);
      $("drill-follow-btn").textContent = followed ? "取消关注" : "+ 关注";
      const pBtn = $("drill-primary-btn");
      if (ch.group === "college") {
        pBtn.hidden = false;
        pBtn.textContent = state.profile.college === state.drillChannel ? "★ 我的学院" : "设为我的学院";
      } else {
        pBtn.hidden = true;
      }
      $("drill-list").innerHTML = posts.length
        ? posts.slice(0, 40).map((a) => renderArticleCardHTML(a)).join("")
        : `<div class="glass-card"><span class="muted-line">暂无动态</span></div>`;
      return;
    }

    $("channel-directory").hidden = false;
    $("channel-drill").hidden = true;
    const q = state.search.trim().toLowerCase();
    const list = CHANNELS.filter((c) => {
      if (q) return (c.name + c.short).toLowerCase().includes(q);
      if (state.channelGroup === "following") return state.follows.has(c.name);
      return c.group === state.channelGroup && c.name !== primary;
    });
    $("channel-grid").innerHTML = list.length ? list.map((c) => {
      const posts = state.articles.filter((a) => a.account === c.name);
      const isToday = posts[0]?.date === todayStr;
      const on = state.follows.has(c.name);
      return `<div class="glass-card ch-tile" data-open-channel="${esc(c.name)}">
        <div class="ch-tile-top">
          <span class="fc-tag ${isToday ? "is-smart" : ""}">${isToday ? "今日新发" : `${posts.length} 篇`}</span>
          <button type="button" class="star-btn ${on ? "is-on" : ""}" data-toggle-follow="${esc(c.name)}" aria-label="关注">${on ? "★" : "☆"}</button>
        </div>
        <strong>${esc(c.short)}</strong>
        <p class="ch-tile-preview">${esc(posts[0]?.title || "暂无动态")}</p>
      </div>`;
    }).join("") : `<div class="glass-card" style="grid-column:1/-1"><span class="muted-line">轻点频道右上角星标即可关注</span></div>`;
  }

  // ==================== RENDERING: ACADEMICS (5-Day Timetable + Exams) ====================
  function renderAcademics() {
    document.querySelectorAll("#acad-tabs .seg-item").forEach((b) =>
      b.classList.toggle("is-active", b.dataset.acadtab === state.acadTab)
    );
    $("acad-timetable-pane").hidden = state.acadTab !== "timetable";
    $("acad-exams-pane").hidden = state.acadTab !== "exams";
    $("acad-sync-pane").hidden = state.acadTab !== "sync";

    $("tt-times").innerHTML = BUPT_PERIODS.map(([n, tm]) =>
      `<div class="tt-time-slot"><b>${n}</b><span>${tm}</span></div>`
    ).join("");

    $("tt-grid").innerHTML = state.schedule.map((c) => `
      <button type="button" class="tt-block ${c.dark ? "is-dark" : "is-light"}"
        style="grid-column:${c.day};grid-row:${c.start} / span ${c.span}"
        data-tt-course="${esc(c.id)}">
        <strong>${esc(c.name)}</strong>
        <span>${esc(c.room || "")}</span>
      </button>
    `).join("");

    // Exams
    const sortedExams = [...state.exams].sort((a, b) => (a.date || "9999").localeCompare(b.date || "9999"));
    const next = sortedExams[0];
    if (next) {
      const d = dueShort(next.date);
      $("exam-hero-badge").textContent = d || "已安排";
      $("exam-hero-title").textContent = next.name;
      $("exam-hero-sub").textContent = [next.date, next.time, next.room].filter(Boolean).join(" · ");
      $("exam-ics-btn").hidden = false;
    } else {
      $("exam-hero-badge").textContent = "本地记录";
      $("exam-hero-title").textContent = "暂无考试安排";
      $("exam-hero-sub").textContent = "点下方添加考试，支持导出 .ics 到系统日历";
      $("exam-ics-btn").hidden = true;
    }
    $("exam-list").innerHTML = sortedExams.map((ex) => `
      <div class="glass-card row-between">
        <div>
          <strong style="display:block;font-size:0.95rem">${esc(ex.name)}</strong>
          <span class="muted-line">${esc([ex.date, ex.time, ex.room].filter(Boolean).join(" · "))}</span>
        </div>
        <button type="button" class="task-del" data-del-exam="${esc(ex.id)}" aria-label="删除">✕</button>
      </div>
    `).join("");
  }

  function openCourseActionSheet(course) {
    $("course-sheet-title").textContent = course.name;
    $("course-sheet-save").hidden = true;
    const days = ["", "周一", "周二", "周三", "周四", "周五"];
    const pStart = BUPT_PERIODS[course.start - 1]?.[1] || "";
    $("course-sheet-body").innerHTML = `
      <div class="obsidian-card">
        <span class="eyebrow-light">${days[course.day] || ""} · 第 ${course.start}-${course.start + course.span - 1} 节 · ${pStart}</span>
        <h3 style="margin:8px 0 4px;font-size:1.25rem">${esc(course.name)}</h3>
        <span style="font-size:0.84rem;opacity:0.75">${esc([course.room, course.teacher].filter(Boolean).join(" · "))}</span>
      </div>
      <button type="button" class="primary-action-btn" id="cs-open-notebook">打开「${esc(course.name)}」课程笔记 →</button>
      <button type="button" class="ghost-action-btn" id="cs-del-course">从本地课表移除</button>
    `;
    openSheet("course-sheet");
    $("cs-open-notebook").onclick = () => {
      const list = state.nbCourses[state.nbTerm] || [];
      if (!list.includes(course.name)) {
        list.unshift(course.name);
        state.nbCourses[state.nbTerm] = list;
        lsSet("byra.web.nbCourses", state.nbCourses);
      }
      state.nbActiveCourse = course.name;
      state.nbActiveTab = "lecture";
      closeSheet("course-sheet");
      switchTab(3);
    };
    $("cs-del-course").onclick = () => {
      state.schedule = state.schedule.filter((x) => x.id !== course.id);
      lsSet("byra.web.schedule", state.schedule);
      closeSheet("course-sheet");
      renderAcademics();
    };
  }

  function openAddCourseModal() {
    $("course-sheet-title").textContent = "添加课程";
    $("course-sheet-save").hidden = false;
    $("course-sheet-body").innerHTML = `
      <input type="text" id="new-c-name" class="prof-input" placeholder="课程名称（如：信号与系统）" maxlength="24" />
      <div class="row-between">
        <select id="new-c-day" class="term-select" style="flex:1">
          <option value="1">周一</option><option value="2">周二</option><option value="3">周三</option><option value="4">周四</option><option value="5">周五</option>
        </select>
        <select id="new-c-start" class="term-select" style="flex:1">
          <option value="1">第 1-2 节 (08:00)</option><option value="3">第 3-4 节 (09:50)</option>
          <option value="6">第 6-7 节 (13:00)</option><option value="8">第 8-9 节 (14:45)</option>
          <option value="11">第 11-12 节 (18:30)</option>
        </select>
      </div>
      <input type="text" id="new-c-room" class="prof-input sm" placeholder="教室（如：教三 305）" maxlength="20" />
      <input type="text" id="new-c-teacher" class="prof-input sm" placeholder="教师（选填）" maxlength="16" />
    `;
    openSheet("course-sheet");
    $("course-sheet-save").onclick = () => {
      const name = $("new-c-name").value.trim();
      if (!name) return;
      state.schedule.push({
        id: uuidv4(),
        name,
        day: Number($("new-c-day").value),
        start: Number($("new-c-start").value),
        span: 2,
        room: $("new-c-room").value.trim(),
        teacher: $("new-c-teacher").value.trim(),
        dark: state.schedule.length % 2 === 0
      });
      lsSet("byra.web.schedule", state.schedule);
      closeSheet("course-sheet");
      renderAcademics();
    };
  }

  function openAddExamModal() {
    $("course-sheet-title").textContent = "添加考试";
    $("course-sheet-save").hidden = false;
    $("course-sheet-body").innerHTML = `
      <input type="text" id="new-e-name" class="prof-input" placeholder="考试科目（如：通信原理期末）" maxlength="30" />
      <input type="date" id="new-e-date" class="prof-input sm" value="${beijingDateStr()}" />
      <input type="text" id="new-e-time" class="prof-input sm" placeholder="时间（如：09:00-11:00）" maxlength="20" />
      <input type="text" id="new-e-room" class="prof-input sm" placeholder="考场与座位（如：教三 305 · 座 12）" maxlength="28" />
    `;
    openSheet("course-sheet");
    $("course-sheet-save").onclick = () => {
      const name = $("new-e-name").value.trim();
      if (!name) return;
      state.exams.push({
        id: uuidv4(),
        name,
        date: $("new-e-date").value,
        time: $("new-e-time").value.trim() || "09:00-11:00",
        room: $("new-e-room").value.trim()
      });
      lsSet("byra.web.exams", state.exams);
      closeSheet("course-sheet");
      renderAcademics();
    };
  }

  function exportExamsICS() {
    if (!state.exams.length) return;
    const lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Byra//BUPT Exams//ZH"];
    for (const ex of state.exams) {
      const ymd = (ex.date || beijingDateStr()).replace(/-/g, "");
      lines.push("BEGIN:VEVENT", `UID:${ex.id}@byra.bupt`, `SUMMARY:${ex.name}`, `DTSTART;TZID=Asia/Shanghai:${ymd}T090000`, `DTEND;TZID=Asia/Shanghai:${ymd}T110000`, `LOCATION:${ex.room || "北京邮电大学"}`, "END:VEVENT");
    }
    lines.push("END:VCALENDAR");
    const blob = new Blob([lines.join("\r\n")], { type: "text/calendar;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = "Byra-BUPT-Exams.ics";
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  // ==================== RENDERING: NOTEBOOKS ====================
  async function renderNotebooks() {
    const terms = Object.keys(state.nbCourses);
    if (!terms.includes(state.nbTerm)) terms.unshift(state.nbTerm);
    $("nb-term-select").innerHTML = terms.map((t) => `<option value="${esc(t)}" ${t === state.nbTerm ? "selected" : ""}>${esc(termLabel(t))}</option>`).join("") + `<option value="__new__">+ 开启新学期</option>`;
    $("nb-sort-toggle").textContent = state.nbSortManual ? "手动排序" : "按照片数";

    if (state.nbActiveCourse) {
      $("nb-hub").hidden = true;
      $("nb-workspace").hidden = false;
      $("nb-ws-title").textContent = state.nbActiveCourse;
      document.querySelectorAll("#nb-ws-tabs .seg-item").forEach((b) => b.classList.toggle("is-active", b.dataset.nbtab === state.nbActiveTab));
      const isNote = state.nbActiveTab === "note";
      $("nb-album-pane").hidden = isNote;
      $("nb-note-pane").hidden = !isNote;
      if (isNote) {
        $("nb-note-editor").value = state.nbNotes[`${state.nbTerm}|${state.nbActiveCourse}`] || "";
      } else {
        const photos = await getPhotosFor(state.nbTerm, state.nbActiveCourse, state.nbActiveTab);
        const groups = {};
        for (const p of photos) (groups[p.day] = groups[p.day] || []).push(p);
        const days = Object.keys(groups).sort().reverse();
        $("nb-album-groups").innerHTML = days.length ? days.map((day) => `<div>
          <div class="nb-day-head">${esc(day)} · ${groups[day].length} 张</div>
          <div class="nb-photo-grid">${groups[day].map((p) =>
            `<div class="nb-photo-item" data-zoom-photo="${p.dataUrl}"><img src="${p.dataUrl}" alt="" /><button type="button" class="nb-photo-del" data-del-photo="${esc(p.id)}">✕</button></div>`
          ).join("")}</div>
        </div>`).join("") : `<div class="glass-card"><span class="muted-line">还没有照片，点上方拍板书或导入</span></div>`;
      }
      return;
    }

    $("nb-hub").hidden = false;
    $("nb-workspace").hidden = true;
    const courses = state.nbCourses[state.nbTerm] || [];
    const counts = await getAllPhotoCounts(state.nbTerm);
    const totalPhotos = Object.values(counts).reduce((a, b) => a + b, 0);
    const totalNotes = courses.filter((c) => Boolean((state.nbNotes[`${state.nbTerm}|${c}`] || "").trim())).length;
    $("nb-ov-courses").textContent = String(courses.length);
    $("nb-ov-photos").textContent = String(totalPhotos);
    $("nb-ov-notes").textContent = String(totalNotes);

    const list = state.nbSortManual ? [...courses] : [...courses].sort((a, b) => (counts[b] || 0) - (counts[a] || 0));
    $("nb-course-list").innerHTML = list.length ? list.map((c, idx) => {
      const n = counts[c] || 0;
      const hasNote = Boolean((state.nbNotes[`${state.nbTerm}|${c}`] || "").trim());
      const reorderBtns = state.nbSortManual ? `
        <button type="button" class="nb-move-btn" data-nb-move="${idx}" data-nb-dir="-1" aria-label="上移">↑</button>
        <button type="button" class="nb-move-btn" data-nb-move="${idx}" data-nb-dir="1" aria-label="下移">↓</button>
      ` : "";
      return `<div class="glass-card nb-course-card" data-open-course="${esc(c)}">
        <div><strong>${esc(c)}</strong><small>${hasNote ? "含随心记" : "课堂笔记 · 作业 · 随心记"}</small></div>
        <div class="nb-course-right">${reorderBtns}<span class="nb-count-badge">${n} 图</span></div>
      </div>`;
    }).join("") : `<div class="glass-card"><span class="muted-line">点右上角新建你的第一门课程</span></div>`;
  }

  // ==================== RENDERING: TASKS ====================
  function dueShort(due) {
    if (!due) return "";
    const diff = Math.round((new Date(due + "T00:00:00") - new Date(beijingDateStr() + "T00:00:00")) / 86400000);
    if (diff < 0) return `逾 ${-diff}d`;
    if (diff === 0) return "今天";
    if (diff === 1) return "明天";
    return `${diff} 天`;
  }
  function addTask(title, due = "") {
    if (state.tasks.some((t) => t.title === title && !t.done)) {
      showToast("待办", "已在清单中", title);
      return;
    }
    state.tasks.unshift({ id: uuidv4(), title, due, done: false });
    lsSet("byra.web.tasks", state.tasks);
    renderTasks();
    renderBentoTasks();
    showToast("待办", "已加入待办 ✓", title);
  }
  function renderTasks() {
    const pendingCnt = state.tasks.filter((t) => !t.done).length;
    $("task-ov-pending").textContent = String(pendingCnt);
    $("task-ov-done").textContent = String(state.tasks.length - pendingCnt);
    const sorted = [...state.tasks].sort((a, b) => Number(a.done) - Number(b.done));
    $("task-list").innerHTML = sorted.length ? sorted.map((t) => `<div class="glass-card task-row ${t.done ? "is-done" : ""}">
      <button type="button" class="task-check" data-toggle-task="${esc(t.id)}">${t.done ? "✓" : ""}</button>
      <div class="task-info">
        <span class="task-title">${esc(t.title)}</span>
        ${t.due ? `<span class="task-due">${esc(t.due)} · ${esc(dueShort(t.due))}</span>` : ""}
      </div>
      <button type="button" class="task-del" data-del-task="${esc(t.id)}" aria-label="删除">✕</button>
    </div>`).join("") : `<div class="glass-card"><span class="muted-line">暂无待办，可在上方新建或从资讯一键添加</span></div>`;
  }

  // ==================== RENDERING: AGENT SHEET ====================
  function renderAgentSheet() {
    const parts = [state.profile.grade, collegeShort(), state.profile.major].filter((x) => x && x !== "未设置");
    $("agent-profile-text").textContent = parts.length ? parts.join(" · ") : "设置年级与专业";
    const snap = state.intel;
    const chips = snap?.suggested_queries || ["近期截止事项", "元旦寒假安排", "可加创新学分", "两校区班车"];
    $("agent-prompt-chips").innerHTML = chips.map((c) =>
      `<button type="button" class="chip ${state.agentReply?.query === c ? "is-active" : ""}" data-agent-chip="${esc(c)}">${esc(c)}</button>`
    ).join("");

    if (state.agentReply) {
      $("agent-main-panes").hidden = true;
      $("agent-ask-result").hidden = false;
      const r = state.agentReply;
      const ddls = (r.deadlines || []).slice(0, 3).map((d) => renderDDLCardHTML(d)).join("");
      const hits = (r.hits || []).map((h) => `<article class="glass-card feed-card" data-open-url="${esc(h.url)}" data-open-article="${esc(h.id)}">
        <div class="fc-meta"><span class="fc-source">${esc(h.account)}</span><span class="fc-date">${esc((h.date || "").slice(5).replace("-", "."))}</span></div>
        <h4 class="fc-title">${esc(h.title)}</h4>
        ${h.summary ? `<p class="fc-summary">${esc(h.summary)}</p>` : ""}
      </article>`).join("");
      $("agent-ask-result").innerHTML = `
        <div class="obsidian-card"><span class="eyebrow-light">✦ 智脑</span><p style="margin:8px 0 0;font-weight:600;line-height:1.5">${esc(r.answer)}</p></div>
        <div class="view-stack" style="margin-top:11px">${ddls}${hits}</div>
      `;
      return;
    }

    $("agent-ask-result").hidden = true;
    $("agent-main-panes").hidden = false;
    if (!snap) {
      $("agent-pane-body").innerHTML = `<div class="skeleton-card"></div>`;
      return;
    }
    const ddls = snap.deadlines || [];
    const cls = snap.clusters || [];
    const hiddenCnt = snap.hidden_irrelevant_ddls || 0;
    $("agent-ddl-tab").textContent = `DDL ${ddls.length}`;
    $("agent-cl-tab").textContent = `脉络 ${cls.length}`;
    document.querySelectorAll("#agent-tabs .seg-item").forEach((b) => b.classList.toggle("is-active", Number(b.dataset.atab) === state.agentTab));

    if (state.agentTab === 0) {
      const picks = (snap.briefing?.top_picks || []).slice(0, 8);
      $("agent-pane-body").innerHTML = `
        <div class="obsidian-card">
          <div style="font-size:1.06rem;font-weight:700;line-height:1.42">${esc(snap.headline)}</div>
          <div class="pulse-hero-stats">
            <div><strong>${ddls.length}</strong><span>相关截止</span></div>
            <div><strong>${hiddenCnt}</strong><span>已过滤</span></div>
            <div><strong>${cls.length}</strong><span>热点脉络</span></div>
          </div>
        </div>
        <div class="feed-list">${picks.map((p) => `<article class="glass-card feed-card" data-open-url="${esc(p.url)}" data-open-article="${esc(p.id)}">
          <div class="fc-meta">
            <span class="fc-source">${esc(p.account)}</span>
            ${p.reason && p.reason !== "全校师生" ? `<span class="fc-tag is-smart">✦ ${esc(p.reason)}</span>` : ""}
            <span class="fc-date">${esc((p.date || "").slice(5).replace("-", "."))}</span>
          </div>
          <h4 class="fc-title">${esc(p.title)}</h4>
          ${p.summary ? `<p class="fc-summary">${esc(p.summary)}</p>` : ""}
        </article>`).join("")}</div>`;
    } else if (state.agentTab === 1) {
      const bar = (hiddenCnt > 0 || state.showAllDDLs)
        ? `<div class="glass-card filter-strip"><span>${state.showAllDDLs ? "全部截止" : `已过滤 ${hiddenCnt} 项无关`}</span><button type="button" class="pill-btn sm is-dark" id="agent-toggle-ddls">${state.showAllDDLs ? "仅相关" : "全部"}</button></div>`
        : "";
      $("agent-pane-body").innerHTML = `${bar}<div class="feed-list">${
        ddls.length ? ddls.map(renderDDLCardHTML).join("") : `<div class="glass-card"><span class="muted-line">暂无与你相关的紧迫截止</span></div>`
      }</div>`;
    } else {
      $("agent-pane-body").innerHTML = `<div class="feed-list">${cls.map((cl) => `<div class="glass-card">
        <div class="fc-meta"><span class="fc-tag is-smart">${cl.count} 篇</span><span class="fc-date">${esc((cl.latest_date || "").slice(5).replace("-", "."))}</span></div>
        <h4 class="fc-title" style="margin-top:6px">${esc(cl.topic)}</h4>
        <div class="timeline-list">${(cl.timeline || []).slice(0, 4).map((n) => `<div class="timeline-item" data-open-url="${esc(n.url)}" data-open-article="${esc(n.id)}">
          <small>${esc((n.date || "").slice(5).replace("-", "."))} · ${esc(n.account)}</small>
          <strong>${esc(n.title)}</strong>
        </div>`).join("")}</div>
      </div>`).join("")}</div>`;
    }
  }

  function renderDDLCardHTML(d) {
    const left = Number(d.days_left ?? 0);
    const urgent = left <= 3;
    const added = state.tasks.some((t) => t.title === d.title && !t.done);
    return `<div class="glass-card ddl-card">
      <div class="ddl-box ${urgent ? "is-urgent" : ""}"><strong>${left === 0 ? "今天" : left}</strong><span>${left === 0 ? "截止" : "天后"}</span></div>
      <div class="ddl-main">
        <span class="muted-line">${esc(d.account)} · ${esc((d.deadline || "").slice(5).replace("-", "."))}</span>
        <h4>${esc(d.title)}</h4>
        <div class="ddl-actions">
          <button type="button" class="pill-btn sm ${added ? "" : "is-dark"}" data-add-ddl-title="${esc(d.title)}" data-add-ddl-due="${esc(d.deadline || "")}">${added ? "已加待办" : "+ 加待办"}</button>
          <button type="button" class="muted-line" data-open-url="${esc(d.url)}" data-open-article="${esc(d.id)}">看原文 ›</button>
        </div>
      </div>
    </div>`;
  }

  async function runAgentAsk(q) {
    const text = (q || "").trim();
    if (!text) { state.agentReply = null; $("agent-ask-clear").hidden = true; renderAgentSheet(); return; }
    $("agent-ask-input").value = text;
    $("agent-ask-clear").hidden = false;
    $("agent-main-panes").hidden = true;
    $("agent-ask-result").hidden = false;
    $("agent-ask-result").innerHTML = `<div class="glass-card"><span class="muted-line">检索中…</span></div>`;
    const qs = new URLSearchParams({ q: text });
    if (state.profile.grade) qs.set("grade", state.profile.grade);
    const cs = collegeShort();
    if (cs && cs !== "未设置") qs.set("college", cs);
    if (state.profile.major) qs.set("major", state.profile.major);
    try {
      const r = await fetch(`${INTEL_ASK_URL}?${qs.toString()}`, { cache: "no-store" });
      state.agentReply = await r.json();
    } catch {
      state.agentReply = { query: text, answer: "网络暂不可用，请稍后重试。", hits: [], deadlines: [] };
    }
    renderAgentSheet();
  }

  // Sheets
  function openSheet(id) {
    const el = $(id);
    el.classList.add("is-open");
    el.setAttribute("aria-hidden", "false");
    document.body.classList.add("sheet-open");
  }
  function closeSheet(id) {
    const el = $(id);
    el.classList.remove("is-open");
    el.setAttribute("aria-hidden", "true");
    if (!document.querySelector(".sheet-backdrop.is-open")) {
      document.body.classList.remove("sheet-open");
    }
  }

  function openReader(article) {
    $("reader-meta").textContent = `${article.short} · ${article.date}`;
    $("reader-title").textContent = article.title;
    $("reader-add-task").onclick = () => addTask(article.title);
    const link = $("reader-orig-link");
    if (article.url) { link.href = article.url; link.hidden = false; } else link.hidden = true;
    $("reader-gallery").innerHTML = (article.imgs || []).map((src) =>
      `<img src="${esc(src)}" alt="" loading="lazy" referrerpolicy="no-referrer" onerror="this.remove()" />`
    ).join("");
    $("reader-body").textContent = article.body || article.summary || "正文请点击上方打开原文查看。";
    openSheet("article-sheet");
  }

  function renderServicesStats() {
    const nick = (state.profile.nickname || "").trim() || "邮苑同学";
    const sub = [state.profile.grade, collegeShort(), state.profile.major].filter((x) => x && x !== "未设置").join(" · ") || "点此设置年级与专业";
    $("svc-profile-name").textContent = nick;
    $("svc-profile-sub").textContent = sub;
    $("svc-avatar-badge").textContent = nick === "邮苑同学" ? "✦" : nick.slice(0, 1);
    $("svc-stat-articles").textContent = String(state.articles.length || "—");
    $("svc-stat-channels").textContent = String(new Set(state.articles.map((a) => a.account)).size || 33);
    if (state.lastSync) {
      $("svc-stat-time").textContent = `${String(state.lastSync.getHours()).padStart(2, "0")}:${String(state.lastSync.getMinutes()).padStart(2, "0")}`;
    }
    $("toggle-metrics").checked = state.metrics;
    $("toggle-alerts").checked = state.alerts;
    const isGH = window.location.hostname.includes("github.io");
    const isBJ = window.location.hostname === "47.94.250.140";
    $("svc-host-badge").textContent = isGH ? "当前：GitHub 备用" : isBJ ? "当前：北京节点" : "本地预览";
    $("link-beijing-app").classList.toggle("is-dark", isBJ);
    $("link-gh-app").classList.toggle("is-dark", isGH);
    const nativeHref = isBJ ? "https://47.94.250.140/byra/" : "../";
    if ($("native-promo-link")) $("native-promo-link").href = nativeHref;
    if ($("acad-native-link")) $("acad-native-link").href = nativeHref;
  }

  // Profile Sheet
  let draftProfile = { ...state.profile };
  function openProfileEditor() {
    draftProfile = { ...state.profile };
    $("prof-nickname").value = draftProfile.nickname || "";
    $("prof-custom-major").value = draftProfile.major || "";
    renderProfileEditorPills();
    openSheet("profile-sheet");
  }
  function renderProfileEditorPills() {
    $("prof-grades").innerHTML = GRADES.map((g) =>
      `<button type="button" class="chip ${draftProfile.grade === g ? "is-active" : ""}" data-pgrade="${esc(g)}">${esc(g)}</button>`
    ).join("");
    $("prof-colleges").innerHTML = COLLEGES.map((c) =>
      `<button type="button" class="chip ${draftProfile.college === c.name ? "is-active" : ""}" data-pcollege="${esc(c.name)}">${esc(c.short)}</button>`
    ).join("");
    const cs = CHANNEL_MAP[draftProfile.college]?.short || "信通院";
    const list = MAJORS[cs] || MAJORS["信通院"];
    $("prof-majors").innerHTML = list.map((m) =>
      `<button type="button" class="chip ${draftProfile.major === m ? "is-active" : ""}" data-pmajor="${esc(m)}">${esc(m)}</button>`
    ).join("");
  }

  // ==================== INTERACTIVE DRAGGABLE iOS 26 LIQUID GLASS DOCK ====================
  const TAB_TITLES = ["今日邮苑", "学院与官方", "北邮教务", "课程笔记", "待办清单"];
  function setLensTab(idx, dragging = false, rawOffsetPx = null) {
    const lens = $("floating-lens");
    if (dragging && rawOffsetPx !== null) {
      lens.style.transform = `translate3d(${rawOffsetPx}px, 0, 0) scale(1.07, 1.05)`;
    } else {
      lens.style.transform = `translate3d(${idx * 100}%, 0, 0) scale(1)`;
    }
  }

  function switchTab(idx) {
    state.tab = Math.max(0, Math.min(4, idx));
    $("page-title").textContent = TAB_TITLES[state.tab];
    $("eyebrow-row").hidden = state.tab === 1 || state.tab === 3 || state.tab === 4;
    document.querySelectorAll(".tab-view").forEach((el) => el.classList.toggle("is-active", Number(el.dataset.tab) === state.tab));
    document.querySelectorAll(".nav-tab").forEach((el) => el.classList.toggle("is-active", Number(el.dataset.goTab) === state.tab));
    setLensTab(state.tab, false);
    if (state.tab === 1) renderChannels();
    if (state.tab === 2) renderAcademics();
    if (state.tab === 3) renderNotebooks();
    if (state.tab === 4) renderTasks();
    window.scrollTo({ top: 0, behavior: "instant" });
  }

  function initDraggableLiquidDock() {
    const track = $("floating-track");
    let activePtr = null;
    let moved = false;
    let suppressClickUntil = 0;
    let startX = 0;
    let hoverIdx = state.tab;

    const indexFromClientX = (clientX) => {
      const rect = track.getBoundingClientRect();
      const innerW = rect.width - 10;
      const rel = Math.max(0, Math.min(innerW - 1, clientX - rect.left - 5));
      const tabW = innerW / 5;
      const idx = Math.max(0, Math.min(4, Math.floor(rel / tabW)));
      const clampedPx = Math.max(0, Math.min(innerW - tabW, rel - tabW / 2));
      return { idx, clampedPx };
    };

    // Standard tap / click / keyboard Enter support on every dock button
    track.querySelectorAll("[data-go-tab]").forEach((btn) => {
      btn.addEventListener("click", () => {
        if (Date.now() < suppressClickUntil) return;
        switchTab(Number(btn.dataset.goTab));
      });
    });

    track.addEventListener("pointerdown", (e) => {
      if (e.button && e.button !== 0) return;
      activePtr = e.pointerId;
      moved = false;
      startX = e.clientX;
      hoverIdx = state.tab;
    });

    track.addEventListener("pointermove", (e) => {
      if (activePtr !== e.pointerId) return;
      if (!moved && Math.abs(e.clientX - startX) > 7) {
        moved = true;
        track.classList.add("is-dragging");
        track.setPointerCapture?.(e.pointerId);
      }
      if (!moved) return;
      const { idx, clampedPx } = indexFromClientX(e.clientX);
      setLensTab(idx, true, clampedPx);
      if (idx !== hoverIdx) {
        hoverIdx = idx;
        document.querySelectorAll(".nav-tab").forEach((el) =>
          el.classList.toggle("is-active", Number(el.dataset.goTab) === idx)
        );
      }
    });

    const finishDrag = (e) => {
      if (activePtr !== e.pointerId) return;
      activePtr = null;
      track.classList.remove("is-dragging");
      if (moved) {
        suppressClickUntil = Date.now() + 260;
        switchTab(hoverIdx);
      } else {
        setLensTab(state.tab, false);
      }
    };
    track.addEventListener("pointerup", finishDrag);
    track.addEventListener("pointercancel", finishDrag);
  }

  // ==================== EVENT WIRING ====================
  function bindEvents() {
    initDraggableLiquidDock();

    $("bento-go-academics").addEventListener("click", () => switchTab(2));
    $("bento-live-tile").addEventListener("click", () => switchTab(2));
    $("bento-tasks-tile").addEventListener("click", () => switchTab(4));
    $("btn-toggle-theme").addEventListener("click", () => applyTheme(state.theme === "dark" ? "light" : "dark"));
    $("btn-open-agent").addEventListener("click", () => { openSheet("agent-sheet"); renderAgentSheet(); if (!state.intel) loadIntel(); });
    $("btn-open-services").addEventListener("click", () => { renderServicesStats(); openSheet("services-sheet"); });
    $("btn-toggle-search").addEventListener("click", () => {
      const wrap = $("search-wrap");
      wrap.hidden = !wrap.hidden;
      if (!wrap.hidden) $("global-search").focus();
      else { state.search = ""; $("global-search").value = ""; renderTodayFeed(); renderChannels(); }
    });
    $("global-search").addEventListener("input", (e) => { state.search = e.target.value; renderTodayFeed(); renderChannels(); });
    $("search-clear").addEventListener("click", () => { state.search = ""; $("global-search").value = ""; renderTodayFeed(); renderChannels(); });
    $("notice-dismiss").addEventListener("click", () => {
      if (state.notice?.id) lsSet("byra.web.dismissedNotice", state.notice.id);
      $("notice-banner").hidden = true;
    });
    $("toast-close").addEventListener("click", () => { $("live-toast").hidden = true; });
    $("lightbox-close").addEventListener("click", () => { $("photo-lightbox").hidden = true; });
    $("photo-lightbox").addEventListener("click", (e) => { if (e.target === $("photo-lightbox")) $("photo-lightbox").hidden = true; });

    document.querySelectorAll("[data-close-sheet]").forEach((b) => b.addEventListener("click", () => closeSheet(b.dataset.closeSheet)));
    document.querySelectorAll(".sheet-backdrop").forEach((bg) => bg.addEventListener("click", (e) => { if (e.target === bg) closeSheet(bg.id); }));

    // Alert Prompt Sheet Actions
    $("alert-prompt-enable").addEventListener("click", enableSmartAlertsFromUserGesture);
    $("alert-prompt-later").addEventListener("click", () => {
      lsSet("byra.web.alertPrompted", true);
      closeSheet("alert-prompt-sheet");
    });

    // Today Filter Chips
    $("today-chips").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-tfilter]");
      if (!btn) return;
      state.todayFilter = btn.dataset.tfilter;
      state.smartSort = state.todayFilter === "smart";
      lsSet("byra.web.smartSort", state.smartSort);
      renderTodayChips();
      renderTodayFeed();
    });

    // Global delegated clicks
    document.body.addEventListener("click", async (e) => {
      const addDdl = e.target.closest("[data-add-ddl-title]");
      if (addDdl) {
        e.stopPropagation();
        addTask(addDdl.dataset.addDdlTitle, addDdl.dataset.addDdlDue || "");
        renderAgentSheet();
        return;
      }
      const toggleFollow = e.target.closest("[data-toggle-follow]");
      if (toggleFollow) {
        e.stopPropagation();
        const acc = toggleFollow.dataset.toggleFollow;
        if (state.follows.has(acc)) state.follows.delete(acc); else state.follows.add(acc);
        lsSet("byra.web.follows", Array.from(state.follows));
        renderChannels();
        renderTodayChips();
        loadIntel();
        return;
      }
      const openCh = e.target.closest("[data-open-channel]");
      if (openCh) { state.drillChannel = openCh.dataset.openChannel; renderChannels(); return; }
      const ttCourse = e.target.closest("[data-tt-course]");
      if (ttCourse) {
        const found = state.schedule.find((x) => x.id === ttCourse.dataset.ttCourse);
        if (found) openCourseActionSheet(found);
        return;
      }
      const delEx = e.target.closest("[data-del-exam]");
      if (delEx) {
        state.exams = state.exams.filter((x) => x.id !== delEx.dataset.delExam);
        lsSet("byra.web.exams", state.exams);
        renderAcademics();
        return;
      }
      const moveBtn = e.target.closest("[data-nb-move]");
      if (moveBtn) {
        e.stopPropagation();
        const i = Number(moveBtn.dataset.nbMove);
        const dir = Number(moveBtn.dataset.nbDir);
        const list = [...(state.nbCourses[state.nbTerm] || [])];
        const j = i + dir;
        if (j >= 0 && j < list.length) {
          [list[i], list[j]] = [list[j], list[i]];
          state.nbCourses[state.nbTerm] = list;
          lsSet("byra.web.nbCourses", state.nbCourses);
          renderNotebooks();
        }
        return;
      }
      const delPhoto = e.target.closest("[data-del-photo]");
      if (delPhoto) { e.stopPropagation(); await deletePhotoRecord(delPhoto.dataset.delPhoto); renderNotebooks(); return; }
      const zoomPhoto = e.target.closest("[data-zoom-photo]");
      if (zoomPhoto) { $("lightbox-img").src = zoomPhoto.dataset.zoomPhoto; $("photo-lightbox").hidden = false; return; }
      const openArt = e.target.closest("[data-open-article]");
      if (openArt) {
        const found = state.articles.find((a) => a.id === openArt.dataset.openArticle);
        if (found) { openReader(found); return; }
        const url = openArt.dataset.openUrl;
        if (url && url.startsWith("https://")) window.open(url, "_blank", "noopener");
        return;
      }
      const openCourse = e.target.closest("[data-open-course]");
      if (openCourse) { state.nbActiveCourse = openCourse.dataset.openCourse; state.nbActiveTab = "lecture"; renderNotebooks(); return; }
      const togTask = e.target.closest("[data-toggle-task]");
      if (togTask) {
        const t = state.tasks.find((x) => x.id === togTask.dataset.toggleTask);
        if (t) { t.done = !t.done; lsSet("byra.web.tasks", state.tasks); renderTasks(); renderBentoTasks(); }
        return;
      }
      const delTask = e.target.closest("[data-del-task]");
      if (delTask) { state.tasks = state.tasks.filter((x) => x.id !== delTask.dataset.delTask); lsSet("byra.web.tasks", state.tasks); renderTasks(); renderBentoTasks(); return; }
      const chip = e.target.closest("[data-agent-chip]");
      if (chip) { runAgentAsk(chip.dataset.agentChip); return; }
      if (e.target.id === "agent-toggle-ddls") { state.showAllDDLs = !state.showAllDDLs; loadIntel(); }
    });

    // Channels Controls
    $("channel-groups").addEventListener("click", (e) => {
      const b = e.target.closest("[data-cgroup]");
      if (!b) return;
      state.channelGroup = b.dataset.cgroup;
      document.querySelectorAll("#channel-groups .ul-tab").forEach((x) => x.classList.toggle("is-active", x === b));
      renderChannels();
    });
    $("channel-back").addEventListener("click", () => { state.drillChannel = null; renderChannels(); });
    $("drill-follow-btn").addEventListener("click", () => {
      const acc = state.drillChannel;
      if (!acc) return;
      if (state.follows.has(acc)) state.follows.delete(acc); else state.follows.add(acc);
      lsSet("byra.web.follows", Array.from(state.follows));
      renderChannels();
      loadIntel();
    });
    $("drill-primary-btn").addEventListener("click", () => {
      if (!state.drillChannel) return;
      state.profile.college = state.drillChannel;
      state.follows.add(state.drillChannel);
      lsSet("byra.web.profile", state.profile);
      lsSet("byra.web.follows", Array.from(state.follows));
      renderChannels();
      renderTodayChips();
      loadIntel();
    });
    $("btn-pick-college").addEventListener("click", openProfileEditor);
    $("btn-open-my-college").addEventListener("click", () => { state.drillChannel = state.profile.college || "北邮信息与通信工程学院"; renderChannels(); });

    // Academics Controls
    $("acad-tabs").addEventListener("click", (e) => {
      const b = e.target.closest("[data-acadtab]");
      if (!b) return;
      state.acadTab = b.dataset.acadtab;
      renderAcademics();
    });
    $("tt-add-course").addEventListener("click", openAddCourseModal);
    $("exam-add-btn").addEventListener("click", openAddExamModal);
    $("exam-ics-btn").addEventListener("click", exportExamsICS);

    // Notebooks Controls
    $("nb-term-select").addEventListener("change", (e) => {
      if (e.target.value === "__new__") {
        const p = state.nbTerm.split("-");
        const y1 = Number(p[0]), y2 = Number(p[1]);
        const next = p[2] === "1" ? `${y1}-${y2}-2` : `${y2}-${y2 + 1}-1`;
        state.nbTerm = next;
        if (!state.nbCourses[next]) state.nbCourses[next] = [];
        lsSet("byra.web.nbTerm", next);
        lsSet("byra.web.nbCourses", state.nbCourses);
      } else {
        state.nbTerm = e.target.value;
        lsSet("byra.web.nbTerm", state.nbTerm);
      }
      renderNotebooks();
    });
    $("nb-sort-toggle").addEventListener("click", () => {
      state.nbSortManual = !state.nbSortManual;
      lsSet("byra.web.nbSortManual", state.nbSortManual);
      renderNotebooks();
    });
    $("nb-add-course").addEventListener("click", () => {
      const name = (prompt("输入课程名称（如：信号与系统）") || "").trim().slice(0, 24);
      if (!name) return;
      const list = state.nbCourses[state.nbTerm] || [];
      if (!list.includes(name)) { list.push(name); state.nbCourses[state.nbTerm] = list; lsSet("byra.web.nbCourses", state.nbCourses); }
      renderNotebooks();
    });
    $("nb-ws-back").addEventListener("click", () => { state.nbActiveCourse = null; renderNotebooks(); });
    $("nb-ws-tabs").addEventListener("click", (e) => {
      const b = e.target.closest("[data-nbtab]");
      if (b) { state.nbActiveTab = b.dataset.nbtab; renderNotebooks(); }
    });
    $("nb-photo-input").addEventListener("change", async (e) => {
      const files = Array.from(e.target.files || []).slice(0, 6);
      const day = beijingDateStr();
      for (const f of files) {
        try {
          const dataUrl = await compressImageFile(f);
          await savePhotoRecord({ id: uuidv4(), term: state.nbTerm, course: state.nbActiveCourse, bucket: state.nbActiveTab, day, createdAt: Date.now(), dataUrl });
        } catch {}
      }
      e.target.value = "";
      renderNotebooks();
    });
    $("nb-note-editor").addEventListener("input", (e) => {
      state.nbNotes[`${state.nbTerm}|${state.nbActiveCourse}`] = e.target.value;
      lsSet("byra.web.nbNotes", state.nbNotes);
      $("nb-save-hint").textContent = "已自动保存 ✓";
    });

    // Tasks Form
    $("task-form").addEventListener("submit", (e) => {
      e.preventDefault();
      const title = $("task-input-title").value.trim();
      if (!title) return;
      addTask(title, $("task-input-due").value);
      $("task-input-title").value = "";
      $("task-input-due").value = "";
    });

    // Agent Controls
    $("agent-profile-btn").addEventListener("click", openProfileEditor);
    $("agent-tabs").addEventListener("click", (e) => {
      const b = e.target.closest("[data-atab]");
      if (b) { state.agentTab = Number(b.dataset.atab); renderAgentSheet(); }
    });
    $("agent-ask-form").addEventListener("submit", (e) => { e.preventDefault(); runAgentAsk($("agent-ask-input").value); });
    $("agent-ask-clear").addEventListener("click", () => { $("agent-ask-input").value = ""; runAgentAsk(""); });
    $("agent-bell-btn").addEventListener("click", () => {
      if (!state.alerts) { openSheet("alert-prompt-sheet"); return; }
      const topDDL = state.intel?.deadlines?.[0];
      showToast("智脑提醒", topDDL ? (topDDL.days_left <= 1 ? `🔥 最后一天 · ${topDDL.account}` : `⏳ ${topDDL.days_left} 天后截止 · ${topDDL.account}`) : "✦ 邮苑智脑已就绪", topDDL?.alert_copy || "重要 DDL 与本院动态将准时送达 ✨", true);
    });

    // Services Controls
    $("btn-edit-profile").addEventListener("click", openProfileEditor);
    $("svc-refresh-btn").addEventListener("click", () => { loadArticles(); loadIntel(); });
    $("svc-open-feedback").addEventListener("click", () => {
      const box = $("svc-feedback-box");
      box.hidden = !box.hidden;
      if (!box.hidden) $("fb-message").focus();
    });
    $("svc-open-alert-guide").addEventListener("click", () => { closeSheet("services-sheet"); setTimeout(() => openSheet("alert-prompt-sheet"), 180); });
    $("toggle-metrics").addEventListener("change", (e) => {
      state.metrics = e.target.checked;
      lsSet("byra.web.metrics", state.metrics);
      if (state.metrics) { reportWebTelemetry(true); syncWebProfile(); }
    });
    $("toggle-alerts").addEventListener("change", async (e) => {
      const want = e.target.checked;
      if (want) { await enableSmartAlertsFromUserGesture(); }
      else { state.alerts = false; lsSet("byra.web.alerts", false); }
    });
    $("btn-test-alert").addEventListener("click", () => {
      const topDDL = state.intel?.deadlines?.[0];
      showToast("智脑提醒", topDDL ? `🔥 最后一天 · ${topDDL.account}` : "✦ Byra 提醒", topDDL?.alert_copy || "专属 DDL 与本院急讯将准时推送 ✨", true);
    });
    $("fb-submit").addEventListener("click", async () => {
      const msg = $("fb-message").value.trim();
      if (msg.length < 3) { $("fb-status").textContent = "请至少输入 3 个字"; return; }
      $("fb-status").textContent = "发送中…";
      try {
        const r = await fetch(FEEDBACK_URL, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ platform: "web", version: APP_VERSION, category: "feature", message: msg, contact: $("fb-contact").value.trim() })
        });
        if (r.status === 204 || r.ok) { $("fb-message").value = ""; $("fb-status").textContent = "已送达开发者 ✓"; }
        else $("fb-status").textContent = "提交失败，请重试";
      } catch { $("fb-status").textContent = "网络异常，请重试"; }
    });

    // Profile Editor Events
    $("prof-grades").addEventListener("click", (e) => {
      const b = e.target.closest("[data-pgrade]");
      if (b) { draftProfile.grade = draftProfile.grade === b.dataset.pgrade ? "" : b.dataset.pgrade; renderProfileEditorPills(); }
    });
    $("prof-colleges").addEventListener("click", (e) => {
      const b = e.target.closest("[data-pcollege]");
      if (!b) return;
      draftProfile.college = b.dataset.pcollege;
      const cs = CHANNEL_MAP[draftProfile.college]?.short || "信通院";
      const list = MAJORS[cs] || MAJORS["信通院"];
      if (!list.includes(draftProfile.major)) { draftProfile.major = list[0] || ""; $("prof-custom-major").value = draftProfile.major; }
      renderProfileEditorPills();
    });
    $("prof-majors").addEventListener("click", (e) => {
      const b = e.target.closest("[data-pmajor]");
      if (b) { draftProfile.major = b.dataset.pmajor; $("prof-custom-major").value = draftProfile.major; renderProfileEditorPills(); }
    });
    $("profile-save-btn").addEventListener("click", () => {
      draftProfile.nickname = $("prof-nickname").value.trim().slice(0, 20);
      const cm = $("prof-custom-major").value.trim().slice(0, 20);
      if (cm) draftProfile.major = cm;
      state.profile = { ...draftProfile };
      if (state.profile.college) state.follows.add(state.profile.college);
      lsSet("byra.web.profile", state.profile);
      lsSet("byra.web.follows", Array.from(state.follows));
      lsSet("byra.web.onboarded", true);
      closeSheet("profile-sheet");
      renderTodayChips();
      renderChannels();
      renderServicesStats();
      loadIntel();
      reportWebTelemetry(true);
      syncWebProfile();
    });
  }

  function updateWeekEyebrow() {
    const now = new Date();
    const y = now.getFullYear(), m = now.getMonth() + 1;
    const startYear = m === 1 ? y - 1 : y;
    const startMonth = (m >= 2 && m <= 7) ? 2 : 8;
    const w = Math.max(1, Math.min(20, Math.floor((now - new Date(startYear, startMonth, 1)) / (7 * 86400000)) + 1));
    $("week-eyebrow").textContent = `WEEK ${w}`;
  }

  // Boot
  applyTheme(state.theme);
  updateWeekEyebrow();
  bindEvents();
  renderServicesStats();
  renderAcademics();
  renderTasks();
  loadArticles();
  loadIntel();
  loadNotice();
  reportWebTelemetry(false);
  if (lsGet("byra.web.onboarded", false)) syncWebProfile();
  setTimeout(maybeShowFirstVisitAlertPrompt, 2400);
})();
