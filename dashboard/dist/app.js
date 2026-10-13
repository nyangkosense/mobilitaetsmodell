"use strict";

const $ = (id) => document.getElementById(id);
const COLORS = {leasing: "#0969da", used: "#9a6700", grid: "#d8dee4", ink: "#1f2328", muted: "#59636e"};
const euro = (v, digits = 0) => new Intl.NumberFormat("de-DE", {style: "currency", currency: "EUR", maximumFractionDigits: digits}).format(v);
const number = (v, digits = 0) => new Intl.NumberFormat("de-DE", {maximumFractionDigits: digits}).format(v);
const percent = (v, digits = 1) => `${number(v * 100, digits)} %`;
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const state = {data: null, robustness: null, defaults: null, activeQuery: "", busy: false, mapBusy: false, revision: 0};

function svg(width, height, title, body) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" role="img" aria-label="${esc(title)}"><title>${esc(title)}</title>${body}</svg>`;
}
function text(x, y, value, options = "") { return `<text x="${x}" y="${y}" ${options}>${esc(value)}</text>`; }
function line(x1, y1, x2, y2, color = COLORS.grid, options = "") { return `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${color}" ${options}/>`; }
function rect(x, y, w, h, fill, title = "", options = "") { return `<rect x="${x}" y="${y}" width="${Math.max(0,w)}" height="${Math.max(0,h)}" fill="${fill}" ${options}>${title ? `<title>${esc(title)}</title>` : ""}</rect>`; }
function dot(x, y, color, title, radius = 4) { return `<circle cx="${x}" cy="${y}" r="${radius}" fill="${color}"><title>${esc(title)}</title></circle>`; }
function scale(lo, hi, start, end) { return (value) => start + (value - lo) / ((hi - lo) || 1) * (end - start); }
function ticks(lo, hi, count = 5) { return Array.from({length: count + 1}, (_, i) => lo + (hi-lo) * i / count); }
function moneyTick(v) { return Math.abs(v) >= 1000 ? `${number(v/1000,1)} Tsd.` : number(v); }
function axes({width, height, left=65, right=20, top=25, bottom=48, xlo, xhi, ylo=0, yhi, xlabel="", ylabel="", xformat=moneyTick, yformat=moneyTick}) {
  const x = scale(xlo, xhi, left, width-right), y = scale(ylo, yhi, height-bottom, top);
  let body = "";
  for (const v of ticks(ylo, yhi, 4)) body += line(left, y(v), width-right, y(v)) + text(left-10, y(v)+4, yformat(v), 'text-anchor="end"');
  for (const v of ticks(xlo, xhi, 4)) body += text(x(v), height-bottom+22, xformat(v), 'text-anchor="middle"');
  body += text(left, 13, ylabel, 'class="svg-small"') + text(width-right, height-4, xlabel, 'text-anchor="end" class="svg-small"');
  return {x, y, body, left, right, top, bottom};
}
function polyline(points, color, extra="") { return `<polyline points="${points.map(p=>p.join(",")).join(" ")}" fill="none" stroke="${color}" stroke-width="2.5" ${extra}/>`; }
function table(headers, rows) {
  return `<table><thead><tr>${headers.map(h=>`<th scope="col">${esc(h)}</th>`).join("")}</tr></thead><tbody>${rows.map(row=>`<tr>${row.map((v,i)=>i===0?`<th scope="row">${esc(v)}</th>`:`<td>${esc(v)}</td>`).join("")}</tr>`).join("")}</tbody></table>`;
}

function renderCosts(data) {
  const categories = [
    ["Vertrag / Kauf", ["purchase", "lease"], "#0550ae"], ["Energie", ["energy"], "#218bff"],
    ["Versicherung / Steuer", ["insurance", "tax"], "#54aeff"], ["Wartung", ["maintenance"], "#a5d6ff"],
    ["Defekte / Ersatzmobilität", ["repair", "replacement"], "#d4a72c"], ["Rückgabe / Mehr-km", ["return_damage", "excess_mileage"], "#9a6700"],
    ["Förderung / Verkauf", ["subsidy", "resale"], "#8c959f"]
  ];
  const alternatives = [data.summary.leasing, data.summary.used];
  const values = alternatives.map(a => categories.map(([, keys])=>keys.reduce((sum,k)=>sum+a.components_mean[k],0)));
  const lo = Math.min(...values.map(v=>v.filter(x=>x<0).reduce((a,b)=>a+b,0)), 0)*1.15;
  const hi = Math.max(...values.map(v=>v.filter(x=>x>0).reduce((a,b)=>a+b,0)),1)*1.04;
  const width=870, height=265, x=scale(lo,hi,110,850);
  let body="";
  for (const v of ticks(lo,hi,5)) body += line(x(v),20,x(v),150) + text(x(v),174,moneyTick(v),'text-anchor="middle"');
  body += line(x(0),15,x(0),153,"#8c959f");
  values.forEach((vals,a)=>{
    const y=40+a*70;
    body+=text(0,y+15,a===0?"E-Leasing":"Gebraucht",'class="svg-heading"')+text(0,y+33,euro(alternatives[a].financial.mean),'class="svg-small"');
    let pos=0,neg=0;
    vals.forEach((v,j)=>{
      const start=v<0?neg+v:pos, end=v<0?neg:pos+v;
      body+=rect(x(start),y,x(end)-x(start),30,categories[j][2],`${categories[j][0]}: ${euro(v,2)}`);
      if(v<0)neg+=v;else pos+=v;
    });
  });
  categories.forEach(([label,,color],i)=>{
    const col=i%4,row=Math.floor(i/4),lx=col*218;
    body+=rect(lx,204+row*27,9,9,color)+text(lx+16,213+row*27,label,'class="svg-small"');
  });
  $("cost-chart").innerHTML=svg(width,height,"Erwartete Kostenbestandteile beider Alternativen, Einnahmen links von null",body);
  const names={purchase:"Kaufpreis",lease:"Leasingraten",subsidy:"Förderung",energy:"Energie",insurance:"Versicherung",tax:"Steuer",maintenance:"Wartung",repair:"Reparaturen",replacement:"Ersatzmobilität",return_damage:"Rückgabeschäden",excess_mileage:"Mehrkilometer",resale:"Verkaufserlös"};
  $("cost-table").innerHTML=table(["Barwert", "E-Leasing", "Gebrauchtwagen"],[...Object.entries(names).map(([key,label])=>[label,...alternatives.map(a=>euro(a.components_mean[key],2))]),["Gesamtkosten",...alternatives.map(a=>euro(a.financial.mean,2))]]);
}

function renderDifference(data) {
  const {edges, probabilities}=data.difference, width=570,height=265;
  const a=axes({width,height,left:50,xlo:edges[0],xhi:edges.at(-1),yhi:Math.max(...probabilities)*1.15||1,yformat:v=>percent(v,0),xlabel:"Leasing − Kauf · €",ylabel:"Anteil der Pfade"});
  let body=a.body;
  probabilities.forEach((p,i)=>{
    const start=edges[i],end=edges[i+1],top=a.y(p),h=a.y(0)-top;
    if(start<0) body+=rect(a.x(start),top,a.x(Math.min(0,end))-a.x(start)-0.4,h,COLORS.leasing,`${euro(start)} bis ${euro(end)}: ${percent(p)}`,'opacity="0.85"');
    if(end>0) body+=rect(a.x(Math.max(0,start)),top,a.x(end)-a.x(Math.max(0,start))-0.4,h,COLORS.used,`${euro(start)} bis ${euro(end)}: ${percent(p)}`,'opacity="0.85"');
  });
  body+=line(a.x(0),25,a.x(0),height-48,COLORS.ink,'stroke-dasharray="4 4"');
  $("delta-chart").innerHTML=svg(width,height,"Gepaarte finanzielle Kostendifferenz. Negative Werte sprechen für Leasing.",body);
  const c=data.summary.comparison,d=c.financial_difference;
  $("delta-note").textContent=`Links von null ist Leasing günstiger (${percent(c.probability_leasing_cheaper)} der Pfade), rechts der Kauf. Gleichstand: ${percent(c.probability_financial_tie)}. Erwartete Differenz: ${euro(d.mean)}.`;
}

function renderComfort(data) {
  const L=data.summary.leasing,G=data.summary.used,b=data.summary.comparison.burden_advantage_leasing;
  $("comfort-value").textContent=euro(Math.abs(b));
  $("comfort-caption").textContent=b>=0?"Erwarteter monetarisierter Belastungsvorteil des Leasings über den gesamten Zeitraum.":"Erwarteter monetarisierter Belastungsvorteil des Gebrauchtwagens über den gesamten Zeitraum.";
  $("comfort-breakdown").innerHTML=[
    ["Belastungsbarwert E-Leasing",euro(L.burden_mean)], ["Belastungsbarwert Gebrauchtwagen",euro(G.burden_mean)],
    ["Stundendifferenz Kauf − Leasing",`${number(G.organization_hours_mean-L.organization_hours_mean,1)} h`],
    ["Ausfalltage Kauf − Leasing",`${number(G.downtime_days_mean-L.downtime_days_mean,1)} Tage`]
  ].map(([k,v])=>`<div class="comfort-row"><span>${esc(k)}</span><strong>${esc(v)}</strong></div>`).join("");
}

function renderDistribution(data) {
  const mode=$("distribution-mode").value, dist=data[mode],width=870,height=325;
  const a=axes({width,height,xlo:dist.edges[0],xhi:dist.edges.at(-1),yhi:Math.max(...dist.leasing,...dist.used)*1.17||1,yformat:v=>percent(v,0),xlabel:"Kostenbarwert · €",ylabel:"Anteil der Pfade"});
  let body=a.body;
  for(const name of ["used","leasing"]){
    const vals=dist[name];
    vals.forEach((v,i)=>{body+=rect(a.x(dist.edges[i]),a.y(v),a.x(dist.edges[i+1])-a.x(dist.edges[i])-0.6,a.y(0)-a.y(v),COLORS[name],`${name==="leasing"?"Leasing":"Kauf"}: ${euro(dist.edges[i])}–${euro(dist.edges[i+1])}, ${percent(v)}`,'opacity="0.55"');});
    const mean=data.summary[name][mode].mean;
    body+=line(a.x(mean),25,a.x(mean),height-48,COLORS[name],`stroke-width="2" ${name==="used"?'stroke-dasharray="5 4"':""}`);
  }
  $("distribution-chart").innerHTML=svg(width,height,"Kostenverteilungen mit markierten Erwartungswerten, Leasing durchgezogen und Kauf gestrichelt",body);
  const L=data.summary.leasing[mode],G=data.summary.used[mode];
  $("risk-table").innerHTML=table(["Kennzahl", "E-Leasing", "Gebrauchtwagen"],[
    ["Erwartungswert (vertikale Linien)",euro(L.mean),euro(G.mean)],
    ["Standardabweichung",euro(L.std),euro(G.std)],
    [`${percent(data.summary.alpha,0)}-Quantil`,euro(L.quantile),euro(G.quantile)],
    [`CVaR · teuerste ${percent(1-data.summary.alpha,0)}`,euro(L.cvar),euro(G.cvar)],
    ["Monte-Carlo-Standardfehler",euro(L.mean_mc_se,2),euro(G.mean_mc_se,2)]
  ]);
}

function renderConvergence(data) {
  const rows=data.convergence,width=870,height=265;
  let lo=Math.min(...rows.map(r=>r.delta_mean-1.96*r.delta_mc_se)),hi=Math.max(...rows.map(r=>r.delta_mean+1.96*r.delta_mc_se));
  const padding=Math.max((hi-lo)*0.15,1);lo-=padding;hi+=padding;
  const y=scale(lo,hi,height-48,25),x=scale(0,Math.max(rows.length-1,1),90,width-45);
  let body=text(65,12,"Erwartete Kostendifferenz · €",'class="svg-small"');
  for(const v of ticks(lo,hi,4))body+=line(65,y(v),width-20,y(v))+text(55,y(v)+4,moneyTick(v),'text-anchor="end"');
  body+=polyline(rows.map((r,i)=>[x(i),y(r.delta_mean)]),COLORS.leasing);
  rows.forEach((r,i)=>{
    const low=y(r.delta_mean-1.96*r.delta_mc_se),high=y(r.delta_mean+1.96*r.delta_mc_se);
    body+=line(x(i),low,x(i),high,COLORS.leasing)+line(x(i)-5,low,x(i)+5,low,COLORS.leasing)+line(x(i)-5,high,x(i)+5,high,COLORS.leasing)+dot(x(i),y(r.delta_mean),COLORS.leasing,`${number(r.samples)} Pfade: ${euro(r.delta_mean)} ± ${euro(1.96*r.delta_mc_se)}`)+text(x(i),height-23,number(r.samples),'text-anchor="middle"');
  });
  body+=text(width-20,height-3,"Anzahl Zukunftspfade",'text-anchor="end" class="svg-small"');
  $("convergence-chart").innerHTML=svg(width,height,"Konvergenz der finanziellen Kostendifferenz mit 95-Prozent-Monte-Carlo-Intervallen",body);
}

function renderReliability(data) {
  $("reliability-cards").innerHTML=["leasing","used"].map(name=>`<div class="reliability-metric"><span class="legend-item"><i class="dot ${name}"></i>${name==="leasing"?"E-Leasing":"Gebrauchtwagen"}</span><strong>${percent(data.summary[name].probability_no_defect)}</strong><p>der Pfade ohne ungeplanten Defekt</p></div>`).join("");
  const width=870,height=290,x=scale(0,7,70,850),y=scale(0,Math.max(...data.defects.leasing,...data.defects.used)*1.15,height-45,30);
  let body=text(60,13,"Anteil der Pfade",'class="svg-small"');
  for(const v of ticks(0,Math.max(...data.defects.leasing,...data.defects.used)*1.15,4))body+=line(60,y(v),850,y(v))+text(50,y(v)+4,percent(v,0),'text-anchor="end"');
  for(let i=0;i<=6;i++){
    const barWidth=(x(1)-x(0))*0.3;
    ["leasing","used"].forEach((name,j)=>{const v=data.defects[name][i];body+=rect(x(i)+(j*barWidth)+10,y(v),barWidth-3,y(0)-y(v),COLORS[name],`${name==="leasing"?"Leasing":"Kauf"}, ${i===6?"6+":i} Defekte: ${percent(v)}`, 'rx="0"');});
    body+=text(x(i)+barWidth+9,height-22,i===6?"6+":i,'text-anchor="middle"');
  }
  $("defect-chart").innerHTML=svg(width,height,"Häufigkeit ungeplanter Defekte je Alternative",body);
  const indicators=[["Organisationsstunden","organization_hours_mean","h"],["Ausfalltage","downtime_days_mean","Tage"],["Wartungstermine","maintenance_visits_mean","Termine"]];
  body="";
  indicators.forEach(([label,key,unit],i)=>{
    const top=i*87+18,L=data.summary.leasing[key],G=data.summary.used[key],max=Math.max(L,G,0.01),sx=scale(0,max,205,745);
    body+=text(0,top+21,label,'class="svg-heading"');
    [L,G].forEach((v,j)=>{body+=rect(205,top+j*25,sx(v)-205,15,j===0?COLORS.leasing:COLORS.used,`${label}: ${number(v,2)} ${unit}`,'rx="0"')+text(sx(v)+9,top+j*25+12,`${number(v,1)} ${unit}`);});
  });
  $("burden-chart").innerHTML=svg(width,280,"Erwartete Organisationsstunden, Ausfalltage und Wartungstermine. Jede Kennzahl mit eigener Skala.",body+text(0,275,"Jede Kennzahl hat eine eigene Skala.",'class="svg-small"'));
}

function renderBreakeven(data) {
  const rate=data.summary.comparison.break_even_monthly_rate,actual=data.controls.monthly_rate;
  const hi=Math.max(1000,rate>0?rate*1.35:0,actual*1.2),L0=data.summary.leasing.objective-data.lease_npv,G=data.summary.used.objective;
  const width=870,height=300,ylo=Math.min(0,L0,G),yhi=Math.max(L0+hi*data.annuity,G,1)*1.12;
  const a=axes({width,height,xlo:0,xhi:hi,ylo,yhi,xlabel:"Konstante Leasingrate · € / Monat",ylabel:"Bewertung J · €",xformat:v=>number(v)});
  let body=a.body;
  body+=polyline([[a.x(0),a.y(L0)],[a.x(hi),a.y(L0+hi*data.annuity)]],COLORS.leasing);
  body+=line(a.x(0),a.y(G),a.x(hi),a.y(G),COLORS.used,'stroke-width="2.5" stroke-dasharray="7 5"');
  if(rate>=0){body+=line(a.x(rate),25,a.x(rate),height-48,COLORS.muted,'stroke-dasharray="3 4"')+dot(a.x(rate),a.y(G),COLORS.ink,`Break-even: ${euro(rate,2)}`,5)+text(a.x(rate)+8,40,`Grenze ${euro(rate)}`);}
  body+=dot(a.x(actual),a.y(data.summary.leasing.objective),COLORS.leasing,`Aktuelle Rate: ${euro(actual,2)}`,6);
  $("breakeven-chart").innerHTML=svg(width,height,"Bewertung J abhängig von der Leasingrate. Gebrauchtwagen als gestrichelte konstante Linie.",body);
  $("breakeven-value").textContent=euro(rate,2);
  $("breakeven-note").textContent=rate>=0?`Unterhalb von ${euro(rate,2)} pro Monat ist Leasing nach J günstiger. Der Punkt auf der Leasinglinie markiert deine aktuelle Rate (${euro(actual,2)}). Alle übrigen Annahmen bleiben gleich.`:"Die rechnerische Grenzrate ist negativ. Unter diesen Annahmen erreicht keine nichtnegative Leasingrate den Break-even.";
}

function renderRobustness(data,robust) {
  const rows=robust.boundaries,width=870,height=345;
  const xlo=Math.min(...rows.map(r=>r.annual_km)),xhi=Math.max(...rows.map(r=>r.annual_km));
  const maxRate=Math.max(1000,...rows.map(r=>r.monthly_rate*1.2),data.controls.monthly_rate*1.15);
  const a=axes({width,height,xlo,xhi,yhi:maxRate,xlabel:"Fahrleistung · km / Jahr",ylabel:"Leasingrate · € / Monat",xformat:v=>number(v),yformat:v=>number(v)});
  const points=rows.map(r=>[a.x(r.annual_km),a.y(Math.max(0,Math.min(maxRate,r.monthly_rate)))]);
  let body=rect(a.x(xlo),25,a.x(xhi)-a.x(xlo),a.y(0)-25,"#fff8c5");
  const area=[[a.x(xlo),a.y(0)],...points,[a.x(xhi),a.y(0)]];
  body+=`<polygon points="${area.map(p=>p.join(",")).join(" ")}" fill="#ddf4ff"/>`+a.body;
  body+=polyline(points,COLORS.ink);
  rows.forEach((r,i)=>{body+=dot(...points[i],COLORS.ink,`${number(r.annual_km)} km/Jahr: Grenzrate ${euro(r.monthly_rate,2)}`,3);});
  body+=text(a.x(xlo)+15,50,"Gebrauchtwagen bevorzugt",'class="svg-heading"')+text(a.x(xlo)+15,a.y(0)-15,"E-Leasing bevorzugt",'class="svg-heading"');
  const cx=a.x(data.controls.annual_km),cy=a.y(data.controls.monthly_rate);
  body+=`<circle cx="${cx}" cy="${cy}" r="8" fill="white" stroke="${COLORS.ink}" stroke-width="2"><title>Aktuelles Szenario</title></circle>`+dot(cx,cy,COLORS.ink,"Aktuelles Szenario",3);
  $("map-chart").innerHTML=svg(width,height,"Entscheidungslandkarte mit Grenzrate nach jährlicher Fahrleistung und markiertem aktuellen Szenario",body);
  $("map-status").textContent=`Berechnet mit ${number(robust.samples)} Pfaden je Fahrleistung, Seed ${data.summary.seed}. Punkte sind simuliert; die Verbindung ist interpoliert.`;
  const specs=robust.sensitivity,base=robust.baseline_difference;
  let lo=Math.min(0,base,...specs.flatMap(r=>[r.low_score,r.high_score])),hi=Math.max(0,base,...specs.flatMap(r=>[r.low_score,r.high_score]));
  const pad=Math.max((hi-lo)*0.1,1);lo-=pad;hi+=pad;
  const sx=scale(lo,hi,250,835),sh=specs.length*60+65;
  body="";
  ticks(lo,hi,4).forEach(v=>{body+=line(sx(v),10,sx(v),sh-45)+text(sx(v),sh-20,moneyTick(v),'text-anchor="middle"');});
  body+=line(sx(0),5,sx(0),sh-45,COLORS.ink)+line(sx(base),5,sx(base),sh-45,COLORS.muted,'stroke-dasharray="3 4"');
  specs.forEach((r,i)=>{
    const y=28+i*60;
    body+=text(0,y+4,r.label,'class="svg-heading"')+text(0,y+20,`${number(r.low,3)} bis ${number(r.high,3)} ${r.unit}`,'class="svg-small"');
    body+=line(sx(r.low_score),y,sx(r.high_score),y,"#d1d9e0",'stroke-width="6"');
    body+=dot(sx(r.low_score),y,COLORS.leasing,`Niedriger Parameterwert: ${euro(r.low_score)}`,5);
    const xx=sx(r.high_score);
    body+=`<polygon points="${xx},${y-6} ${xx+6},${y} ${xx},${y+6} ${xx-6},${y}" fill="${COLORS.used}"><title>Hoher Parameterwert: ${esc(euro(r.high_score))}</title></polygon>`;
  });
  $("sensitivity-chart").innerHTML=svg(width,sh,"Sensitivitäten der Bewertungsdifferenz. Gestrichelte Linie: Ausgangsszenario.",body);
  $("sensitivity-table").innerHTML=table(["Parameter", "Niedrig: J-Differenz", "Hoch: J-Differenz"],specs.map(r=>[r.label,euro(r.low_score),euro(r.high_score)]));
}

function render(data) {
  const {summary:s}=data,L=s.leasing,G=s.used,c=s.comparison;
  $("leasing-mean").textContent=euro(L.financial.mean);
  $("used-mean").textContent=euro(G.financial.mean);
  $("leasing-tail").textContent=`Teuerste ${percent(1-s.alpha,0)} im Schnitt: ${euro(L.financial.cvar)}`;
  $("used-tail").textContent=`Teuerste ${percent(1-s.alpha,0)} im Schnitt: ${euro(G.financial.cvar)}`;
  $("preferred").textContent={leasing:"E-Leasing",used:"Gebrauchtwagen",tie:"Gleichstand"}[c.preferred];
  $("decision-gap").textContent=`${euro(Math.abs(c.objective_difference))} Vorteil nach J`;
  $("decision-probability").textContent=`Leasing finanziell günstiger in ${percent(c.probability_leasing_cheaper)} der Pfade`;
  $("scenario-meta").textContent=`${data.months} Monate · ${number(s.samples)} Zukunftspfade · ${number(data.controls.annual_km)} km / Jahr`;
  $("footer-meta").textContent=`Julia ${data.julia_version} · Seed ${s.seed} · α = ${percent(s.alpha,0)}`;
  renderCosts(data);renderDifference(data);renderComfort(data);renderDistribution(data);renderConvergence(data);renderReliability(data);renderBreakeven(data);
  $("initial-loading").hidden=true;$("dashboard-content").hidden=false;$("download").disabled=false;
}

function setValues(values) {
  for(const [key,value] of Object.entries(values)){
    const element=$(key);
    if(!element)continue;
    if(element instanceof HTMLSelectElement && ![...element.options].some(o=>o.value===String(value))){element.add(new Option(number(value),String(value)));}
    element.value=key==="monthly_rate"?String(Math.round(value*100)/100):String(value);
  }
  updateOutputs();
}
function updateOutputs() {
  $("annual_km-output").textContent=`${number(Number($("annual_km").value))} km`;
  $("risk_weight-output").textContent=number(Number($("risk_weight").value),2);
}
function formQuery() { return new URLSearchParams(new FormData($("controls"))).toString(); }
function markDirty() {
  updateOutputs();
  if(state.busy)return;
  $("calculation-status").textContent=formQuery()===state.activeQuery?"Ergebnisse zeigen das aktuelle Szenario.":"Geänderte Annahmen. Die Ergebnisse zeigen noch die letzte Berechnung.";
}
async function request(url) {
  const response=await fetch(url,{headers:{Accept:"application/json"}});
  const data=await response.json();
  if(!response.ok)throw new Error(data.error||`HTTP ${response.status}`);
  return data;
}
function showError(error) { $("error").textContent=error.message||String(error);$("error").hidden=false; }
async function calculate() {
  if(state.busy||!$("controls").reportValidity())return;
  const query=formQuery(),revision=++state.revision;
  state.busy=true;$("calculate").disabled=true;$("error").hidden=true;
  $("calculation-status").textContent="Julia simuliert dein Szenario …";
  try{
    const data=await request(`/api/simulate?${query}`);
    if(revision!==state.revision)return;
    state.data=data;state.activeQuery=query;state.robustness=null;
    $("robustness-content").hidden=true;$("map-status").textContent="Für dieses Szenario noch nicht berechnet.";
    render(data);
  }catch(error){showError(error);$("initial-loading").hidden=true;}
  finally{state.busy=false;$("calculate").disabled=false;markDirty();}
}
async function calculateMap() {
  if(!state.data||state.mapBusy||state.busy)return;
  const revision=state.revision,query=state.activeQuery;
  state.mapBusy=true;$("calculate-map").disabled=true;
  $("map-status").textContent="Julia berechnet zusätzliche Fahrleistungs- und Parameterszenarien …";
  try{
    const robust=await request(`/api/robustness?${query}`);
    if(revision!==state.revision)return;
    state.robustness=robust;renderRobustness(state.data,robust);$("robustness-content").hidden=false;
  }catch(error){showError(error);$("map-status").textContent="Berechnung fehlgeschlagen. Du kannst sie erneut starten.";}
  finally{state.mapBusy=false;$("calculate-map").disabled=false;}
}
function downloadFile(filename,content,type) {
  const url=URL.createObjectURL(new Blob([content],{type})),link=document.createElement("a");
  link.href=url;link.download=filename;link.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
function selectTab(button,focus=false) {
  document.querySelectorAll('[role="tab"]').forEach(tab=>{
    const selected=tab===button;tab.setAttribute("aria-selected",String(selected));tab.tabIndex=selected?0:-1;
    $(tab.getAttribute("aria-controls")).hidden=!selected;
  });
  if(focus)button.focus();
}
document.querySelectorAll('[role="tab"]').forEach((button,index,buttons)=>{
  button.addEventListener("click",()=>selectTab(button));
  button.addEventListener("keydown",event=>{
    let next;
    if(event.key==="ArrowRight")next=(index+1)%buttons.length;
    if(event.key==="ArrowLeft")next=(index-1+buttons.length)%buttons.length;
    if(event.key==="Home")next=0;
    if(event.key==="End")next=buttons.length-1;
    if(next!==undefined){event.preventDefault();selectTab(buttons[next],true);}
  });
});
$("controls").addEventListener("input",markDirty);
$("controls").addEventListener("submit",event=>{event.preventDefault();calculate();});
$("reset").addEventListener("click",()=>{if(state.defaults){setValues(state.defaults);markDirty();}});
$("calculate-map").addEventListener("click",calculateMap);
$("distribution-mode").addEventListener("change",()=>{if(state.data)renderDistribution(state.data);});
$("download").addEventListener("click",()=>{if(state.data)downloadFile("mobilitaetsvergleich.json",JSON.stringify({simulation:state.data,robustness:state.robustness},null,2),"application/json");});
$("download-config").addEventListener("click",async()=>{
  try{
    if(window.DASHBOARD_SNAPSHOT){downloadFile("szenario.toml",window.DASHBOARD_SNAPSHOT.parameters,"text/plain");return;}
    const response=await fetch(`/api/parameters?${state.activeQuery}`);if(!response.ok)throw new Error("Parameter konnten nicht geladen werden.");downloadFile("szenario.toml",await response.text(),"text/plain");
  }catch(error){showError(error);}
});
(async()=>{
  try{
    if(window.DASHBOARD_SNAPSHOT){
      const snapshot=window.DASHBOARD_SNAPSHOT;
      state.data=snapshot.simulation;state.robustness=snapshot.robustness;state.defaults=snapshot.simulation.controls;
      setValues(state.defaults);render(state.data);
      for(const element of $("controls").elements)element.disabled=true;
      $("reset").disabled=true;
      $("calculate").textContent="Gespeicherte Momentaufnahme";
      $("calculation-status").textContent="Offline-Ansicht. Für andere Annahmen: julia --project=. bin/dashboard.jl starten.";
      document.querySelector(".top-meta").textContent="Offline · Julia-Momentaufnahme";
      $("calculate-map").hidden=true;
      if(state.robustness){renderRobustness(state.data,state.robustness);$("robustness-content").hidden=false;}
      else $("map-status").textContent="In dieser Momentaufnahme ist keine Landkarte enthalten.";
      return;
    }
    const defaults=await request("/api/defaults");state.defaults=defaults.controls;setValues(defaults.controls);await calculate();
  }
  catch(error){showError(error);$("initial-loading").hidden=true;$("calculation-status").textContent="Keine Verbindung. Bitte den Julia-Dashboardserver starten und die Seite neu laden.";}
})();
