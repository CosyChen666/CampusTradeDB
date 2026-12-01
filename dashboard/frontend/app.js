const API_BASE = (window.CAMPUS_TRADE_API_BASE || "http://127.0.0.1:8000").replace(/\/$/, "");
const REFRESH_MS = Number(window.CAMPUS_TRADE_REFRESH_MS || 60000);
const charts = {};
const palette = ["#19a889", "#4c8bdc", "#e5a13a", "#9276d5", "#54b5c8", "#dc7b78", "#83a65d", "#73859a"];
const money = value => new Intl.NumberFormat("en-US", {style:"currency",currency:"USD",maximumFractionDigits:2}).format(Number(value || 0));
const number = value => new Intl.NumberFormat("en-US", {maximumFractionDigits:0}).format(Number(value || 0));
const pct = value => `${(Number(value || 0) * 100).toFixed(1)}%`;
const byId = id => document.getElementById(id);

function setText(id, value) { byId(id).textContent = value; }
function safe(value) { return String(value ?? "—").replace(/[&<>"']/g, ch => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[ch])); }
function tableRows(id, rows, columns, emptyText="No matching records") {
  const body = byId(id);
  if (!rows || rows.length === 0) {
    body.innerHTML = `<tr><td colspan="${columns.length}" class="empty-cell">${emptyText}</td></tr>`;
    return;
  }
  body.innerHTML = rows.map(row => `<tr>${columns.map(col => `<td>${col.render ? col.render(row[col.key], row) : safe(row[col.key])}</td>`).join("")}</tr>`).join("");
}
function renderChart(id, type, labels, datasets, options={}) {
  const canvas = byId(id);
  if (!canvas || typeof Chart === "undefined") return;
  if (charts[id]) charts[id].destroy();
  const isPie = ["doughnut","pie"].includes(type);
  const base = {
    responsive:true, maintainAspectRatio:false,
    plugins:{legend:{display:isPie,position:"bottom",labels:{boxWidth:8,boxHeight:8,usePointStyle:true,padding:15,font:{family:"DM Sans",size:9}}},tooltip:{backgroundColor:"#172b3b",padding:10,titleFont:{family:"DM Sans"},bodyFont:{family:"DM Sans"}}},
    scales:isPie?{}:{x:{grid:{display:false},ticks:{color:"#94a0ac",font:{family:"DM Sans",size:9}}},y:{beginAtZero:true,grid:{color:"#eef1f3"},ticks:{color:"#94a0ac",font:{family:"DM Sans",size:9}}}}
  };
  charts[id] = new Chart(canvas, {type,data:{labels,datasets},options:{...base,...options}});
}
function chartDataset(label, data, color, extra={}) {
  return {label,data,backgroundColor:color,borderColor:color,borderWidth:2,borderRadius:5,maxBarThickness:30,...extra};
}

function render(data) {
  const s = data.summary || {};
  setText("kpi-users", number(s.active_users));
  setText("kpi-listings", number(s.active_listings));
  setText("kpi-listings-note", `${number(s.total_listings)} total listings`);
  setText("kpi-orders", number(s.successful_orders));
  setText("kpi-gmv", money(s.gross_sales));
  setText("kpi-revenue", money(s.platform_revenue));
  setText("connection-label", "Connected · CampusTradeDB");
  setText("last-updated", `Last updated ${new Date(data.generated_at).toLocaleString()}`);

  const cats = data.categories || [];
  renderChart("category-chart","bar",cats.map(x=>x.category_name),[
    chartDataset("Sold units",cats.map(x=>Number(x.sold_units)),"#1aa889"),
    chartDataset("Active listings",cats.map(x=>Number(x.active_listing_count)),"#9bb8d6")
  ],{scales:{x:{grid:{display:false},ticks:{color:"#94a0ac",font:{size:8},maxRotation:25,minRotation:0}},y:{beginAtZero:true,grid:{color:"#eef1f3"},ticks:{color:"#94a0ac",font:{size:9}}}}});

  const groups = data.user_groups || [];
  renderChart("groups-chart","bar",groups.map(x=>x.user_group.replaceAll("_"," ")),[chartDataset("Spending",groups.map(x=>Number(x.total_spending)),"#4c8bdc")],{indexAxis:"y",plugins:{legend:{display:false},tooltip:{backgroundColor:"#172b3b"}},scales:{x:{beginAtZero:true,grid:{color:"#eef1f3"},ticks:{callback:v=>`$${v}`,font:{size:9},color:"#94a0ac"}},y:{grid:{display:false},ticks:{font:{size:9},color:"#647384"}}}});

  const priceRows = data.price_distribution || [];
  const priceBands = [
    {key:"band_under_25",label:"Under $25",color:"#19a889"},
    {key:"band_25_49",label:"$25–49.99",color:"#4c8bdc"},
    {key:"band_50_99",label:"$50–99.99",color:"#e5a13a"},
    {key:"band_100_249",label:"$100–249.99",color:"#9276d5"},
    {key:"band_250_plus",label:"$250+",color:"#54b5c8"}
  ];
  renderChart("price-distribution-chart","bar",priceRows.map(x=>x.category_name),priceBands.map(b=>({
    label:b.label,
    data:priceRows.map(x=>Number(x[b.key] || 0)),
    backgroundColor:b.color,
    borderColor:b.color,
    borderWidth:1,
    borderRadius:3,
    maxBarThickness:24
  })),{
    indexAxis:"y",
    plugins:{legend:{display:true,position:"bottom",labels:{boxWidth:9,boxHeight:9,usePointStyle:true,font:{size:9},padding:12}},tooltip:{backgroundColor:"#172b3b"}},
    scales:{x:{stacked:true,beginAtZero:true,grid:{color:"#eef1f3"},ticks:{font:{size:9},color:"#94a0ac"}},y:{stacked:true,grid:{display:false},ticks:{font:{size:9},color:"#647384"}}}
  });
  tableRows("price-stats-table",priceRows,[
    {key:"category_name"},{key:"listing_count",render:v=>number(v)},
    {key:"min_price",render:v=>v===null?"—":money(v)},
    {key:"average_price",render:v=>v===null?"—":money(v)},
    {key:"max_price",render:v=>v===null?"—":money(v)}
  ],"No non-removed listings found");

  tableRows("buyers-table",data.buyers,[
    {key:"username"},{key:"paid_order_count"},{key:"purchased_units"},{key:"total_spending",render:v=>money(v)}
  ]);
  tableRows("sellers-table",data.sellers,[
    {key:"seller_name"},{key:"paid_order_count"},{key:"sold_units"},{key:"credit_level",render:v=>`<span class="credit-pill ${String(v).toLowerCase()}">${safe(v)}</span>`}
  ]);

  const credit = data.credit || [];
  renderChart("credit-chart","bar",credit.slice(0,8).map(x=>x.seller_name),[
    chartDataset("Avg. rating",credit.slice(0,8).map(x=>Number(x.average_seller_rating)),"#e4a13b"),
    chartDataset("Credit / 20",credit.slice(0,8).map(x=>Number(x.credit_score)/20),"#18a889")
  ],{scales:{x:{grid:{display:false},ticks:{font:{size:8},color:"#94a0ac",maxRotation:25}},y:{min:0,max:5,grid:{color:"#eef1f3"},ticks:{font:{size:9},color:"#94a0ac"}}}});

  const f = data.funnel || {};
  renderChart("funnel-chart","bar",["Impressions","Views","Clicks","Paid orders"],[chartDataset("Events / orders",[f.impressions,f.views,f.clicks,f.successful_orders].map(Number),"#8a78cf")],{plugins:{legend:{display:false}},scales:{x:{grid:{display:false},ticks:{font:{size:8},color:"#94a0ac"}},y:{beginAtZero:true,grid:{color:"#eef1f3"},ticks:{font:{size:9},color:"#94a0ac"}}}});

  const months = data.monthly_revenue || [];
  renderChart("revenue-chart","line",months.map(x=>x.revenue_month),[
    {label:"Platform revenue",data:months.map(x=>Number(x.platform_revenue)),borderColor:"#18a889",backgroundColor:"rgba(24,168,137,.12)",fill:true,tension:.3,pointRadius:3,pointBackgroundColor:"#18a889"}
  ],{plugins:{legend:{display:false}},scales:{x:{grid:{display:false},ticks:{font:{size:9},color:"#94a0ac"}},y:{beginAtZero:true,grid:{color:"#eef1f3"},ticks:{callback:v=>`$${v}`,font:{size:9},color:"#94a0ac"}}}});

  const cr = data.category_revenue || [];
  renderChart("category-revenue-chart","doughnut",cr.map(x=>x.category_name),[
    {label:"Platform revenue",data:cr.map(x=>Number(x.platform_revenue)),backgroundColor:palette,borderWidth:0,hoverOffset:5}
  ],{cutout:"66%"});

  const opportunities = data.low_exposure || [];
  setText("opportunity-count",`${opportunities.length} candidates`);
  tableRows("exposure-table",opportunities,[
    {key:"title"},{key:"category_name"},{key:"price",render:v=>money(v)},{key:"category_average_price",render:v=>money(v)},
    {key:"impressions",render:v=>number(v)},{key:"paid_order_count",render:v=>number(v)},
    {key:"price_index",render:v=>`<span class="credit-pill">${pct(v)}</span>`}
  ],"No listings currently meet all promotion criteria");
}

async function refresh() {
  const button = byId("refresh-button");
  const banner = byId("error-banner");
  button.disabled = true;
  button.classList.add("loading");
  try {
    const response = await fetch(`${API_BASE}/api/dashboard`, {headers:{"Accept":"application/json"},cache:"no-store"});
    if (!response.ok) {
      const body = await response.json().catch(()=>({}));
      throw new Error(body.detail || `API returned HTTP ${response.status}`);
    }
    const data = await response.json();
    render(data);
    banner.classList.add("hidden");
  } catch (error) {
    banner.textContent = `Unable to load live analytics: ${error.message}. Check that the API is running and its database settings are correct.`;
    banner.classList.remove("hidden");
    setText("connection-label","Connection unavailable");
  } finally {
    button.disabled = false;
    button.classList.remove("loading");
  }
}

const navLinks = [...document.querySelectorAll(".nav-item")];
navLinks.forEach(link => link.addEventListener("click", () => {
  navLinks.forEach(item => item.classList.toggle("active", item === link));
}));

byId("refresh-button").addEventListener("click",refresh);
setText("refresh-interval",Math.round(REFRESH_MS/1000));
refresh();
setInterval(refresh,REFRESH_MS);
