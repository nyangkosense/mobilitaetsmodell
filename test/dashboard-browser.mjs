// Browser integration check, no npm dependencies. Start bin/dashboard.jl first.
// Node 20: node --experimental-websocket test/dashboard-browser.mjs
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {mkdtemp, mkdir, writeFile, rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import path from "node:path";

const base = process.env.DASHBOARD_URL || "http://127.0.0.1:8080";
const port = 9224;
const profile = await mkdtemp(path.join(tmpdir(), "mobilitaet-browser-"));
const chrome = spawn("chromium", ["--headless", "--no-sandbox", "--disable-gpu", `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, "about:blank"], {stdio:"ignore"});
let ws;
const delay = ms => new Promise(resolve=>setTimeout(resolve,ms));
async function until(fn, label, timeout=120000) {
  const start=Date.now();
  while(Date.now()-start<timeout){if(await fn())return;await delay(150);}
  throw new Error(`Zeitüberschreitung: ${label}`);
}
try {
  await until(async()=>{try{return(await fetch(`http://127.0.0.1:${port}/json/version`)).ok;}catch{return false;}},"Chromium starten",20000);
  const targets=await(await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  ws=new WebSocket(targets.find(t=>t.type==="page").webSocketDebuggerUrl);
  await new Promise((resolve,reject)=>{ws.addEventListener("open",resolve,{once:true});ws.addEventListener("error",reject,{once:true});});
  let id=0;
  const pending=new Map(),errors=[];
  ws.addEventListener("message",event=>{
    const message=JSON.parse(event.data);
    if(message.id){const item=pending.get(message.id);pending.delete(message.id);if(message.error)item.reject(new Error(JSON.stringify(message.error)));else item.resolve(message.result);}
    if(message.method==="Runtime.exceptionThrown")errors.push(message.params.exceptionDetails.text+" "+(message.params.exceptionDetails.exception?.description||""));
    if(message.method==="Log.entryAdded"&&message.params.entry.level==="error")errors.push(message.params.entry.text);
  });
  const send=(method,params={})=>new Promise((resolve,reject)=>{const key=++id;pending.set(key,{resolve,reject});ws.send(JSON.stringify({id:key,method,params}));});
  const evaluate=async expression=>{
    const result=await send("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true});
    if(result.exceptionDetails)throw new Error(JSON.stringify(result.exceptionDetails));
    return result.result.value;
  };
  await send("Runtime.enable");await send("Page.enable");await send("Log.enable");
  await send("Emulation.setDeviceMetricsOverride",{width:1440,height:1100,deviceScaleFactor:1,mobile:false});
  await send("Page.navigate",{url:base});
  await until(()=>evaluate('document.getElementById("dashboard-content") && !document.getElementById("dashboard-content").hidden'),"Erste Simulation");
  assert.equal(await evaluate('document.getElementById("error").hidden'),true);
  assert.equal(await evaluate('document.querySelectorAll(".chart svg").length'),7);
  assert.equal(await evaluate('document.documentElement.scrollWidth <= window.innerWidth'),true);
  await mkdir("results",{recursive:true});
  let image=await send("Page.captureScreenshot",{format:"png",captureBeyondViewport:true});
  await writeFile("results/dashboard-desktop.png",Buffer.from(image.data,"base64"));

  await evaluate('document.getElementById("tab-risk").click(); document.getElementById("distribution-mode").value="total"; document.getElementById("distribution-mode").dispatchEvent(new Event("change"));');
  assert.equal(await evaluate('document.getElementById("panel-risk").hidden'),false);
  assert.match(await evaluate('document.getElementById("risk-table").textContent'),/Monte-Carlo/);
  await evaluate('document.getElementById("tab-reliability").click()');
  assert.equal(await evaluate('document.getElementById("panel-reliability").hidden'),false);
  await evaluate('document.getElementById("annual_km").value=20000; document.getElementById("purchase_price").value=20000; document.getElementById("subsidy").value=0; document.getElementById("samples").value=1000; document.getElementById("controls").dispatchEvent(new Event("input"));');
  assert.match(await evaluate('document.getElementById("calculation-status").textContent'),/letzte Berechnung/);
  await evaluate('document.getElementById("calculate").click()');
  await until(()=>evaluate('!document.getElementById("calculate").disabled && document.getElementById("scenario-meta").textContent.includes("20.000")'),"Geändertes Szenario");
  assert.match(await evaluate('document.getElementById("scenario-meta").textContent'),/1\.000 Zukunftspfade/);
  await evaluate('document.getElementById("tab-decision").click();document.getElementById("calculate-map").click()');
  await until(()=>evaluate('!document.getElementById("robustness-content").hidden'),"Entscheidungslandkarte");
  assert.equal(await evaluate('document.querySelectorAll("#robustness-content svg").length'),2);
  assert.match(await evaluate('document.getElementById("map-status").textContent'),/1\.000 Pfaden/);
  image=await send("Page.captureScreenshot",{format:"png",captureBeyondViewport:true});
  await writeFile("results/dashboard-decision.png",Buffer.from(image.data,"base64"));
  await evaluate('document.getElementById("tab-model").click()');
  assert.equal(await evaluate('document.getElementById("panel-model").hidden'),false);

  // Export endpoints and API validation, independent of download UI preferences.
  const query=await evaluate('new URLSearchParams(new FormData(document.getElementById("controls"))).toString()');
  const response=await fetch(`${base}/api/simulate?${query}`),payload=await response.json();
  assert.equal(payload.controls.subsidy,0);assert.equal(payload.summary.samples,1000);
  assert.equal(payload.controls.purchase_price,20000);
  assert.equal(payload.summary.used.components_mean.purchase,20000);
  assert.ok(Math.abs(payload.financial.leasing.reduce((a,b)=>a+b,0)-1)<1e-10);
  const parameters=await(await fetch(`${base}/api/parameters?${query}`)).text();
  assert.match(parameters,/annual_km = 20000/);
  assert.equal((await fetch(`${base}/api/simulate?samples=0`)).status,400);
  assert.equal((await fetch(`${base}/api/simulate?unknown=1`)).status,400);
  assert.equal((await fetch(`${base}/../Project.toml`)).status,404);
  assert.equal((await fetch(`${base}/api/defaults`,{headers:{Origin:"https://example.com"}})).status,403);
  assert.equal((await fetch(`${base}/api/simulate`,{method:"POST"})).status,405);

  await evaluate('document.getElementById("reset").click()');
  assert.equal(await evaluate('Number(document.getElementById("subsidy").value)'),6000);
  assert.equal(await evaluate('Number(document.getElementById("purchase_price").value)'),16000);
  assert.match(await evaluate('document.getElementById("calculation-status").textContent'),/letzte Berechnung/);
  await evaluate('document.getElementById("tab-overview").click()');
  await send("Emulation.setDeviceMetricsOverride",{width:390,height:844,deviceScaleFactor:1,mobile:true});
  await delay(300);
  assert.equal(await evaluate('document.documentElement.scrollWidth <= window.innerWidth'),true,"Kein horizontaler Seitenüberlauf auf Mobilgeräten");
  image=await send("Page.captureScreenshot",{format:"png",captureBeyondViewport:true});
  await writeFile("results/dashboard-mobile.png",Buffer.from(image.data,"base64"));
  assert.equal(await evaluate('[...document.querySelectorAll("svg")].some(s=>/NaN|Infinity/.test(s.innerHTML))'),false);
  assert.deepEqual(errors,[],"Keine JavaScript-, CSP- oder Browserfehler");
  console.log("Browserprüfung bestanden: Desktop/Mobil, fünf Ansichten, Neuberechnung, Landkarte, Parameterexport und API-Validierung.");
} finally {
  if(ws)ws.close();
  chrome.kill("SIGTERM");
  await new Promise(resolve=>{chrome.once("exit",resolve);setTimeout(resolve,2000);});
  await rm(profile,{recursive:true,force:true});
}
