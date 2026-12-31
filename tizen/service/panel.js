// WebSocket transport adapted from AeroTizen 3.9.0 createArtMode.ts (MIT, see LICENSE.aerotizen).
// The Frame LS03HE sends panel updates even when direct Art queries time out.
const LOOPBACK_HOST = "127.0.0.1", SAMSUNG_API_PORT = 8001;
const MAX_MESSAGE_BYTES = 131072;
const RECONNECT_DELAY_MS = 4e3;
const REPLY_TIMEOUT_MS = 2e3;
const WEBSOCKET_MASK_BYTES = 4;
const HANDSHAKE_NONCE_BYTES = 16;
const WEBSOCKET_ACCEPT_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
const WEBSOCKET_VERSION = "13";
const PANEL_CHANNEL_PATH = "/api/v2/channels/com.samsung.tv.mobilebff?name=V2F0Y2ggVG9uaWdodA==";
const SWITCHING_PROTOCOLS_STATUS = 101;
const FIN_BIT = 128;
const MASK_BIT = 128;
const RESERVED_BITS = 112;
const OPCODE_BITS = 15;
const LENGTH_BITS = 127;
const SHORT_LENGTH_MARKER = 126;
const LONG_LENGTH_MARKER = 127;
const MAX_OUTBOUND_PAYLOAD_BYTES = 65535;
const MAX_CONTROL_PAYLOAD_BYTES = 125;
const BASE_HEADER_BYTES = 2;
const SHORT_LENGTH_BYTES = 2;
const LONG_LENGTH_BYTES = 8;
const UINT32_BYTES = 4;
const SHORT_HEADER_BYTES = BASE_HEADER_BYTES + SHORT_LENGTH_BYTES;
const LONG_HEADER_BYTES = BASE_HEADER_BYTES + LONG_LENGTH_BYTES;
const MAX_FRAME_HEADER_BYTES = LONG_HEADER_BYTES + WEBSOCKET_MASK_BYTES;
const OPCODES = { continuation: 0, text: 1, close: 8, ping: 9, pong: 10 };
module.exports = function subscribe(change) {
  const http = require("http"), crypto = require("crypto");
  let running = true, active = null, retryTimer;
  const bytes = (text) => Buffer.from(text);
  const allocate = (size) => Buffer.alloc(size);
  function dispose(connection) {
    const conn = connection;
    if (!conn) {
      return;
    }
    clearTimeout(conn.timer);
    conn.failed = true;
    if (conn.socket) {
      conn.socket.destroy();
    }
    if (conn.request) {
      if (typeof conn.request.destroy === "function") {
        conn.request.destroy();
      } else if (typeof conn.request.abort === "function") {
        conn.request.abort();
      }
    }
  }
  function lost(conn, reason) {
    if (active !== conn || conn.failed) {
      return;
    }
    active = null;
    dispose(conn);
    change(null);
    if (running) {
      retryTimer = setTimeout(connect, RECONNECT_DELAY_MS);
    }
  }
  function sendFrame(conn, opcode, payload) {
    if (!running || active !== conn || conn.failed || !conn.socket) {
      return false;
    }
    try {
      if (payload.length > MAX_OUTBOUND_PAYLOAD_BYTES) {
        throw new Error("outbound frame too large");
      }
      const extra = payload.length < SHORT_LENGTH_MARKER ? 0 : SHORT_LENGTH_BYTES;
      const frame = allocate(BASE_HEADER_BYTES + extra + WEBSOCKET_MASK_BYTES + payload.length);
      frame[0] = FIN_BIT | opcode;
      frame[1] = MASK_BIT | (extra ? SHORT_LENGTH_MARKER : payload.length);
      if (extra) {
        frame.writeUInt16BE(payload.length, BASE_HEADER_BYTES);
      }
      const maskAt = BASE_HEADER_BYTES + extra;
      if (!crypto) {
        throw new Error("crypto module unavailable");
      }
      const mask = crypto.randomBytes(WEBSOCKET_MASK_BYTES);
      mask.copy(frame, maskAt);
      for (let i = 0; i < payload.length; i += 1) {
        frame[maskAt + WEBSOCKET_MASK_BYTES + i] = payload[i] ^ mask[i % WEBSOCKET_MASK_BYTES];
      }
      conn.socket.write(frame);
      return true;
    } catch (e) {
      lost(conn, "write failed");
      return false;
    }
  }
  function message(conn, payload) {
    try {
      const msg = JSON.parse(payload.toString("utf8"));
      const event = "/sec/tv/appdata/mobilebff";
      if (!conn.ready && (msg.event === "ms.channel.connect" || msg.event === "ms.channel.ready")) {
        conn.ready = true;
        clearTimeout(conn.timer);
        const requestData = JSON.stringify({
          id: "request.vconf.info.string",
          version: "0.2",
          seqId: "1",
          params: { key: "memory/ave/powerconsumption" }
        });
        sendFrame(conn, OPCODES.text, bytes(JSON.stringify({ method: "ms.channel.emit", params: { event, to: "host", data: requestData } })));
      }
      if (msg.event === "go_to_standby") return change(null);
      if (msg.event !== event) return;
      const data = typeof msg.data === "string" ? JSON.parse(msg.data) : msg.data;
      if (data.id !== "request.vconf.info.string" || String(data.seqId) !== "0") return;
      const reply = data.response.response;
      if (reply.key !== "memory/ave/powerconsumption") return;
      change(String(JSON.parse(reply.value).PMODE));
    } catch (_) {
      change(null);
    }
  }
  function receive(connection, chunk) {
    const conn = connection;
    if (!running || active !== conn || conn.failed) {
      return;
    }
    if (conn.input.length + chunk.length > MAX_MESSAGE_BYTES + MAX_FRAME_HEADER_BYTES) {
      lost(conn, "input limit");
      return;
    }
    conn.input = Buffer.concat([conn.input, chunk]);
    while (conn.input.length >= BASE_HEADER_BYTES) {
      const input = conn.input;
      const fin = (input[0] & FIN_BIT) !== 0;
      const opcode = input[0] & OPCODE_BITS;
      let length = input[1] & LENGTH_BITS;
      let offset = BASE_HEADER_BYTES;
      if (input[0] & RESERVED_BITS || input[1] & MASK_BIT) {
        lost(conn, "invalid frame flags");
        return;
      }
      if (length === SHORT_LENGTH_MARKER) {
        if (input.length < SHORT_HEADER_BYTES) {
          return;
        }
        length = input.readUInt16BE(BASE_HEADER_BYTES);
        offset = SHORT_HEADER_BYTES;
      } else if (length === LONG_LENGTH_MARKER) {
        if (input.length < LONG_HEADER_BYTES) {
          return;
        }
        if (input.readUInt32BE(BASE_HEADER_BYTES) !== 0) {
          lost(conn, "frame limit");
          return;
        }
        length = input.readUInt32BE(BASE_HEADER_BYTES + UINT32_BYTES);
        offset = LONG_HEADER_BYTES;
      }
      if (length > MAX_MESSAGE_BYTES) {
        lost(conn, "frame limit");
        return;
      }
      if (opcode >= OPCODES.close && (!fin || length > MAX_CONTROL_PAYLOAD_BYTES)) {
        lost(conn, "invalid control frame");
        return;
      }
      if (input.length < offset + length) {
        return;
      }
      const payload = input.slice(offset, offset + length);
      conn.input = input.slice(offset + length);
      if (opcode === OPCODES.close) {
        lost(conn, "peer closed");
        return;
      }
      if (opcode === OPCODES.ping) {
        if (!sendFrame(conn, OPCODES.pong, payload)) {
          return;
        }
      } else if (opcode === OPCODES.pong) {
        continue;
      } else if (opcode === OPCODES.text) {
        if (conn.fragments) {
          lost(conn, "overlapping text frames");
          return;
        }
        if (fin) {
          message(conn, payload);
        } else {
          conn.fragments = [payload];
          conn.fragmentSize = payload.length;
        }
      } else if (opcode === OPCODES.continuation) {
        if (!conn.fragments) {
          lost(conn, "unexpected continuation");
          return;
        }
        conn.fragmentSize += payload.length;
        if (conn.fragmentSize > MAX_MESSAGE_BYTES) {
          lost(conn, "message limit");
          return;
        }
        conn.fragments.push(payload);
        if (fin) {
          const full = Buffer.concat(conn.fragments, conn.fragmentSize);
          conn.fragments = null;
          conn.fragmentSize = 0;
          message(conn, full);
        }
      } else {
        lost(conn, "unsupported opcode");
        return;
      }
      if (active !== conn || conn.failed) {
        return;
      }
    }
  }
  function connect() {
    if (!running || active || !http || !crypto) {
      return;
    }
    const conn = {
      failed: false,
      ready: false,
      socket: null,
      request: null,
      input: allocate(0),
      fragments: null,
      fragmentSize: 0,
      timer: void 0
    };
    active = conn;
    try {
      const key = crypto.randomBytes(HANDSHAKE_NONCE_BYTES).toString("base64");
      const accept = crypto.createHash("sha1").update(key + WEBSOCKET_ACCEPT_GUID).digest("base64");
      conn.request = http.request({
        host: LOOPBACK_HOST,
        port: SAMSUNG_API_PORT,
        method: "GET",
        path: PANEL_CHANNEL_PATH,
        headers: {
          Connection: "Upgrade",
          Upgrade: "websocket",
          "Sec-WebSocket-Version": WEBSOCKET_VERSION,
          "Sec-WebSocket-Key": key
        }
      });
      conn.request.on("upgrade", function(res, socket, head) {
        if (!running || active !== conn || conn.failed) {
          socket.destroy();
          return;
        }
        conn.socket = socket;
        if (res.statusCode !== SWITCHING_PROTOCOLS_STATUS || String(res.headers.upgrade || "").toLowerCase() !== "websocket" || !/(^|,)\s*upgrade\s*(,|$)/i.test(String(res.headers.connection || "")) || res.headers["sec-websocket-accept"] !== accept) {
          lost(conn, "invalid upgrade");
          return;
        }
        socket.on("data", function(chunk) {
          receive(conn, chunk);
        });
        socket.on("error", function() {
          lost(conn, "socket error");
        });
        socket.on("end", function() {
          lost(conn, "socket ended");
        });
        socket.on("close", function() {
          lost(conn, "socket closed");
        });
        if (head && head.length) {
          receive(conn, head);
        }
      });
      conn.request.on("response", function(res) {
        if (typeof res.resume === "function") {
          res.resume();
        }
        lost(conn, "HTTP response without upgrade");
      });
      conn.request.on("error", function() {
        lost(conn, "request error");
      });
      conn.timer = setTimeout(function() {
        lost(conn, "channel timeout");
      }, REPLY_TIMEOUT_MS);
      conn.request.end();
    } catch (e) {
      lost(conn, "connect failed");
    }
  }
  connect();
  return () => {
    running = false;
    clearTimeout(retryTimer);
    dispose(active);
    active = null;
  };
};
