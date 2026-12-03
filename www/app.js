'use strict';
const $=id=>document.getElementById(id);
let station=null,tab='simulation',data=null,dirty=false;
const heartbeatTrace = new URLSearchParams(window.location.search).get('heartbeatDiagnostics') === '1'
  ? startHeartbeatTrace() : null;

// Optional bounded browser trace for correlating polling with Python and MATLAB logs.
function startHeartbeatTrace() {
  const key = 'unitops-heartbeat-diagnostics';
  const limit = 300;
  const page = Date.now().toString(36) + '-' + Math.random().toString(36).slice(2).padEnd(1, '0');
  let events = [], sequence = 0, unsaved = false;
  try {
    const saved = JSON.parse(window.sessionStorage.getItem(key));
    if (Array.isArray(saved)) events = saved.slice(-limit);
  } catch (e) {}
  function add(event) {
    const now = performance.now();
    events.push({
      page, station, epoch_ms: Date.now(), monotonic_ms: now,
      visibility: document.visibilityState, ...event
    });
    if (events.length > limit) events.shift();
    unsaved = true;
    return now;
  }
  function save() {
    if (!unsaved) return;
    try {
      window.sessionStorage.setItem(key, JSON.stringify(events));
      unsaved = false;
    } catch (e) {}
  }
  window.unitOpsHeartbeatDiagnostics = () => events.slice();
  document.addEventListener('visibilitychange', () => { add({kind:'visibility'}); save(); });
  window.addEventListener('pagehide', () => { add({kind:'pagehide'}); save(); });
  window.addEventListener('pageshow', () => add({kind:'pageshow'}));
  window.addEventListener('offline', () => { add({kind:'offline'}); save(); });
  window.addEventListener('online', () => add({kind:'online'}));
  setInterval(save, 5000);
  add({kind:'page_start'});
  return {
    start(path) {
      const id = page + '-' + (++sequence);
      const stationAtStart = station;
      const started = add({kind:'request_start', request_id:id, path});
      return {
        id,
        finish(outcome, status) {
          add({
            kind:'request_end', request_id:id, path, outcome, status, station:stationAtStart,
            duration_ms:performance.now() - started
          });
        }
      };
    }
  };
}

// Send authenticated same-origin requests; attach correlation headers only to state polls.
async function req(path, payload) {
  let opts={cache:'no-store',credentials:'same-origin'};
  if(payload!==undefined){opts.method='POST';opts.headers={'Content-Type':'application/json'};opts.body=JSON.stringify(payload)}
  const trace = heartbeatTrace && (path === '/api/state' || path === '/api/me') && heartbeatTrace.start(path);
  if (trace && path === '/api/state') {
    opts.headers = {
      'X-UnitOps-Poll-Id': trace.id,
      'X-UnitOps-Page-Visibility': document.visibilityState
    };
  }
  let status = null, outcome = 'fetch_error';
  try {
    const response = await fetch(path, opts);
    status = response.status;
    outcome = 'json_error';
    const body = await response.json();
    outcome = 'http_error';
    if (!response.ok) throw Error(body.error || `HTTP ${status}`);
    outcome = path === '/api/state' && body && body.data == null ? 'waiting' : 'ok';
    return body;
  } finally {
    if (trace) trace.finish(outcome, status);
  }
}

const unavailable = '—';
const colors = {
  twin: '#66d3c4', measured: '#8fbaf6', setpoint: '#f2c980', derivative: '#eda4c0'
};
let connection = 'Connecting';

function format(value, decimals = 1) {
  return Number.isFinite(value) ? value.toFixed(decimals) : unavailable;
}

function setText(id, value) {
  const element = $(id);
  if (element.textContent !== value) element.textContent = value;
}

function indicator(id, label, tone = 'neutral') {
  setText(id, label);
  $(id).dataset.tone = tone;
}

function signal(id, value, on, off, offTone = 'neutral') {
  if (value === true || value === 1) indicator(id, on, 'good');
  else if (value === false || value === 0) indicator(id, off, offTone);
  else indicator(id, unavailable, 'unknown');
}

function showLab(on) {
  $('login-panel').hidden = on;
  $('lab-panel').hidden = !on;
  if (on) {
    setText('station-heading', 'Station ' + station);
    updateExportLink();
    render();
  }
}

async function login() {
  try {
    if (!/^[0-9]{6}$/.test($('station-code').value)) {
      setText('login-error', 'Enter your 6-digit station code');
      return;
    }
    let r = await req('/api/login', {
      station: parseInt($('station-choice').value, 10), code: $('station-code').value
    });
    station = r.station;
    data = null;
    connection = 'Connecting';
    dirty = false;
    $('station-code').value = '';
    setText('login-error', '');
    showLab(true);
    await refresh();
  } catch (e) {
    setText('login-error', e.message);
  }
}

async function logout() {
  await req('/api/logout', {});
  station = null;
  data = null;
  connection = 'Connecting';
  setText('command-message', '');
  setText('system-message', '');
  showLab(false);
}

async function cmd(command, extra = {}) {
  const message = $('command-message');
  try {
    let res = await req('/api/command', {command, ...extra});
    message.classList.remove('error');
    setText('command-message', res.message || 'Command accepted');
    setTimeout(refresh, 450);
  } catch (e) {
    message.classList.add('error');
    setText('command-message', 'Command error: ' + e.message);
  }
}

async function saveSettings(model){let ids=model?['gain','tau','deadtime','window']:['sp','kp','ki','kd'];let keys=model?['gain','tau','deadtime','window']:['setpoint','kp','ki','kd'];let v={};for(let i=0;i<keys.length;i++)v[keys[i]]=Number($(ids[i]).value);dirty=false;await cmd('settings',{values:v})}

// Switch presentation mode without resetting the shared station controller.
function switchTab(next) {
  tab = next;
  const live = tab === 'live';
  const tuning = tab === 'tuning';
  document.querySelectorAll('.tab').forEach(el => {
    const selected = el.dataset.tab === next;
    el.classList.toggle('active', selected);
    el.setAttribute('aria-pressed', String(selected));
  });
  $('lab-panel').dataset.mode = tab;
  $('sim-controls').hidden = tab !== 'simulation';
  $('live-controls').hidden = !live;
  $('tuning-controls').hidden = !tuning;
  $('model-panel').hidden = live;
  $('input-row').hidden = !live;
  $('arm-row').hidden = !live;
  $('disturbance-row').hidden = live;
  $('physical-output').hidden = live;
  $('derivative-legend').hidden = !live;
  setText('mode-title', live ? 'LIVE EXPERIMENT' : 'DIGITAL TWIN');
  setText('mode-detail', live ? 'PHYSICAL SYSTEM' : 'SIMULATION');
  setText('temperature-label', live ? 'WIKA temperature input' : 'Simulated vessel');
  setText('heater-label', live ? 'Heater request' : 'Model heat demand');
  setText('do-sub', live ? 'ADAM-6050 logic readback' : 'Simulation');
  setText('loop-output', live ? 'SSR / heater' : 'Model heater');
  setText('run-label', live ? 'Live PID' : 'Simulation');
  $('selected-trace').className = live ? 'trace measured' : 'trace twin';
  $('other-trace').className = live ? 'trace twin' : 'trace measured';
  setText('selected-trace-label', live ? 'WIKA input' : 'Digital Twin');
  setText('other-trace-label', live ? 'Digital Twin' : 'WIKA input');
  updateExportLink();
  render();
}

// Fetch the station snapshot; discard a response if the selected station changed.
async function refresh() {
  if (!station) return;
  const requestedStation = station;
  try {
    let r = await req('/api/state');
    if (station !== requestedStation) return;
    data = r.data;
    connection = data ? 'Connected' : 'Waiting for MATLAB';
    render();
  } catch (e) {
    if (station !== requestedStation) return;
    connection = 'Disconnected';
    render();
    setText('system-message', e.message);
  }
}

function updateExportLink(){
 const link=$('export-link');
 if(!link) return;
 const mode=(tab==='live')?'live':'simulation';
 link.href='/api/export.csv?mode='+mode;
 link.textContent=(mode==='live')?'Export live experiment CSV':'Export digital twin CSV';
}

function elapsed(seconds) {
  if (!Number.isFinite(seconds)) return unavailable;
  const whole = Math.floor(seconds);
  return [Math.floor(whole / 3600), Math.floor(whole / 60) % 60, whole % 60]
    .map(part => String(part).padStart(2, '0')).join(':');
}

// Show current values only for fresh controller state; keep the last trend for context.
function render() {
  const live = tab === 'live';
  const connected = connection === 'Connected' && data;
  const online = connected && data.engine_online === true;
  const snapshot = data || {};
  const fresh = online ? snapshot : {};
  const controller = connected ? (online ? 'MATLAB online' : 'MATLAB offline / stale') : connection;
  indicator('bridge-status', controller, online ? 'good' : 'warn');

  setText('temperature', format(live ? (fresh.live_ok ? fresh.measured_c : null) : fresh.sim_temp));
  setText('setpoint-card', format(fresh.setpoint));
  setText('duty', format(live ? fresh.live_duty : fresh.sim_duty));
  const heatDemand = online && Number.isFinite(fresh.sim_duty) && typeof fresh.sim_running === 'boolean'
    ? fresh.sim_running && fresh.sim_duty > 0 : undefined;
  const heaterRequest = live ? fresh.do_request : heatDemand;
  signal('heater-state', heaterRequest, 'ON', 'OFF');
  if (live) {
    signal('do-state', fresh.do_readback, 'ON', 'OFF');
  } else {
    indicator('do-state', 'N/A', 'unknown');
  }
  $('process-panel').dataset.request = heaterRequest === true || heaterRequest === 1 ? 'on' : 'idle';
  setText('loop-controller', (fresh.control_mode || 'PID') + ' controller');

  const running = live ? fresh.live_running : fresh.sim_running;
  signal('run-state', running, 'RUNNING', live ? 'STOPPED' : 'PAUSED');
  signal('input-state', fresh.live_ok, 'VALID', 'CHECK INPUT', 'warn');
  signal('arm-state', fresh.output_armed, 'ARMED', 'DISARMED');
  signal('disturbance-state', Number.isFinite(fresh.cool_disturbance) ? fresh.cool_disturbance !== 0 : undefined, 'ON', 'OFF');

  const matrix = Array.isArray(snapshot.history) ? snapshot.history : [];
  const samples = matrix.filter(row => Array.isArray(row) && row.length >= 8).slice(-250);
  const latest = samples[samples.length - 1];
  setText('run-elapsed', elapsed(online && latest ? latest[live ? 8 : 0] : null));
  setText('trend-status', samples.length
    ? (online ? 'Latest ' + samples.length + ' samples' : 'Last available samples')
    : 'Waiting for data');

  renderAcquisition(snapshot, online, connected);
  $('live-start').disabled = !online || !snapshot.live_ok || !snapshot.live_setpoint_ok || snapshot.live_running;
  $('live-stop').disabled = !online;
  if (data && !dirty) {
    const mapping = {sp:'setpoint', kp:'kp', ki:'ki', kd:'kd', gain:'gain', tau:'tau', deadtime:'deadtime', window:'window'};
    for (const [id, key] of Object.entries(mapping)) {
      const input = $(id);
      if (document.activeElement !== input) input.value = snapshot[key];
    }
  }

  const twinTrace = {idx:1, color:colors.twin};
  const liveTrace = {idx:2, color:colors.measured};
  draw('temperature-chart', samples, [
    live ? twinTrace : liveTrace,
    {...(live ? liveTrace : twinTrace), width:2.5},
    {idx:3, color:colors.setpoint, dashed:true}
  ], '°C');
  draw('pid-chart', samples, [
    {idx:live ? 5 : 4, color:colors.twin},
    {idx:live ? 9 : 6, color:colors.measured},
    {idx:live ? 10 : 7, color:colors.setpoint},
    ...(live ? [{idx:11, color:colors.derivative}] : [])
  ], '%');
}

// Present sensor validity, logical readback and instructor arming separately.
function renderAcquisition(snapshot, online, connected) {
  const channel = Number.isInteger(snapshot.ai_channel) ? 'ADAM-6024 AI' + snapshot.ai_channel : 'ADAM-6024';
  setText('acquisition-note', channel + ' · ' + (online
    ? (snapshot.live_ok ? 'Input valid' : 'Check sensor / DAQ') : 'Current input unavailable'));
  setText('readings', online ? [
    'Transmitter current: ' + format(snapshot.current_ma, 3) + ' mA',
    'Control: ' + (snapshot.control_mode || 'PID'),
    'Live PID: ' + (snapshot.live_running ? 'RUNNING' : 'STOPPED'),
    'Twin: ' + (snapshot.sim_running ? 'RUNNING' : 'PAUSED')
  ].join('  |  ') : unavailable);
  signal('physical-readback', online ? snapshot.do_readback : undefined, 'ON', 'OFF');
  setText('daq-details', online
    ? [snapshot.daq_message, snapshot.calibration_note].filter(Boolean).join(' · ') : '');
  if (connection !== 'Disconnected') {
    let message = '';
    if (connected && !online) {
      message = 'Central MATLAB controller is not updating. Current readings are unavailable.';
      if (snapshot.fault) message += ' Last controller fault: ' + snapshot.fault;
    } else if (online) {
      message = snapshot.fault ? 'Controller: ' + snapshot.fault : '';
    }
    setText('system-message', message);
  }
  const hardware = online ? (snapshot.output_armed
    ? 'Instructor armed DO' + snapshot.output_channel + '. MATLAB may command its SSR.'
    : 'DO' + snapshot.output_channel + ' is disarmed. Measurements and calculated PID remain available.')
    + ' Live setpoint must be below the instructor software trip (' + format(snapshot.software_trip_c) + ' °C).'
    : 'The instructor controls station arming.';
  setText('hardware-mode', hardware);
}

// Plot recent samples on a device-pixel-scaled canvas; gaps represent missing values.
function draw(id, rows, series, unit) {
  const canvas = $(id);
  const w = canvas.clientWidth;
  const h = canvas.clientHeight;
  if (!w || !h) return;
  const scale = window.devicePixelRatio || 1;
  const width = Math.round(w * scale);
  const height = Math.round(h * scale);
  if (canvas.width !== width) canvas.width = width;
  if (canvas.height !== height) canvas.height = height;

  const ctx = canvas.getContext('2d');
  ctx.setTransform(width / w, 0, 0, height / h, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const left = 48, right = w - 14, top = 15, bottom = h - 36;
  const values = [];
  for (const row of rows) {
    for (const trace of series) {
      if (Number.isFinite(row[trace.idx])) values.push(row[trace.idx]);
    }
  }
  let lo = values.length ? Math.min(...values) : 0;
  let hi = values.length ? Math.max(...values) : 100;
  const padding = Math.max(2, (hi - lo) * .12);
  lo -= padding;
  hi += padding;

  ctx.font = '11px Consolas, monospace';
  ctx.fillStyle = '#c1d4de';
  ctx.strokeStyle = '#36515f';
  ctx.lineWidth = 1;
  ctx.setLineDash([]);
  ctx.textAlign = 'right';
  const decimals = hi - lo < 20 ? 1 : 0;
  for (let k = 0; k <= 4; k++) {
    const y = top + (bottom - top) * k / 4;
    ctx.beginPath();
    ctx.moveTo(left, y);
    ctx.lineTo(right, y);
    ctx.stroke();
    ctx.fillText((hi - (hi - lo) * k / 4).toFixed(decimals), left - 6, y + 4, left - 8);
  }
  ctx.textAlign = 'center';
  const ticks = rows.length >= 5 ? 5 : rows.length;
  const sampleX = index => left + index * (right - left) / Math.max(1, rows.length - 1);
  for (let k = 0; k < ticks; k++) {
    const index = Math.round(k * (rows.length - 1) / Math.max(1, ticks - 1));
    const x = sampleX(index);
    ctx.beginPath();
    ctx.moveTo(x, top);
    ctx.lineTo(x, bottom);
    ctx.stroke();
    ctx.fillText(String(index + 1), x, bottom + 14);
  }
  ctx.fillText('Samples in view', (left + right) / 2, h - 6);

  for (const trace of series) {
    ctx.strokeStyle = trace.color;
    ctx.fillStyle = trace.color;
    ctx.lineWidth = trace.width || 1.8;
    ctx.setLineDash(trace.dashed ? [6, 4] : []);
    ctx.beginPath();
    let started = false;
    const points = [];
    for (let i = 0; i < rows.length; i++) {
      const value = rows[i][trace.idx];
      if (!Number.isFinite(value)) {
        started = false;
        continue;
      }
      const x = sampleX(i);
      const y = top + (hi - value) * (bottom - top) / (hi - lo);
      points.push([x, y]);
      if (started) ctx.lineTo(x, y);
      else ctx.moveTo(x, y);
      started = true;
    }
    ctx.stroke();
    if (points.length === 1) {
      const [x, y] = points[0];
      ctx.fillRect(x - 2, y - 2, 4, 4);
    }
  }
  ctx.textAlign = 'left';
  ctx.fillStyle = '#c1d4de';
  ctx.fillText(unit, 4, 10);
  if (!values.length) {
    ctx.textAlign = 'center';
    ctx.fillText('Waiting for samples', (left + right) / 2, (top + bottom) / 2);
  }
}

// Redraw trend canvases when the browser viewport changes.
window.addEventListener('resize', () => {
  if (station) render();
});

$('login-btn').onclick=login;$('station-code').addEventListener('keydown',e=>{if(e.key==='Enter')login()});$('logout').onclick=logout;$('apply').onclick=()=>saveSettings(false);$('apply-model').onclick=()=>saveSettings(true);$('sim-start').onclick=()=>cmd('start_sim');$('sim-pause').onclick=()=>cmd('pause_sim');$('sim-reset').onclick=()=>cmd('reset_sim');$('disturb').onclick=()=>cmd('cooling_disturbance');$('live-start').onclick=()=>cmd('start_live');$('live-stop').onclick=()=>cmd('stop_live');$('tune-apply').onclick=()=>cmd('set_tuning',{method:$('method').value});
document.querySelectorAll('.tab').forEach(t=>t.onclick=()=>switchTab(t.dataset.tab));for(let id of ['sp','kp','ki','kd','gain','tau','deadtime','window'])$(id).addEventListener('input',()=>{dirty=true});
(async()=>{try{let a=await req('/api/me');if(a.station){station=a.station;showLab(true);await refresh()}}catch(e){}setInterval(refresh,1200)})();


