import { loadEnvConfig } from "@next/env";
import { createServer } from "node:http";
import next from "next";
import { Server } from "socket.io";
import { keyMatches } from "./src/lib/demo-http";
import { setSocketServer } from "./src/lib/demo-socket";
import { prewarmAlerts } from "./src/modules/ai";
import { getScenarios, getState } from "./src/modules/scenario";

async function main(): Promise<void> {
  const dev = process.env.NODE_ENV !== "production";
  loadEnvConfig(process.cwd(), dev);
  const port = Number(process.env.PORT ?? 3000);
  const hostname = "127.0.0.1";
  const app = next({ dev, hostname, port });
  const handle = app.getRequestHandler();
  await app.prepare();

  const http = createServer((request, response) => {
    const url = new URL(request.url ?? "/", "http://localhost");
    if (url.pathname === "/control.html" || url.pathname === "/dispatch.html") {
      response.setHeader("Referrer-Policy", "no-referrer");
      response.setHeader("Cache-Control", "no-store");
      if (!keyMatches(process.env.CONTROL_TOKEN, url.searchParams.get("token"))) {
        response.writeHead(401, { "Content-Type": "text/plain; charset=utf-8" });
        response.end("제어 토큰을 확인하세요.");
        return;
      }
    }
    void handle(request, response).catch(() => {
      console.error("[server] 요청 처리 실패");
      if (!response.headersSent) response.statusCode = 500;
      response.end();
    });
  });

  const io = new Server(http, { cors: { origin: "*" } });
  setSocketServer(io);
  io.on("connection", (socket) => {
    if (keyMatches(process.env.CONTROL_TOKEN, socket.handshake.auth?.controlToken)) {
      void socket.join("control");
    }
    socket.emit("scenario:update", getState());
  });

  http.listen(port, hostname, () => {
    console.log(`[server] http://localhost:${port}`);
    void prewarmAlerts(getScenarios()).catch(() => console.error("[ai] 사전 생성 실패"));
  });
}

void main().catch((error: unknown) => {
  console.error("[server] 시작 실패", error);
  process.exitCode = 1;
});
