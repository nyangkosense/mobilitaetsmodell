// Tests the actual self-contained HTML using Chromium's pipe transport (no local port).
// Usage: node test/dashboard-offline-browser.mjs [results/dashboard.html]
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {mkdtemp, mkdir, writeFile, rm} from "node:fs/promises";
import {tmpdir} from "node:os";
import path from "node:path";
import {pathToFileURL} from "node:url";

const profile=await mkdtemp(path.join(tmpdir(),"mobilitaet-preview-"));
const chrome=spawn("chromium",["--headless","--no-sandbox","--disable-gpu","--remote-debugging-pipe",`--user-data-dir=${profile}`,"about:blank"],{stdio:["ignore","ignore","pipe","pipe","pipe"]});
const pending=new Map(),errors=[];
let id=0,buffer="",sessionId,stderr="";
chrome.stderr.on("data",chunk=>{stderr+=chunk.toString();});
for(const stream of [chrome.stdio[3],chrome.stdio[4]])stream.on("error",()=>{});
chrome.stdio[4].setEncoding("utf8");
chrome.on("exit",code=>{for(const item of pending.values()){clearTimeout(item.timer);item.reject(new Error(`Chromium beendet (${code}): ${stderr.slice(-2000)}`));}pending.clear();});
chrome.stdio[4].on("data",chunk=>{
  buffer+=chunk.toString();
  let index;
  while((index=buffer.indexOf("\0"))>=0){
    const raw=buffer.slice(0,index);buffer=buffer.slice(index+1);if(!raw)continue;
    const message=JSON.parse(raw);
    if(message.id){const item=pending.get(message.id);if(!item)continue;pending.delete(message.id);clearTimeout(item.timer);if(message.error)item.reject(new Error(JSON.stringify(message.error)));else item.resolve(message.result);}
    if(message.method==="Runtime.exceptionThrown")errors.push(message.params.exceptionDetails.exception?.description||message.params.exceptionDetails.text);
    if(message.method==="Log.entryAdded"&&message.params.entry.level==="error")errors.push(message.params.entry.text);
  }
});
function send(method,params={},session=sessionId){
  if(chrome.exitCode!==null||chrome.signalCode!==null)return Promise.reject(new Error("Chromium ist nicht verfügbar"));
  return new Promise((resolve,reject)=>{const key=++id;const timer=setTimeout(()=>{pending.delete(key);reject(new Error(`Zeitüberschreitung ${method}: ${stderr.slice(-1000)}`));},20000);pending.set(key,{resolve,reject,timer});chrome.stdio[3].write(JSON.stringify({id:key,method,params,...(session?{sessionId:session}:{})})+"\0");});
}
async function evaluate(expression){const r=await send("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true});if(r.exceptionDetails)throw new Error(JSON.stringify(r.exceptionDetails));return r.result.value;}
try{
  const {targetId}=await send("Target.createTarget",{url:"about:blank"},null);
  sessionId=(await send("Target.attachToTarget",{targetId,flatten:true},null)).sessionId;
  await send("Runtime.enable");await send("Page.enable");await send("Log.enable");
  await send("Emulation.setDeviceMetricsOverride",{width:1440,height:1100,deviceScaleFactor:1,mobile:false});
  await send("Page.navigate",{url:pathToFileURL(path.resolve(process.argv[2]||"results/dashboard.html")).href});
  for(let i=0;i<100;i++){
    if(await evaluate('document.getElementById("dashboard-content") && !document.getElementById("dashboard-content").hidden'))break;
    await new Promise(resolve=>setTimeout(resolve,100));
  }
  assert.equal(await evaluate('document.getElementById("dashboard-content").hidden'),false);
  assert.equal(await evaluate('document.getElementById("error").hidden'),true);
  assert.equal(await evaluate('document.getElementById("calculate").disabled'),true);
  assert.equal(await evaluate('document.querySelectorAll(".chart svg").length'),9);
  assert.equal(await evaluate('document.documentElement.scrollWidth <= window.innerWidth'),true);
  assert.match(await evaluate('document.getElementById("leasing-mean").textContent'),/22\.405/);
  await mkdir("results",{recursive:true});
  async function screenshot(name){const image=await send("Page.captureScreenshot",{format:"png",captureBeyondViewport:true});await writeFile(`results/${name}.png`,Buffer.from(image.data,"base64"));}
  await screenshot("dashboard-desktop");
  for(const name of ["risk","reliability","decision","model","overview"]){
    await evaluate(`document.getElementById("tab-${name}").click()`);
    assert.equal(await evaluate(`document.getElementById("panel-${name}").hidden`),false);
    assert.equal(await evaluate('document.querySelectorAll("[role=tabpanel]:not([hidden])").length'),1);
    if(name==="risk"){
      const before=await evaluate('document.getElementById("risk-table").textContent');
      await evaluate('document.getElementById("distribution-mode").value="total";document.getElementById("distribution-mode").dispatchEvent(new Event("change"))');
      assert.notEqual(await evaluate('document.getElementById("risk-table").textContent'),before);
    }
    if(name==="decision")await screenshot("dashboard-decision");
  }
  await evaluate('document.getElementById("tab-overview").dispatchEvent(new KeyboardEvent("keydown",{key:"ArrowRight",bubbles:true}))');
  assert.equal(await evaluate('document.activeElement.id'),"tab-risk");
  await evaluate('document.getElementById("tab-overview").click()');
  await send("Emulation.setDeviceMetricsOverride",{width:390,height:844,deviceScaleFactor:1,mobile:true});
  assert.equal(await evaluate('document.documentElement.scrollWidth <= window.innerWidth'),true,"Keine horizontale Überbreite");
  await screenshot("dashboard-mobile");
  assert.equal(await evaluate('[...document.querySelectorAll("svg")].some(s=>/NaN|Infinity/.test(s.innerHTML))'),false);
  assert.deepEqual(errors,[],"Keine Browserfehler");
  console.log("Offline-Browserprüfung bestanden: Desktop und Mobil, fünf Tabs, neun Diagramme, Bewertungsumschaltung und Tastaturnavigation.");
}finally{
  try{await send("Browser.close",{},null);}catch{}
  chrome.kill("SIGTERM");
  for(const item of pending.values())clearTimeout(item.timer);
  await new Promise(resolve=>setTimeout(resolve,300));
  await rm(profile,{recursive:true,force:true});
}
