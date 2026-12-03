"use strict";

const fs = require("fs");
const path = require("path");
const Module = require("module");
const root = process.argv[2];
const bridgeFile = process.argv[3];

class TFile {
  constructor(relative) { this.path = relative; this.extension = path.extname(relative).slice(1); }
}
class Plugin {
  constructor(app) { this.app = app; }
}
class Notice {
  constructor(message) { console.error(message); }
}

const originalLoad = Module._load;
Module._load = function(request, parent, isMain) {
  if (request === "obsidian") return { Plugin, TFile, Notice };
  return originalLoad.call(this, request, parent, isMain);
};
const Bridge = require(bridgeFile);
let editorText = null;
let editorPath = "";
const vault = {
  adapter: {
    getBasePath: () => root,
    async stat(relative) {
      const metadata = fs.statSync(path.join(root, relative));
      return { type: metadata.isFile() ? "file" : "folder", size: metadata.size };
    }
  },
  getAbstractFileByPath(relative) {
    try { return fs.statSync(path.join(root, relative)).isFile() ? new TFile(relative) : null; }
    catch (error) { if (error.code === "ENOENT") return null; throw error; }
  },
  async read(file) {
    if (process.env.BRIDGE_TEST_FORBID_NOTE_READ) throw new Error("Unexpected note read");
    return fs.readFileSync(path.join(root, file.path), "utf8");
  },
  async process(file, fn) {
    if (process.env.BRIDGE_TEST_FORBID_NOTE_READ) throw new Error("Unexpected note process");
    const target = path.join(root, file.path);
    if (process.env.BRIDGE_TEST_UNSAVED_EDITOR) {
      editorPath = file.path;
      editorText = process.env.BRIDGE_TEST_UNSAVED_EDITOR;
    }
    if (process.env.BRIDGE_TEST_CONCURRENT_EDIT)
      fs.writeFileSync(target, process.env.BRIDGE_TEST_CONCURRENT_EDIT, "utf8");
    const result = fn(fs.readFileSync(target, "utf8"));
    fs.writeFileSync(target, result, "utf8");
    return result;
  }
};
const workspace = {
  getLeavesOfType: () => editorText === null ? [] : [{
    view: { file: { path: editorPath }, editor: { getValue: () => editorText } }
  }]
};
const bridge = new Bridge({ vault, workspace });
bridge.onload().then(() => {
  process.stdout.write("READY\n");
}).catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
process.on("SIGTERM", () => { bridge.onunload(); process.exit(0); });
