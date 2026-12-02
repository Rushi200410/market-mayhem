// Market Mayhem relay.
//
// One Durable Object per room. The HOST phone connects with ?role=host and
// every PLAYER phone connects with ?role=player. The relay forwards text
// messages and nothing else, so the host phone stays the only place where
// game rules, hidden cards and the deck exist.
//
// Wire format
//   player -> relay : any text message (the normal game protocol)
//   relay  -> host  : {"r":"msg","c":"<player>","d":"<that text>"}
//                     {"r":"open","c":"<player>"}   a player connected
//                     {"r":"close","c":"<player>"}  a player left
//                     {"r":"hosted"}                your room is ready
//   host   -> relay : {"r":"msg","c":"<player>","d":"<text>"}  send to one player
//                     {"r":"kick","c":"<player>"}              disconnect one player
//   relay  -> player: the host's text, unchanged
//   Errors before a room is usable are sent as {"t":"error","message":"..."}
//   (for players) or {"r":"error","message":"..."} (for the host), then closed.
//
// Uses the WebSocket Hibernation API so an idle room costs (almost) nothing
// on the free plan.

import { DurableObject } from "cloudflare:workers";

export const MAX_PLAYERS = 8;
export const MAX_MESSAGE = 64 * 1024;
const CODE = /^[A-Za-z0-9]{4,12}$/;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const match = url.pathname.match(/^\/room\/([^/]+)$/);
    if (!match) {
      return new Response("Market Mayhem relay is running.", {
        headers: { "content-type": "text/plain" },
      });
    }
    if (!CODE.test(match[1])) {
      return new Response("Bad room code.", { status: 400 });
    }
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Expected a WebSocket connection.", { status: 426 });
    }
    const code = match[1].toUpperCase();
    const room = env.ROOMS.get(env.ROOMS.idFromName(code));
    return room.fetch(request);
  },
};

function refuse(role, message) {
  const pair = new WebSocketPair();
  const [client, server] = Object.values(pair);
  server.accept();
  server.send(
    JSON.stringify(role === "host" ? { r: "error", message } : { t: "error", message }),
  );
  server.close(1008, message.slice(0, 100));
  return new Response(null, { status: 101, webSocket: client });
}

export class Room extends DurableObject {
  async fetch(request) {
    const role = new URL(request.url).searchParams.get("role");
    if (role !== "host" && role !== "player") {
      return new Response("Bad role.", { status: 400 });
    }

    const host = this.ctx.getWebSockets("host")[0];
    if (role === "host") {
      if (host) return refuse("host", "That room code is already in use.");
    } else {
      if (!host) return refuse("player", "No game found with that code.");
      if (this.ctx.getWebSockets("player").length >= MAX_PLAYERS) {
        return refuse("player", "The room is full.");
      }
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);

    if (role === "host") {
      this.ctx.acceptWebSocket(server, ["host"]);
      server.send(JSON.stringify({ r: "hosted" }));
    } else {
      const id = crypto.randomUUID().slice(0, 8);
      this.ctx.acceptWebSocket(server, ["player", "p:" + id]);
      server.serializeAttachment({ id });
      host.send(JSON.stringify({ r: "open", c: id }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, message) {
    if (typeof message !== "string" || message.length > MAX_MESSAGE) {
      ws.close(1009, "Message too large");
      return;
    }
    const isHost = this.ctx.getTags(ws).includes("host");

    if (isHost) {
      let envelope;
      try {
        envelope = JSON.parse(message);
      } catch {
        return;
      }
      if (!envelope || typeof envelope.c !== "string") return;
      const target = this.ctx.getWebSockets("p:" + envelope.c)[0];
      if (!target) return;
      if (envelope.r === "msg" && typeof envelope.d === "string") {
        try {
          target.send(envelope.d);
        } catch {}
      } else if (envelope.r === "kick") {
        try {
          target.close(1000, "Removed by host");
        } catch {}
      }
      return;
    }

    // A player's message: wrap it and hand it to the host.
    const attachment = ws.deserializeAttachment();
    const host = this.ctx.getWebSockets("host")[0];
    if (!attachment || !host) return;
    try {
      host.send(JSON.stringify({ r: "msg", c: attachment.id, d: message }));
    } catch {}
  }

  async webSocketClose(ws) {
    this.#left(ws);
  }

  async webSocketError(ws) {
    this.#left(ws);
  }

  #left(ws) {
    const tags = this.ctx.getTags(ws);
    if (tags.includes("host")) {
      // The host is gone, so the room is over: disconnect every player.
      for (const p of this.ctx.getWebSockets("player")) {
        try {
          p.close(1001, "The host left");
        } catch {}
      }
      return;
    }
    const attachment = ws.deserializeAttachment();
    const host = this.ctx.getWebSockets("host")[0];
    if (attachment && host) {
      try {
        host.send(JSON.stringify({ r: "close", c: attachment.id }));
      } catch {}
    }
  }
}
