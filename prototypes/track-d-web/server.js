const http = require("http");
const os = require("os");
const path = require("path");
const fs = require("fs");

const PORT = Number(process.env.PORT || 9000);
const clients = new Set();

function localAddresses() {
  const nets = os.networkInterfaces();
  const addresses = [];
  for (const infos of Object.values(nets)) {
    for (const info of infos || []) {
      if (info.family === "IPv4" && !info.internal) addresses.push(info.address);
    }
  }
  return addresses;
}

function send(res, status, body, type = "text/plain; charset=utf-8") {
  res.writeHead(status, {
    "Content-Type": type,
    "Cache-Control": "no-store",
    "Access-Control-Allow-Origin": "*",
  });
  res.end(body);
}

function serveFile(res, file, type) {
  fs.readFile(path.join(__dirname, "public", file), (err, data) => {
    if (err) return send(res, 404, "Not found");
    send(res, 200, data, type);
  });
}

function broadcast(packet) {
  const line = `data: ${JSON.stringify(packet)}\n\n`;
  for (const client of clients) client.write(line);
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);

  if (req.method === "OPTIONS") {
    res.writeHead(204, {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type",
    });
    return res.end();
  }

  if (req.method === "GET" && (url.pathname === "/" || url.pathname === "/ipad")) {
    return serveFile(res, "ipad.html", "text/html; charset=utf-8");
  }

  if (req.method === "GET" && url.pathname === "/iphone") {
    return serveFile(res, "iphone.html", "text/html; charset=utf-8");
  }

  if (req.method === "GET" && url.pathname === "/events") {
    res.writeHead(200, {
      "Content-Type": "text/event-stream; charset=utf-8",
      "Cache-Control": "no-store",
      "Connection": "keep-alive",
      "Access-Control-Allow-Origin": "*",
    });
    res.write("retry: 1000\n\n");
    clients.add(res);
    req.on("close", () => clients.delete(res));
    return;
  }

  if (req.method === "POST" && url.pathname === "/event") {
    let body = "";
    req.on("data", chunk => {
      body += chunk;
      if (body.length > 4096) req.destroy();
    });
    req.on("end", () => {
      try {
        const packet = JSON.parse(body || "{}");
        if (typeof packet.type !== "string") throw new Error("missing type");
        packet.t = Date.now();
        broadcast(packet);
        send(res, 204, "");
      } catch (err) {
        send(res, 400, `Bad packet: ${err.message}`);
      }
    });
    return;
  }

  send(res, 404, "Not found");
});

server.listen(PORT, "0.0.0.0", () => {
  const addresses = localAddresses();
  console.log(`Track D server listening on port ${PORT}`);
  for (const address of addresses) {
    console.log(`iPad editor:    http://${address}:${PORT}/ipad`);
    console.log(`iPhone pad:     http://${address}:${PORT}/iphone`);
  }
  if (!addresses.length) {
    console.log(`Local editor:   http://localhost:${PORT}/ipad`);
    console.log(`Local pad:      http://localhost:${PORT}/iphone`);
  }
});
