import type { Server } from "socket.io";

const globals = globalThis as typeof globalThis & { __sowhere_io?: Server };

export function getSocketServer(): Server | undefined {
  return globals.__sowhere_io;
}

export function setSocketServer(server: Server): void {
  globals.__sowhere_io = server;
}
