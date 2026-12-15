const API_BASE = "/api/v1/admin/request-logs";
const state = { logs: [], nextCursor: null, loading: false };

const $ = (id) => document.getElementById(id);
const elements = {
  filterForm: $("filterForm"), rows: $("logRows"), empty: $("emptyState"), loading: $("loadingState"),
  loadMore: $("loadMoreButton"), resultSummary: $("resultSummary"), endpoint: $("endpoint"), toast: $("toast"),
  drawer: $("detailDrawer"), drawerBackdrop: $("drawerBackdrop"), detail: $("detailContent"),
};

function escapeHtml(value) { const node = document.createElement("div"); node.textContent = value == null ? "" : String(value); return node.innerHTML; }
function formatNumber(value) { return new Intl.NumberFormat("zh-CN").format(value ?? 0); }
function formatTime(value) { return new Intl.DateTimeFormat("zh-CN", { month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit", hour12: false }).format(new Date(value)); }
function fullTime(value) { return value ? new Intl.DateTimeFormat("zh-CN", { dateStyle: "medium", timeStyle: "medium", hour12: false }).format(new Date(value)) : "—"; }
function userName(log) { return log.userNickname || log.userEmail || (log.userId ? `用户 #${log.userId}` : "匿名请求"); }
function statusClass(status) { return `s${Math.floor(status / 100)}`; }
function showToast(message) { elements.toast.textContent = message; elements.toast.hidden = false; clearTimeout(showToast.timer); showToast.timer = setTimeout(() => { elements.toast.hidden = true; }, 3200); }

async function api(path, options = {}) {
  const response = await fetch(`${API_BASE}${path}`, options);
  if (!response.ok) { let message = `请求失败（${response.status}）`; try { const body = await response.json(); message = body.detail || message; } catch (_) {} throw new Error(message); }
  return response.json();
}

function startedAfter() {
  const range = $("timeRange").value;
  if (range === "all") return null;
  const now = new Date();
  if (range === "today") { now.setHours(0, 0, 0, 0); return now.toISOString(); }
  return new Date(Date.now() - (range === "7d" ? 7 * 86400000 : 86400000)).toISOString();
}

function queryString(cursor) {
  const params = new URLSearchParams({ limit: "50", statusGroup: $("statusGroup").value });
  const values = { method: $("method").value, endpointId: elements.endpoint.value, user: $("userQuery").value.trim(), path: $("pathQuery").value.trim(), minDurationMs: $("minDuration").value };
  Object.entries(values).forEach(([key, value]) => { if (value) params.set(key, value); });
  const after = startedAfter(); if (after) params.set("startedAfter", after); if (cursor) params.set("cursor", cursor);
  return `?${params}`;
}

function renderRows() {
  elements.rows.innerHTML = state.logs.map((log, index) => `
    <tr data-index="${index}" tabindex="0" aria-label="查看 ${escapeHtml(log.endpointNameZh)} 请求详情">
      <td><span class="primary-line">${escapeHtml(formatTime(log.startedAt))}</span><span class="secondary-line mono">#${log.id}</span></td>
      <td><span class="primary-line">${escapeHtml(userName(log))}</span><span class="secondary-line">${log.userEmail ? escapeHtml(log.userEmail) : (log.userId ? `ID ${log.userId}` : "未登录")}</span></td>
      <td><span class="primary-line">${escapeHtml(log.endpointNameZh)}</span><span class="secondary-line"><b class="method">${escapeHtml(log.method)}</b>${escapeHtml(log.routeTemplate)}</span></td>
      <td><span class="status-pill ${statusClass(log.responseStatus)}">${log.responseStatus}</span></td>
      <td><span class="primary-line">${formatNumber(log.durationMs)} ms</span></td>
      <td class="row-action">›</td>
    </tr>`).join("");
  elements.rows.querySelectorAll("tr").forEach((row) => {
    const open = () => openDetail(state.logs[Number(row.dataset.index)]);
    row.addEventListener("click", open); row.addEventListener("keydown", (event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); open(); } });
  });
  elements.empty.hidden = state.logs.length !== 0;
  elements.resultSummary.textContent = state.logs.length ? `当前已加载 ${state.logs.length} 条记录` : "没有匹配的记录";
  elements.loadMore.hidden = !state.nextCursor;
}

async function loadLogs({ append = false } = {}) {
  if (state.loading) return; state.loading = true; elements.loading.hidden = append || state.logs.length > 0; elements.loadMore.disabled = true;
  try {
    const data = await api(queryString(append ? state.nextCursor : null));
    state.logs = append ? state.logs.concat(data.items) : data.items; state.nextCursor = data.nextCursor; renderRows();
    $("updatedAt").textContent = `更新于 ${new Date().toLocaleTimeString("zh-CN", { hour12: false })}`;
  } catch (error) { showToast(error.message); }
  finally { state.loading = false; elements.loading.hidden = true; elements.loadMore.disabled = false; }
}

async function loadStats() {
  try { const data = await api("/stats"); $("statTotal").textContent = formatNumber(data.totalRequests); $("stat4xx").textContent = formatNumber(data.clientErrorRequests); $("stat5xx").textContent = formatNumber(data.serverErrorRequests); $("statAverage").textContent = formatNumber(data.averageDurationMs); $("statP95").textContent = formatNumber(data.p95DurationMs); } catch (_) {}
}

async function loadEndpoints() {
  try { const data = await api("/endpoints"); elements.endpoint.innerHTML = '<option value="">全部接口</option>' + data.map((item) => `<option value="${item.id}">${escapeHtml(item.nameZh)} · ${escapeHtml(item.method)}</option>`).join(""); } catch (_) {}
}

function detailItem(label, value, wide = false, code = false) { return `<div class="detail-item${wide ? " wide" : ""}"><span>${escapeHtml(label)}</span>${code ? `<code>${escapeHtml(value ?? "—")}</code>` : `<strong>${escapeHtml(value ?? "—")}</strong>`}</div>`; }
function openDetail(log) {
  const query = Object.keys(log.queryParams || {}).length ? JSON.stringify(log.queryParams, null, 2) : "无查询参数";
  const error = [log.errorType, log.errorMessage].filter(Boolean).join(": ") || "无";
  elements.detail.innerHTML = `<section class="detail-hero"><span class="status-pill ${statusClass(log.responseStatus)}">HTTP ${log.responseStatus}</span><h3>${escapeHtml(log.endpointNameZh)}</h3><p class="mono">${escapeHtml(log.method)} ${escapeHtml(log.requestPath)}</p></section><section><p class="eyebrow">调用用户</p><div class="detail-grid">${detailItem("昵称", log.userNickname)}${detailItem("用户 ID", log.userId)}${detailItem("邮箱", log.userEmail, true)}</div></section><section><p class="eyebrow">请求信息</p><div class="detail-grid">${detailItem("中文接口", log.endpointNameZh)}${detailItem("业务模块", log.module)}${detailItem("请求方法", log.method)}${detailItem("响应状态", log.responseStatus)}${detailItem("接口模板", log.routeTemplate, true, true)}${detailItem("实际路径", log.requestPath, true, true)}${detailItem("请求 ID", log.requestId, true, true)}${detailItem("Trace ID", log.traceId, true, true)}${detailItem("查询参数", query, true, true)}</div></section><section><p class="eyebrow">性能与环境</p><div class="detail-grid">${detailItem("开始时间", fullTime(log.startedAt))}${detailItem("完成时间", fullTime(log.completedAt))}${detailItem("请求耗时", `${formatNumber(log.durationMs)} ms`)}${detailItem("客户端 IP", log.clientIp)}${detailItem("User Agent", log.userAgent, true, true)}${detailItem("错误", error, true, true)}</div></section>`;
  elements.drawer.classList.add("open"); elements.drawer.setAttribute("aria-hidden", "false"); elements.drawerBackdrop.hidden = false; document.body.style.overflow = "hidden";
}
function closeDetail() { elements.drawer.classList.remove("open"); elements.drawer.setAttribute("aria-hidden", "true"); elements.drawerBackdrop.hidden = true; document.body.style.overflow = ""; }
async function bootstrap() { await Promise.all([loadEndpoints(), loadStats(), loadLogs()]); }

elements.filterForm.addEventListener("submit", (event) => { event.preventDefault(); loadLogs(); });
$("resetButton").addEventListener("click", () => { elements.filterForm.reset(); loadLogs(); });
$("refreshButton").addEventListener("click", () => { loadStats(); loadLogs(); });
elements.loadMore.addEventListener("click", () => loadLogs({ append: true }));
$("closeDrawerButton").addEventListener("click", closeDetail); elements.drawerBackdrop.addEventListener("click", closeDetail);
document.addEventListener("keydown", (event) => { if (event.key === "Escape") closeDetail(); });

bootstrap();
