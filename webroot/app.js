"use strict";
const el = id => document.getElementById(id);
const enc = new TextEncoder();
const dec = new TextDecoder("utf-8", {fatal: true, ignoreBOM: true});
const inputs = {};
let serial = 0, baseHash, draft, fields, busy = false;
const message = text => { el("message").textContent = text; };
function exec(...args) {
  // Only protocol words, hashes, decimal lengths, upload IDs and Base64 cross the shell boundary.
  if (args.some(a => !/^[a-zA-Z0-9./+=]+$/.test(a))) throw Error("无效的桥接参数");
  const script = " sh /data/adb/modules/frp/webui.sh " + args.join(" ");
  const command = "if [ -x /data/adb/ksu/bin/busybox ]; then ASH_STANDALONE=1 /data/adb/ksu/bin/busybox" + script +
    "; elif [ -x /data/adb/ap/bin/busybox ]; then ASH_STANDALONE=1 /data/adb/ap/bin/busybox" + script +
    "; else echo BusyBox-unavailable >&2; false; fi";
  return new Promise((resolve, reject) => {
    const key = "frp_callback_" + (++serial);
    window[key] = (errno, stdout, stderr) => {
      delete window[key];
      Number(errno) === 0 ? resolve(stdout || "") : reject(Error(stderr || "桥接命令失败：" + errno));
    };
    try { window.ksu.exec(command, "{}", key); }
    catch (e) { delete window[key]; reject(e); }
  });
}
function from64(s) { return Uint8Array.from(atob(s), c => c.charCodeAt(0)); }
async function digest(bytes) {
  const d = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(d), n => n.toString(16).padStart(2, "0")).join("");
}
for (const key of [...serverKeys, ...proxyKeys]) {
  const secret = key === "auth.token" || key === "secretKey";
  const parent = el(serverKeys.includes(key) ? "server" : "proxy");
  const label = document.createElement("label"), input = document.createElement("input");
  label.htmlFor = input.id = key;
  label.textContent = key;
  input.type = secret ? "password" : ports.has(key) ? "number" : "text";
  input.autocomplete = "off"; input.spellcheck = false;
  if (key === "localIP") input.placeholder = "127.0.0.1";
  if (ports.has(key)) { input.min = 1; input.max = 65535; }
  inputs[key] = input;
  const row = document.createElement("div");
  row.className = "secret"; row.append(input);
  if (secret) {
    const toggle = document.createElement("button");
    toggle.textContent = "显示"; toggle.setAttribute("aria-label", "显示 " + key);
    toggle.onclick = () => {
      input.type = input.type === "password" ? "text" : "password";
      toggle.textContent = input.type === "password" ? "显示" : "隐藏";
      toggle.setAttribute("aria-label", toggle.textContent + " " + key);
    };
    row.append(toggle);
  }
  parent.append(label, row);
}
function draw() {
  const raw = el("mode").value === "raw";
  el("form").hidden = raw; el("rawPanel").hidden = !raw;
  fields = null;
  if (raw) el("raw").value = draft;
  else {
    try {
      fields = locateFields(draft);
      for (const [key, f] of Object.entries(fields)) inputs[key].value = f.value;
    } catch (e) { message(e.message + "。可切换到原始 TOML。"); }
  }
  controls();
}
function controls() {
  el("save").disabled = busy || !baseHash || (el("mode").value === "form" && !fields);
  el("mode").disabled = el("raw").disabled = busy || !baseHash;
  for (const field of el("form").querySelectorAll("fieldset")) field.disabled = busy || !fields;
  el("refresh").disabled = el("restart").disabled = busy || !window.ksu;
}
function formText() {
  return replaceFields(draft, fields, Object.fromEntries(Object.entries(inputs).map(([k,v]) => [k,v.value])));
}
el("mode").onchange = () => {
  message("");
  try {
    if (el("mode").value === "form") draft = el("raw").value;
    else if (fields) draft = formText();
    draw();
  } catch (e) { el("mode").value = "form"; message(e.message); }
};
async function save() {
  const content = el("mode").value === "raw" ? el("raw").value : formText();
  const bytes = enc.encode(content), hash = await digest(bytes);
  const id = (await exec("begin")).trim();
  let backup;
  try {
    for (let i=0; i<bytes.length; i+=12288) {
      await exec("append", id, btoa(String.fromCharCode(...bytes.subarray(i,i+12288))));
    }
    backup = (await exec("commit", id, baseHash, String(bytes.length), hash)).trim();
  } catch (e) { await exec("cancel", id).catch(() => {}); throw e; }
  const actual = from64(await exec("read"));
  if (actual.length !== bytes.length || await digest(actual) !== hash) throw Error("页面回读校验失败");
  draft = content; baseHash = hash; draw();
  message("保存成功，已校验 " + bytes.length + " 字节。备份：" + backup);
}
async function status() {
  const [first, ...rest] = (await exec("status")).split("\n");
  const ids = first.trim().split(/\s+/).slice(1);
  el("process").textContent = ids.length ? "运行中 · PID " + ids.join(", ") : "未运行";
  el("logs").textContent = dec.decode(from64(rest.join(""))) || "暂无连接结果";
  return ids;
}
async function restart() {
  const previous = (await exec("restart")).trim().split(/\s+/);
  message("等待守护进程拉起 frpc…");
  const end = Date.now() + 75000;
  do {
    if ((await status()).some(id => !previous.includes(id))) { message("已观察到新的 frpc 进程"); return; }
    await new Promise(resolve => setTimeout(resolve, 1200));
  } while (Date.now() < end);
  throw Error("等待超时，请检查网络、配置和运行状态");
}
function action(fn) {
  return async () => {
    if (busy) return;
    busy = true; controls(); message("");
    try { await fn(); } catch (e) { message(e.message); }
    finally { busy = false; controls(); }
  };
}
el("save").onclick = action(save);
el("refresh").onclick = action(status);
el("restart").onclick = action(restart);
action(async () => {
  if (typeof window.ksu?.exec !== "function") throw Error("请从支持 WebUI 的模块管理器打开");
  await status();
  const bytes = from64(await exec("read"));
  baseHash = await digest(bytes); draft = dec.decode(bytes); draw();
})();
