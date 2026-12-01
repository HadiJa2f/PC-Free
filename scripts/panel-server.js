#!/usr/bin/env node
"use strict";
const http = require("node:http");
const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const net = require("node:net");
const { spawn, execFile } = require("node:child_process");
const { promisify } = require("node:util");
const ROOT = path.resolve(__dirname, "..");
const PORT = Number(process.env.PC_FREE_PANEL_PORT || 8787);
const TOKEN_FILE = path.join(ROOT, ".pc-free-panel-token");
const HTML_FILE = path.join(ROOT, "panel", "index.html");
const CODESPACE = process.env.CODESPACE_NAME || "";
let token;
if (fs.existsSync(TOKEN_FILE)) token = fs.readFileSync(TOKEN_FILE, "utf8").trim();
else {
  token = crypto.randomBytes(32).toString("hex");
  fs.writeFileSync(TOKEN_FILE, token + "\n", { mode: 0o600, flag: "wx" });
}
fs.chmodSync(TOKEN_FILE, 0o600);
if (!/^[a-f0-9]{64}$/.test(token)) {
  console.error("Invalid panel token file. Remove it and restart the panel.");
  process.exit(1);
}
let job = { running:false, action:null, output:"", exitCode:null, startedAt:null };
let activeChild = null;
function send(res,status,data) {
  res.writeHead(status,{"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff"});
  res.end(JSON.stringify(data));
}
function authorized(req) {
  const h=req.headers.authorization||"", supplied=h.startsWith("Bearer ")?h.slice(7):"";
  const a=Buffer.from(supplied), b=Buffer.from(token);
  return a.length===b.length && crypto.timingSafeEqual(a,b);
}
function requireAuth(req,res) {
  if(authorized(req)) return true;
  send(res,401,{error:"توکن پنل معتبر نیست."}); return false;
}
function readBody(req) {
  return new Promise((resolve,reject)=>{
    let raw="";
    req.on("data",chunk=>{raw+=chunk;if(raw.length>4096){reject(new Error("درخواست بیش از حد بزرگ است."));req.destroy();}});
    req.on("end",()=>{try{resolve(raw?JSON.parse(raw):{});}catch{reject(new Error("JSON نامعتبر است."));}});
    req.on("error",reject);
  });
}
function runAction(action,args) {
  if(job.running) return false;
  job={running:true,action,output:"",exitCode:null,startedAt:new Date().toISOString()};
  activeChild=spawn("bash",args,{cwd:ROOT,env:process.env,stdio:["ignore","pipe","pipe"]});
  const append=chunk=>{job.output=(job.output+chunk.toString()).slice(-12000);};
  activeChild.stdout.on("data",append); activeChild.stderr.on("data",append);
  activeChild.on("error",err=>{append("\n"+err.message);job.running=false;job.exitCode=1;activeChild=null;});
  activeChild.on("close",code=>{job.running=false;job.exitCode=code;activeChild=null;});
  return true;
}
function probeRdp() {
  return new Promise(resolve=>{
    const s=net.createConnection({host:"127.0.0.1",port:3389});
    const done=v=>{s.destroy();resolve(v);};
    s.setTimeout(700);s.once("connect",()=>done(true));s.once("timeout",()=>done(false));s.once("error",()=>done(false));
  });
}
async function status() {
  let container="missing";
  try { const r=await promisify(execFile)("docker",["inspect","windows","--format","{{.State.Status}}"],{timeout:3000});container=r.stdout.trim()||"unknown"; } catch {}
  const rdp=container==="running"?await probeRdp():false;
  const phase=container==="missing"?"missing":container!=="running"?"stopped":rdp?"ready":"booting";
  return {container,rdpReady:rdp,phase,codespaceConfigured:Boolean(CODESPACE),codespaceName:CODESPACE||null,job:{...job}};
}
function makeConnectCmd() {
  const ps = [
    "$ErrorActionPreference = 'Stop'",
    "$codespace = '" + CODESPACE.replace(/'/g,"''") + "'",
    "Write-Host 'PC-Free: checking GitHub CLI...' -ForegroundColor Cyan",
    "if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Write-Host 'GitHub CLI is not installed. Install it from https://cli.github.com/ and run gh auth login.' -ForegroundColor Red; Read-Host 'Press Enter to close'; exit 1 }",
    "gh auth status *> $null",
    "if ($LASTEXITCODE -ne 0) { Write-Host 'GitHub CLI is not authenticated. Run: gh auth login' -ForegroundColor Red; Read-Host 'Press Enter to close'; exit 1 }",
    "$listener = Get-NetTCPConnection -LocalPort 3391 -State Listen -ErrorAction SilentlyContinue",
    "if (-not $listener) { Write-Host 'Starting secure Codespaces RDP tunnel...' -ForegroundColor Cyan; Start-Process -FilePath 'gh' -ArgumentList @('codespace','ports','forward','3389:3391','-c',$codespace) -WindowStyle Minimized }",
    "$ready = $false",
    "for ($i = 0; $i -lt 60; $i++) { if (Test-NetConnection 127.0.0.1 -Port 3391 -InformationLevel Quiet) { $ready = $true; break }; Start-Sleep -Seconds 1 }",
    "if (-not $ready) { Write-Host 'RDP tunnel did not become ready. Check that the Codespace is running and try again.' -ForegroundColor Red; Read-Host 'Press Enter to close'; exit 1 }",
    "Write-Host 'Opening Microsoft Remote Desktop...' -ForegroundColor Green",
    "Start-Process -FilePath 'mstsc.exe' -ArgumentList '/v:127.0.0.1:3391'"
  ].join("\n");
  const encoded=Buffer.from(ps,"utf16le").toString("base64");
  return "@echo off\r\ntitle PC-Free Remote Desktop\r\npowershell.exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand "+encoded+"\r\nif errorlevel 1 pause\r\n";
}
const server=http.createServer(async(req,res)=>{
  const url=new URL(req.url,"http://localhost");
  if(req.method==="GET"&&url.pathname==="/"){
    try{const html=fs.readFileSync(HTML_FILE);res.writeHead(200,{"Content-Type":"text/html; charset=utf-8","Cache-Control":"no-store","X-Content-Type-Options":"nosniff","Referrer-Policy":"no-referrer","Content-Security-Policy":"default-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"});return res.end(html);}
    catch{return send(res,500,{error:"فایل پنل پیدا نشد."});}
  }
  if(!url.pathname.startsWith("/api/"))return send(res,404,{error:"یافت نشد."});
  if(!requireAuth(req,res))return;
  if(req.method==="GET"&&url.pathname==="/api/status")return send(res,200,await status());
  if(req.method==="POST"&&url.pathname==="/api/start"){
    if(job.running)return send(res,409,{error:"یک عملیات در حال اجراست."});
    if(!fs.existsSync(path.join(ROOT,"scripts/start.sh"))||!fs.existsSync(path.join(ROOT,"windows10.yml"))||!fs.existsSync(path.join(ROOT,".env")))
      return send(res,400,{error:"فایل‌های تنظیمات .env و windows10.yml باید آماده باشند."});
    const s=await status();
    if(s.container==="running")return send(res,200,{message:"کانتینر ویندوز از قبل روشن است.",status:s});
    runAction("start",["scripts/start.sh"]);return send(res,202,{message:"درخواست روشن‌کردن ثبت شد."});
  }
  if(req.method==="POST"&&url.pathname==="/api/stop"){
    if(job.running)return send(res,409,{error:"یک عملیات در حال اجراست."});
    let body;try{body=await readBody(req);}catch(e){return send(res,400,{error:e.message});}
    if(body.confirmShutdown!==true)return send(res,400,{error:"ابتدا باید ویندوز را از داخل خودش خاموش کرده باشید."});
    runAction("stop",["scripts/stop.sh","--windows-shutdown-confirmed"]);return send(res,202,{message:"درخواست توقف کانتینر ثبت شد."});
  }
  if(req.method==="GET"&&url.pathname==="/api/connect.cmd"){
    if(!CODESPACE)return send(res,503,{error:"نام Codespace شناسایی نشد؛ اتصال خودکار RDP در دسترس نیست."});
    res.writeHead(200,{"Content-Type":"application/octet-stream","Content-Disposition":'attachment; filename="PC-Free-Connect-RDP.cmd"',"Cache-Control":"no-store","X-Content-Type-Options":"nosniff"});
    return res.end(makeConnectCmd());
  }
  return send(res,404,{error:"مسیر API پیدا نشد."});
});
server.listen(PORT,"0.0.0.0",()=>{
  console.log("PC-Free control panel listening on port "+PORT);
  console.log("Keep this Codespaces port PRIVATE.");
  console.log("Panel token (paste into the browser): "+token);
});
