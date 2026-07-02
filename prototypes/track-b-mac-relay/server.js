const http = require("http");
const os = require("os");
const path = require("path");
const { spawn } = require("child_process");

const port = Number(process.env.PORT || 8787);
const injectorPath = path.join(__dirname, "PointerInjector");
const injector = spawn(injectorPath, [], { stdio: ["pipe", "inherit", "inherit"] });
let acceptedCommands = 0;

injector.on("exit", (code) => {
  console.error(`PointerInjector exited with code ${code}`);
  process.exit(code ?? 1);
});

function localAddresses() {
  return Object.values(os.networkInterfaces())
    .flat()
    .filter((iface) => iface && iface.family === "IPv4" && !iface.internal)
    .map((iface) => iface.address);
}

function sendCommand(command) {
  acceptedCommands += 1;
  if (command === "click" || acceptedCommands % 25 === 0) {
    console.log(`event ${acceptedCommands}: ${command}`);
  }
  injector.stdin.write(`${command}\n`);
}

const page = `<!doctype html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">
  <title>Track B Mac Relay</title>
  <style>
    html, body { margin: 0; height: 100%; overflow: hidden; font: 16px -apple-system, BlinkMacSystemFont, sans-serif; background: #101418; color: #f7f7f2; }
    main { height: 100%; display: grid; grid-template-rows: auto 1fr auto; }
    header, footer { padding: 14px 16px; color: #cbd5d9; }
    #pad { touch-action: none; background: #1f2a2e; border-top: 1px solid #334248; border-bottom: 1px solid #334248; display: grid; place-items: center; user-select: none; }
    #pad.active { background: #26363a; }
    .hint { max-width: 30rem; text-align: center; line-height: 1.45; }
    button { appearance: none; border: 0; border-radius: 8px; background: #f2c14e; color: #171717; padding: 12px 16px; font-weight: 700; font-size: 16px; }
  </style>
</head>
<body>
  <main>
    <header>Track B Mac Relay</header>
    <section id="pad"><div class="hint">Drag here to move the Mac pointer. Tap for click. Two-finger drag scrolls.</div></section>
    <footer><button id="click">Click</button></footer>
  </main>
  <script>
    const pad = document.getElementById("pad");
    const click = document.getElementById("click");
    const active = new Map();
    let lastCentroid = null;

    function post(command) {
      navigator.sendBeacon("/event", command) || fetch("/event", { method: "POST", body: command, keepalive: true });
    }

    function centroid() {
      let x = 0, y = 0;
      for (const p of active.values()) { x += p.x; y += p.y; }
      return { x: x / active.size, y: y / active.size };
    }

    pad.addEventListener("pointerdown", (event) => {
      pad.setPointerCapture(event.pointerId);
      active.set(event.pointerId, { x: event.clientX, y: event.clientY });
      lastCentroid = centroid();
      pad.classList.add("active");
    });

    pad.addEventListener("pointermove", (event) => {
      if (!active.has(event.pointerId)) return;
      active.set(event.pointerId, { x: event.clientX, y: event.clientY });
      const now = centroid();
      if (lastCentroid) {
        const dx = (now.x - lastCentroid.x) * 1.35;
        const dy = (now.y - lastCentroid.y) * 1.35;
        if (active.size >= 2) post("scroll " + Math.round(-dx) + " " + Math.round(-dy));
        else post("move " + dx.toFixed(2) + " " + dy.toFixed(2));
      }
      lastCentroid = now;
    });

    function end(event) {
      active.delete(event.pointerId);
      lastCentroid = active.size ? centroid() : null;
      if (!active.size) pad.classList.remove("active");
    }

    pad.addEventListener("pointerup", end);
    pad.addEventListener("pointercancel", end);
    pad.addEventListener("click", () => post("click"));
    click.addEventListener("click", () => post("click"));
  </script>
</body>
</html>`;

const server = http.createServer((req, res) => {
  if (req.method === "GET" && req.url === "/health") {
    res.writeHead(200, { "content-type": "application/json" });
    res.end(JSON.stringify({ ok: true, acceptedCommands }));
    return;
  }

  if (req.method === "GET" && req.url === "/") {
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    res.end(page);
    return;
  }

  if (req.method === "POST" && req.url === "/event") {
    let body = "";
    req.setEncoding("utf8");
    req.on("data", (chunk) => { body += chunk; });
    req.on("end", () => {
      const command = body.trim();
      if (/^(move -?\d+(\.\d+)? -?\d+(\.\d+)?|scroll -?\d+ -?\d+|click)$/.test(command)) {
        sendCommand(command);
      } else {
        console.warn(`rejected event: ${command}`);
      }
      res.writeHead(204);
      res.end();
    });
    return;
  }

  res.writeHead(404);
  res.end("not found");
});

server.listen(port, "0.0.0.0", () => {
  console.log("Track B Mac relay running.");
  for (const address of localAddresses()) {
    console.log(`Open on iPhone: http://${address}:${port}/`);
  }
});
