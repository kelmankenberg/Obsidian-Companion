"use strict";

const { Plugin, TFile, Notice } = require("obsidian");
const crypto = require("crypto");
const fs = require("fs");
const net = require("net");
const path = require("path");

const MAX_NOTE_BYTES = 32 * 1024;
const MAX_MESSAGE_BYTES = 256 * 1024;
const MAX_CONNECTIONS = 8;
const SKIP_DIRS = new Set([".obsidian", ".trash", ".git", ".stversions", "node_modules"]);

class BridgeError extends Error {}

function revision(text) {
  return crypto.createHash("sha256").update(text, "utf8").digest("hex");
}

function checkedText(value) {
  if (typeof value !== "string" || Buffer.byteLength(value, "utf8") > MAX_NOTE_BYTES)
    throw new BridgeError("The to-do note must be UTF-8 text no larger than 32 KiB.");
  return value;
}

function checkedFile(vault, relative) {
  if (typeof relative !== "string" || !relative || relative.length > 4096
      || relative.includes("\0") || relative.includes("\\")
      || relative.startsWith("/") || relative.split("/").some(
        part => !part || part === "." || part === ".." || SKIP_DIRS.has(part)))
    throw new BridgeError("Choose a Markdown note inside the vault.");
  const file = vault.getAbstractFileByPath(relative);
  if (!(file instanceof TFile) || file.extension.toLowerCase() !== "md")
    throw new BridgeError("The configured to-do note no longer exists.");
  const base = fs.realpathSync(vault.adapter.getBasePath());
  const resolved = fs.realpathSync(path.join(base, relative));
  if (path.relative(base, resolved) !== relative)
    throw new BridgeError("The to-do note must not use a symbolic link.");
  return file;
}

function ensureEditorsSynced(workspace, file, current) {
  const normalize = value => value.replace(/\r\n/g, "\n");
  for (const leaf of workspace.getLeavesOfType("markdown")) {
    const view = leaf.view;
    if (view.file && view.file.path === file.path && view.editor
        && normalize(view.editor.getValue()) !== normalize(current))
      throw new BridgeError("The note has unsaved changes in Obsidian. Wait for them to save, then reload.");
  }
}

async function ensureNoteSize(vault, file) {
  const metadata = await vault.adapter.stat(file.path);
  if (!metadata || metadata.type !== "file")
    throw new BridgeError("The configured to-do note no longer exists.");
  if (!Number.isSafeInteger(metadata.size) || metadata.size < 0 || metadata.size > MAX_NOTE_BYTES)
    throw new BridgeError("The to-do note must be UTF-8 text no larger than 32 KiB.");
}

async function handleRequest(app, request) {
  if (!request || typeof request !== "object" || Array.isArray(request))
    throw new BridgeError("Invalid bridge request.");
  const vault = app.vault;
  const file = checkedFile(vault, request.path);
  await ensureNoteSize(vault, file);
  if (request.action === "read") {
    const text = checkedText(await vault.read(file));
    ensureEditorsSynced(app.workspace, file, text);
    return { ok: true, text, revision: revision(text) };
  }
  if (request.action === "save") {
    if (typeof request.revision !== "string" || !/^[0-9a-f]{64}$/.test(request.revision))
      throw new BridgeError("Invalid to-do revision. Reload the note.");
    const text = checkedText(request.text);
    const saved = await vault.process(file, current => {
      checkedText(current);
      ensureEditorsSynced(app.workspace, file, current);
      if (revision(current) !== request.revision)
        throw new BridgeError("The to-do note changed outside Companion. Copy your draft, then reload it.");
      return text;
    });
    return { ok: true, revision: revision(saved) };
  }
  throw new BridgeError("Unknown bridge action.");
}

function socketPath(vaultPath) {
  const runtime = process.env.XDG_RUNTIME_DIR;
  if (!runtime || !path.isAbsolute(runtime))
    throw new BridgeError("XDG_RUNTIME_DIR is unavailable.");
  const runtimeStat = fs.lstatSync(runtime);
  if (!runtimeStat.isDirectory() || runtimeStat.uid !== process.getuid()
      || (runtimeStat.mode & 0o077) !== 0)
    throw new BridgeError("XDG_RUNTIME_DIR must be a private directory owned by this user.");
  const directory = path.join(runtime, "obsidian-companion");
  fs.mkdirSync(directory, { mode: 0o700, recursive: true });
  const dirStat = fs.lstatSync(directory);
  if (!dirStat.isDirectory() || dirStat.uid !== process.getuid() || (dirStat.mode & 0o077) !== 0)
    throw new BridgeError("The Companion bridge directory must be private and owned by this user.");
  const name = crypto.createHash("sha256").update(fs.realpathSync(vaultPath)).digest("hex").slice(0, 24);
  const result = path.join(directory, name + ".sock");
  if (Buffer.byteLength(result) >= 104)
    throw new BridgeError("The Companion bridge socket path is too long.");
  return result;
}

async function clearStaleSocket(socket) {
  let metadata;
  try {
    metadata = fs.lstatSync(socket);
  } catch (error) {
    if (error.code === "ENOENT") return;
    throw error;
  }
  if (!metadata.isSocket() || metadata.uid !== process.getuid())
    throw new BridgeError("The Companion bridge socket path is already in use.");
  const active = await new Promise((resolve, reject) => {
    const probe = net.createConnection(socket);
    probe.setTimeout(1000);
    probe.once("connect", () => { probe.destroy(); resolve(true); });
    probe.once("timeout", () => { probe.destroy(); reject(new BridgeError("The Companion bridge is not responding.")); });
    probe.once("error", error => {
      if (error.code === "ECONNREFUSED" || error.code === "ENOENT") resolve(false);
      else reject(error);
    });
  });
  if (active) throw new BridgeError("A Companion bridge is already running for this vault.");
  try {
    const current = fs.lstatSync(socket);
    if (current.dev !== metadata.dev || current.ino !== metadata.ino)
      throw new BridgeError("The Companion bridge socket changed during startup.");
    fs.unlinkSync(socket);
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
}

module.exports = class CompanionBridge extends Plugin {
  async onload() {
    try {
      if (typeof this.app.vault.adapter.getBasePath !== "function")
        throw new BridgeError("Companion Bridge requires a local desktop vault.");
      this.socket = socketPath(this.app.vault.adapter.getBasePath());
      await clearStaleSocket(this.socket);
      this.connections = new Set();
      this.server = net.createServer(client => this.accept(client));
      await new Promise((resolve, reject) => {
        this.server.once("error", reject);
        this.server.listen(this.socket, () => {
          this.server.removeListener("error", reject);
          resolve();
        });
      });
      fs.chmodSync(this.socket, 0o600);
      this.server.on("error", error => {
        console.error("Obsidian Companion Bridge server error:", error.message);
        new Notice("Obsidian Companion Bridge encountered a server error.");
      });
    } catch (error) {
      if (this.server) this.server.close();
      console.error("Obsidian Companion Bridge could not start:", error.message);
      new Notice("Obsidian Companion Bridge could not start: " + error.message);
      throw error;
    }
  }

  accept(client) {
    if (this.connections.size >= MAX_CONNECTIONS) {
      client.end(JSON.stringify({ ok: false, error: "The Companion bridge is busy." }) + "\n");
      return;
    }
    this.connections.add(client);
    client.setTimeout(5000, () => client.destroy());
    client.on("close", () => this.connections.delete(client));
    client.on("error", error => console.error("Obsidian Companion Bridge connection error:", error.message));
    let data = Buffer.alloc(0);
    let handled = false;
    client.on("data", chunk => {
      if (handled) return;
      data = Buffer.concat([data, chunk]);
      if (data.length > MAX_MESSAGE_BYTES) {
        handled = true;
        client.end(JSON.stringify({ ok: false, error: "The bridge request is too large." }) + "\n");
        return;
      }
      const end = data.indexOf(10);
      if (end < 0) return;
      handled = true;
      let request;
      try {
        request = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(data.subarray(0, end)));
      } catch (error) {
        client.end(JSON.stringify({ ok: false, error: "Invalid bridge request." }) + "\n");
        return;
      }
      handleRequest(this.app, request).then(response => {
        client.end(JSON.stringify(response) + "\n");
      }).catch(error => {
        if (!(error instanceof BridgeError))
          console.error("Obsidian Companion Bridge request failed:", error.message);
        client.end(JSON.stringify({
          ok: false,
          error: error instanceof BridgeError ? error.message : "Obsidian could not complete the request."
        }) + "\n");
      });
    });
  }

  onunload() {
    if (this.connections) for (const client of this.connections) client.destroy();
    if (this.server) this.server.close();
  }
};
