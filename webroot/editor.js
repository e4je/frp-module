"use strict";
const serverKeys = ["serverAddr", "serverPort", "auth.token"];
const proxyKeys = ["name", "localIP", "localPort", "secretKey"];
const ports = new Set(["serverPort", "localPort"]);

function locateFields(source) {
  const root = new Map();
  const proxies = [];
  let section = root;
  const lines = source.split("\n");
  for (const [index, line] of lines.entries()) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith("#")) continue;
    if (/^(?:[^#]*?=\s*)?(?:"""|''')/.test(trimmed)) throw Error("多行字符串请使用原始模式");
    const header = /^\s*(\[\[[\w.-]+\]\]|\[[\w.-]+\])\s*(?:#.*)?$/.exec(line);
    if (header) {
      section = new Map();
      if (header[1] === "[[proxies]]") proxies.push(section);
      continue;
    }
    // Limit form editing to statements whose exact value boundaries are known.
    // Complex TOML remains fully editable in raw mode.
    const match = /^(\s*([\w.-]+)\s*=\s*)("(?:[^"\\]|\\.)*"|'[^']*'|[^\s#"'[\]{}]+)(\s*(?:#.*)?)$/.exec(line);
    if (!match) throw Error("第 " + (index + 1) + " 行含复杂 TOML，请使用原始模式");
    const [, prefix, key, token] = match;
    if (section.has(key)) throw Error("键重复：" + key);
    section.set(key, {index, start: prefix.length, end: prefix.length + token.length, token});
  }
  function decode(token) {
    if (token.startsWith('"')) return JSON.parse(token);
    if (token.startsWith("'")) return token.slice(1, -1);
    throw Error("字符串格式需在原始模式中编辑");
  }
  const targets = proxies.filter(p => p.has("type") && decode(p.get("type").token) === "stcp");
  if (targets.length !== 1) throw Error("需要唯一一条 STCP 代理，当前找到 " + targets.length + " 条");
  const fields = {};
  for (const key of [...serverKeys, ...proxyKeys]) {
    const field = (serverKeys.includes(key) ? root : targets[0]).get(key);
    if (!field) throw Error("缺少配置键：" + key);
    if (ports.has(key) && !/^\d+$/.test(field.token)) throw Error("端口格式需在原始模式中编辑");
    fields[key] = {...field, value: ports.has(key) ? field.token : decode(field.token)};
  }
  return fields;
}

function replaceFields(source, fields, values) {
  const lines = source.split("\n");
  for (const [key, f] of Object.entries(fields)) {
    const value = values[key];
    if (value === f.value) continue;
    if (ports.has(key) && (!/^[1-9]\d*$/.test(value) || Number(value) > 65535)) throw Error(key + " 必须为 1–65535");
    const line = lines[f.index];
    lines[f.index] = line.slice(0, f.start) + (ports.has(key) ? value : JSON.stringify(value)) + line.slice(f.end);
  }
  return lines.join("\n");
}
