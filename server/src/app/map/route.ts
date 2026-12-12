export const runtime = "nodejs";
export const dynamic = "force-dynamic";

type Lang = "ko" | "en";

const STRINGS: Record<Lang, { demo: string; stale: string }> = {
  ko: { demo: "시연 데이터", stale: "이전 경로" },
  en: { demo: "Demo data", stale: "Previous route" },
};

const DEMO_SCENE = {
  me: { lat: 36.41045, lng: 128.90985, label: "만휴정" },
  destination: { lat: 36.568, lng: 128.729, label: "안동체육관" },
  official: { lat: 36.568, lng: 128.729, label: "안동체육관" },
  route: [
    [36.41045, 128.90985],
    [36.45, 128.86],
    [36.5, 128.8],
    [36.54, 128.75],
    [36.568, 128.729],
  ],
  routeStale: false,
  others: [
    [
      [36.41045, 128.90985],
      [36.44, 128.9],
      [36.52, 128.82],
      [36.568, 128.729],
    ],
  ],
  hazards: [{ center: [36.5, 128.8], radiusM: 1500, bufferM: 800, label: "산불 시연" }],
  closedRoads: [],
  congested: [],
  fit: true,
};

function toJsLiteral(value: unknown): string {
  const sep = new RegExp("[" + String.fromCharCode(0x2028, 0x2029) + "]", "g");
  return JSON.stringify(value).replace(/</g, "\\u003c").replace(sep, " ");
}

function renderPage(lang: Lang, key: string, demo: boolean): string {
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">
<title>Sowhere map</title>
<style>
  html, body, #map { margin: 0; width: 100%; height: 100%; overflow: hidden; background: #f2f2f2; }
  body { font-family: Pretendard, -apple-system, "Apple SD Gothic Neo", "Noto Sans KR", system-ui, sans-serif; touch-action: manipulation; }
  .pin { transform: translate(-50%, -100%); display: flex; flex-direction: column; align-items: center; pointer-events: none; }
  .pin b { background: #fff; color: #111; font-size: 12px; font-weight: 600; padding: 3px 8px; border-radius: 10px; box-shadow: 0 1px 4px rgba(0,0,0,.25); white-space: nowrap; margin-bottom: 3px; }
  .pin i { width: 16px; height: 16px; border-radius: 50% 50% 50% 0; transform: rotate(-45deg); border: 2px solid #fff; box-shadow: 0 1px 4px rgba(0,0,0,.3); }
  .pin.dest i { background: #D0121B; }
  .pin.official i { background: #8a8a8a; }
  .me { transform: translate(-50%, -50%); width: 14px; height: 14px; border-radius: 50%; background: #111; border: 3px solid #fff; box-shadow: 0 0 0 1px rgba(0,0,0,.2), 0 1px 4px rgba(0,0,0,.35); pointer-events: none; }
  .tag { transform: translate(-50%, -50%); font-size: 11px; color: #D0121B; background: rgba(255,255,255,.9); padding: 1px 6px; border-radius: 8px; white-space: nowrap; pointer-events: none; }
  #chip { position: fixed; left: 12px; bottom: 28px; z-index: 10; display: none; font-size: 11px; color: #555; background: rgba(255,255,255,.92); border: 1px dashed #888; border-radius: 12px; padding: 3px 10px; pointer-events: none; }
  #stale { position: fixed; left: 12px; top: 12px; z-index: 10; display: none; font-size: 12px; color: #555; background: rgba(255,255,255,.92); border-radius: 12px; padding: 3px 10px; pointer-events: none; }
</style>
</head>
<body>
<div id="map"></div>
<div id="chip">${STRINGS[lang].demo}</div>
<div id="stale">${STRINGS[lang].stale}</div>
<script>
(function () {
  var KEY = ${toJsLiteral(key)};
  var STR = ${toJsLiteral(STRINGS[lang])};
  var DEMO = ${demo ? toJsLiteral(DEMO_SCENE) : "null"};
  var RED = "#D0121B", GREY = "#8a8a8a";

  var map = null, ready = false, pending = null, lastJson = null, drawn = [], settled = false;

  function post(msg) {
    console.log("SowhereMap:", msg);
    if (window.SowhereMap && window.SowhereMap.postMessage) window.SowhereMap.postMessage(msg);
  }
  function fail(reason) {
    if (settled) return;
    settled = true;
    post("error:" + reason);
  }

  window.sowhereRender = function (scene) {
    if (typeof scene === "string") scene = JSON.parse(scene);
    if (!ready) { pending = scene; return; }
    draw(scene);
  };

  function ll(p) { return new kakao.maps.LatLng(p[0], p[1]); }
  function add(o) { o.setMap(map); drawn.push(o); return o; }
  function line(path, color, weight, opacity, style) {
    if (!path || path.length < 2) return;
    add(new kakao.maps.Polyline({ path: path.map(ll), strokeColor: color, strokeWeight: weight, strokeOpacity: opacity, strokeStyle: style || "solid" }));
  }
  function overlay(pos, el, yAnchor) {
    add(new kakao.maps.CustomOverlay({ position: pos, content: el, yAnchor: yAnchor }));
  }
  function pinEl(kind, label) {
    var d = document.createElement("div");
    d.className = "pin " + kind;
    var b = document.createElement("b");
    b.textContent = label;
    d.appendChild(b);
    d.appendChild(document.createElement("i"));
    return d;
  }
  function el(cls, text) {
    var d = document.createElement("div");
    d.className = cls;
    if (text) d.textContent = text;
    return d;
  }

  function draw(scene) {
    var json = JSON.stringify(scene);
    if (json === lastJson) return;
    lastJson = json;
    drawn.forEach(function (o) { o.setMap(null); });
    drawn = [];

    var bounds = new kakao.maps.LatLngBounds();
    var extend = function (p) { bounds.extend(ll(p)); };

    (scene.others || []).forEach(function (r) { line(r, "#b8b8b8", 3, 0.9); r.forEach(extend); });
    (scene.congested || []).forEach(function (r) { line(r, "#F28C28", 5, 0.95); r.forEach(extend); });
    (scene.closedRoads || []).forEach(function (r) { line(r, "#111111", 5, 0.9, "dash"); line(r, RED, 3, 0.9, "dash"); r.forEach(extend); });
    if (scene.route) {
      if (scene.routeStale) line(scene.route, "#9a9a9a", 5, 0.9, "dash");
      else line(scene.route, RED, 6, 0.95);
      scene.route.forEach(extend);
    }
    document.getElementById("stale").style.display = scene.route && scene.routeStale ? "block" : "none";

    var hazards = scene.hazards || [];
    hazards.forEach(function (h) {
      var c = ll(h.center);
      add(new kakao.maps.Circle({ center: c, radius: h.radiusM, strokeWeight: 2, strokeColor: RED, strokeOpacity: 0.9, fillColor: RED, fillOpacity: 0.25 }));
      add(new kakao.maps.Circle({ center: c, radius: h.radiusM + h.bufferM, strokeWeight: 2, strokeColor: RED, strokeOpacity: 0.8, strokeStyle: "dash", fillOpacity: 0 }));
      overlay(c, el("tag", h.label), 0.5);
      extend(h.center);
    });
    document.getElementById("chip").style.display = hazards.length ? "block" : "none";

    var dest = scene.destination, off = scene.official;
    var sameSpot = dest && off && dest.lat === off.lat && dest.lng === off.lng;
    if (off && !sameSpot) { overlay(ll([off.lat, off.lng]), pinEl("official", off.label), 0); extend([off.lat, off.lng]); }
    if (dest) { overlay(ll([dest.lat, dest.lng]), pinEl("dest", dest.label), 0); extend([dest.lat, dest.lng]); }
    if (scene.me) { overlay(ll([scene.me.lat, scene.me.lng]), el("me"), 0.5); extend([scene.me.lat, scene.me.lng]); }

    if (scene.fit && !bounds.isEmpty()) map.setBounds(bounds, 80, 40, 80, 40);
  }

  function boot() {
    kakao.maps.load(function () {
      map = new kakao.maps.Map(document.getElementById("map"), { center: new kakao.maps.LatLng(36.5, 128.8), level: 8 });
      ready = true;
      if (!settled) { settled = true; post("ready"); }
      var scene = pending || DEMO;
      pending = null;
      if (scene) draw(scene);
    });
  }

  if (!KEY) { fail("no-key"); return; }
  setTimeout(function () { if (!ready) fail("timeout"); }, 6000);
  var s = document.createElement("script");
  s.src = "//dapi.kakao.com/v2/maps/sdk.js?appkey=" + encodeURIComponent(KEY) + "&autoload=false";
  s.onload = boot;
  s.onerror = function () { fail("sdk"); };
  document.head.appendChild(s);
})();
</script>
</body>
</html>`;
}

export function GET(request: Request): Response {
  const url = new URL(request.url);
  const lang: Lang = url.searchParams.get("lang") === "en" ? "en" : "ko";
  const demo = url.searchParams.get("demo") === "1";
  const html = renderPage(lang, process.env.KAKAO_JS_KEY ?? "", demo);
  return new Response(html, {
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
    },
  });
}
