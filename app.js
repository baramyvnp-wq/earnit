'use strict';

/* ---------------------------------------------------------------------
   Data model & persistence
--------------------------------------------------------------------- */
const STORAGE_KEY = 'earnit_data_v1';

function uid() {
  return Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
}

function todayISO(d = new Date()) {
  const tz = d.getTimezoneOffset() * 60000;
  return new Date(d.getTime() - tz).toISOString().slice(0, 10);
}

function defaultData() {
  return {
    version: 1,
    settings: {
      pointToKip: 1000, // 1 point = this many Kip
      currency: '₭'
    },
    activities: [
      { id: 'cardio', name: 'Cardio Session', category: 'fitness', unit: 'session', points: 15, icon: '🏃‍♂️' },
      { id: 'homeworkout', name: 'Home Workout', category: 'fitness', unit: 'session', points: 15, icon: '💪' },
      { id: 'running', name: 'Running', category: 'fitness', unit: 'km', points: 8, icon: '🏃' },
      { id: 'badminton', name: 'Badminton', category: 'fitness', unit: 'session', points: 20, icon: '🏸' },
      { id: 'reading', name: 'Reading', category: 'growth', unit: 'session', points: 10, icon: '📖' },
      { id: 'meditation', name: 'Meditation', category: 'growth', unit: 'session', points: 8, icon: '🧘' },
      { id: 'writing', name: 'Writing', category: 'growth', unit: 'session', points: 10, icon: '✍️' },
      { id: 'skill', name: 'Learning a Skill', category: 'growth', unit: 'session', points: 12, icon: '🎓' }
    ],
    rewards: [
      { id: 'latte', name: 'Latte', costKip: 50000, icon: '☕' },
      { id: 'snack', name: 'Favorite Snack', costKip: 20000, icon: '🍪' },
      { id: 'movie', name: 'Movie Night', costKip: 100000, icon: '🎬' }
    ],
    logs: [], // {id, kind:'earn'|'redeem'|'bonus', name, points, kip?, category?, timestamp}
    streak: { current: 0, best: 0, lastActiveDate: null, claimedMilestones: [] }
  };
}

let state = loadData();

function loadData() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return defaultData();
    const parsed = JSON.parse(raw);
    // shallow-merge with defaults to survive future added fields
    const base = defaultData();
    return {
      ...base,
      ...parsed,
      settings: { ...base.settings, ...(parsed.settings || {}) },
      streak: { ...base.streak, ...(parsed.streak || {}) }
    };
  } catch (e) {
    console.error('Failed to load data, resetting.', e);
    return defaultData();
  }
}

function saveData() {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
}

/* ---------------------------------------------------------------------
   Derived values
--------------------------------------------------------------------- */
function getBalance() {
  return state.logs.reduce((sum, l) => sum + l.points, 0);
}

function getTotalEarned() {
  return state.logs.reduce((sum, l) => sum + (l.points > 0 ? l.points : 0), 0);
}

const STREAK_MILESTONES = [3, 7, 14, 30, 60, 100];
function milestoneBonus(n) {
  return n * 3; // e.g. 3-day streak -> +9 pts, 7-day -> +21 pts
}

function getLevelInfo() {
  const total = getTotalEarned();
  let level = 1;
  let req = 100;
  let cum = 0;
  while (total >= cum + req) {
    cum += req;
    level++;
    req = Math.round(req * 1.25);
  }
  const into = total - cum;
  return { level, into, need: req, pct: Math.min(100, Math.round((into / req) * 100)) };
}

function pointsToKip(points) {
  return points * state.settings.pointToKip;
}

function kipToPoints(kip) {
  return Math.ceil(kip / state.settings.pointToKip);
}

/* ---------------------------------------------------------------------
   Actions
--------------------------------------------------------------------- */
function bumpStreak() {
  const today = todayISO();
  const s = state.streak;
  if (s.lastActiveDate === today) {
    return; // already counted today
  }
  const yesterday = todayISO(new Date(Date.now() - 86400000));
  if (s.lastActiveDate === yesterday) {
    s.current += 1;
  } else {
    s.current = 1;
    s.claimedMilestones = [];
  }
  s.lastActiveDate = today;
  s.best = Math.max(s.best, s.current);

  if (STREAK_MILESTONES.includes(s.current) && !s.claimedMilestones.includes(s.current)) {
    s.claimedMilestones.push(s.current);
    const bonus = milestoneBonus(s.current);
    state.logs.push({
      id: uid(),
      kind: 'bonus',
      name: `🔥 ${s.current}-day streak bonus!`,
      points: bonus,
      timestamp: Date.now()
    });
    toast(`🔥 ${s.current}-day streak! +${bonus} bonus pts`);
  }
}

function logActivity(activityId, quantity) {
  const act = state.activities.find(a => a.id === activityId);
  if (!act) return;
  const qty = Math.max(quantity, act.unit === 'km' ? 0.1 : 1);
  const points = Math.round(act.points * qty);
  state.logs.push({
    id: uid(),
    kind: 'earn',
    name: act.unit === 'km' ? `${act.name} (${qty}km)` : (qty > 1 ? `${act.name} x${qty}` : act.name),
    points,
    category: act.category,
    timestamp: Date.now()
  });
  bumpStreak();
  saveData();
  toast(`+${points} pts — ${act.name}`);
  render();
}

function redeemReward(rewardId) {
  const r = state.rewards.find(x => x.id === rewardId);
  if (!r) return;
  const cost = kipToPoints(r.costKip);
  if (getBalance() < cost) {
    toast(`Not enough points — need ${cost - getBalance()} more`);
    return;
  }
  state.logs.push({
    id: uid(),
    kind: 'redeem',
    name: r.name,
    points: -cost,
    kip: r.costKip,
    timestamp: Date.now()
  });
  saveData();
  toast(`🎉 Enjoy your ${r.name}!`);
  render();
}

function customRedeem(kipAmount) {
  const cost = kipToPoints(kipAmount);
  if (getBalance() < cost) {
    toast(`Not enough points — need ${cost - getBalance()} more`);
    return;
  }
  state.logs.push({
    id: uid(),
    kind: 'redeem',
    name: `Custom spend (${formatKip(kipAmount)})`,
    points: -cost,
    kip: kipAmount,
    timestamp: Date.now()
  });
  saveData();
  toast(`🎉 Enjoy! ${cost} pts spent`);
  render();
}

function addActivity(data) {
  state.activities.push({ id: uid(), ...data });
  saveData();
  render();
}

function updateActivity(id, patch) {
  const a = state.activities.find(x => x.id === id);
  if (a) Object.assign(a, patch);
  saveData();
  render();
}

function deleteActivity(id) {
  state.activities = state.activities.filter(x => x.id !== id);
  saveData();
  render();
}

function addReward(data) {
  state.rewards.push({ id: uid(), ...data });
  saveData();
  render();
}

function updateReward(id, patch) {
  const r = state.rewards.find(x => x.id === id);
  if (r) Object.assign(r, patch);
  saveData();
  render();
}

function deleteReward(id) {
  state.rewards = state.rewards.filter(x => x.id !== id);
  saveData();
  render();
}

function resetAllData() {
  state = defaultData();
  saveData();
  render();
}

function exportData() {
  const blob = new Blob([JSON.stringify(state, null, 2)], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = `earnit-backup-${todayISO()}.json`;
  a.click();
  URL.revokeObjectURL(url);
}

function importData(file) {
  const reader = new FileReader();
  reader.onload = () => {
    try {
      const parsed = JSON.parse(reader.result);
      if (!parsed.activities || !parsed.rewards || !parsed.logs) throw new Error('Invalid file');
      state = { ...defaultData(), ...parsed };
      saveData();
      render();
      toast('Backup restored ✅');
    } catch (e) {
      toast('Import failed: invalid backup file');
    }
  };
  reader.readAsText(file);
}

/* ---------------------------------------------------------------------
   Formatting helpers
--------------------------------------------------------------------- */
function formatKip(n) {
  return `${Math.round(n).toLocaleString()}${state.settings.currency}`;
}

function formatTime(ts) {
  const d = new Date(ts);
  const now = new Date();
  const sameDay = d.toDateString() === now.toDateString();
  const time = d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  if (sameDay) return `Today ${time}`;
  const yest = new Date(now); yest.setDate(now.getDate() - 1);
  if (d.toDateString() === yest.toDateString()) return `Yesterday ${time}`;
  return `${d.toLocaleDateString()} ${time}`;
}

let toastTimer = null;
function toast(msg) {
  const el = document.getElementById('toast');
  el.textContent = msg;
  el.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('show'), 2600);
}

/* ---------------------------------------------------------------------
   Rendering
--------------------------------------------------------------------- */
let currentView = 'home';

function render() {
  renderTopbar();
  if (currentView === 'home') renderHome();
  if (currentView === 'rewards') renderRewards();
  if (currentView === 'history') renderHistory();
  if (currentView === 'settings') renderSettings();
}

function renderTopbar() {
  document.getElementById('balance').textContent = getBalance().toLocaleString();
  const lvl = getLevelInfo();
  document.getElementById('level').textContent = lvl.level;
  document.getElementById('xpFill').style.width = lvl.pct + '%';
  document.getElementById('xpLabel').textContent = `${lvl.into}/${lvl.need} XP`;
  document.getElementById('streak').textContent = state.streak.current;
}

function activityCard(act) {
  return `
    <button class="activity-card cat-${act.category}" data-act="${act.id}">
      <span class="ac-icon">${act.icon}</span>
      <span class="ac-name">${act.name}</span>
      <span class="ac-points">+${act.points}${act.unit === 'km' ? '/km' : ''} pts</span>
    </button>`;
}

function renderHome() {
  const fitness = state.activities.filter(a => a.category === 'fitness');
  const growth = state.activities.filter(a => a.category === 'growth');
  document.getElementById('fitnessGrid').innerHTML = fitness.map(activityCard).join('');
  document.getElementById('growthGrid').innerHTML = growth.map(activityCard).join('');
}

function renderRewards() {
  const bal = getBalance();
  document.getElementById('rewardList').innerHTML = state.rewards.map(r => {
    const cost = kipToPoints(r.costKip);
    const can = bal >= cost;
    return `
      <div class="reward-card ${can ? 'unlocked' : 'locked'}">
        <span class="rc-icon">${r.icon || '🎁'}</span>
        <div class="rc-info">
          <div class="rc-name">${r.name}</div>
          <div class="rc-cost">${formatKip(r.costKip)} · ${cost} pts</div>
        </div>
        <button class="rc-redeem" data-redeem="${r.id}" ${can ? '' : 'disabled'}>${can ? 'Redeem' : 'Locked'}</button>
        <button class="rc-del" data-delreward="${r.id}" title="Delete">✕</button>
      </div>`;
  }).join('') || '<p class="empty">No rewards yet. Add one below.</p>';
}

function renderHistory() {
  const list = [...state.logs].sort((a, b) => b.timestamp - a.timestamp);
  document.getElementById('historyList').innerHTML = list.map(l => `
    <div class="hist-row ${l.kind}">
      <span class="hist-icon">${l.kind === 'redeem' ? '🎁' : l.kind === 'bonus' ? '🔥' : '✅'}</span>
      <div class="hist-info">
        <div class="hist-name">${l.name}</div>
        <div class="hist-time">${formatTime(l.timestamp)}</div>
      </div>
      <div class="hist-points ${l.points < 0 ? 'neg' : 'pos'}">${l.points > 0 ? '+' : ''}${l.points}</div>
    </div>
  `).join('') || '<p class="empty">No activity yet — go earn some points!</p>';
}

function renderSettings() {
  document.getElementById('rateInput').value = state.settings.pointToKip;
  document.getElementById('currencyInput').value = state.settings.currency;
  document.getElementById('activityManageList').innerHTML = state.activities.map(a => `
    <div class="manage-row">
      <span>${a.icon} ${a.name}</span>
      <input type="number" min="1" value="${a.points}" data-editpoints="${a.id}" class="manage-points">
      <button data-delact="${a.id}" class="manage-del">✕</button>
    </div>
  `).join('');
}

function switchView(view) {
  currentView = view;
  document.querySelectorAll('.view').forEach(v => v.classList.toggle('active', v.id === `view-${view}`));
  document.querySelectorAll('.nav-btn').forEach(b => b.classList.toggle('active', b.dataset.view === view));
  render();
}

/* ---------------------------------------------------------------------
   Modal helpers
--------------------------------------------------------------------- */
function openModal(html) {
  const root = document.getElementById('modalRoot');
  root.innerHTML = `<div class="modal-backdrop" id="modalBackdrop"><div class="modal">${html}</div></div>`;
  root.querySelector('#modalBackdrop').addEventListener('click', (e) => {
    if (e.target.id === 'modalBackdrop') closeModal();
  });
}
function closeModal() {
  document.getElementById('modalRoot').innerHTML = '';
}

function openLogModal(activityId) {
  const act = state.activities.find(a => a.id === activityId);
  if (!act) return;
  const isKm = act.unit === 'km';
  openModal(`
    <h3>${act.icon} ${act.name}</h3>
    <p class="modal-sub">${isKm ? `${act.points} pts per km` : `${act.points} pts per session`}</p>
    <label class="qty-label">${isKm ? 'Distance (km)' : 'Sessions'}</label>
    <div class="qty-row">
      <button id="qtyMinus" class="qty-btn">−</button>
      <input id="qtyInput" type="number" step="${isKm ? '0.1' : '1'}" min="${isKm ? '0.1' : '1'}" value="1">
      <button id="qtyPlus" class="qty-btn">+</button>
    </div>
    <p class="qty-preview">= <span id="qtyPreview">${act.points}</span> pts</p>
    <div class="modal-actions">
      <button class="btn-secondary" id="cancelLog">Cancel</button>
      <button class="btn-primary" id="confirmLog">Log it</button>
    </div>
  `);
  const input = document.getElementById('qtyInput');
  const preview = document.getElementById('qtyPreview');
  const step = isKm ? 0.1 : 1;
  const updatePreview = () => {
    const v = parseFloat(input.value) || 0;
    preview.textContent = Math.round(act.points * v);
  };
  document.getElementById('qtyMinus').onclick = () => { input.value = Math.max(step, (parseFloat(input.value) || 0) - step).toFixed(isKm ? 1 : 0); updatePreview(); };
  document.getElementById('qtyPlus').onclick = () => { input.value = ((parseFloat(input.value) || 0) + step).toFixed(isKm ? 1 : 0); updatePreview(); };
  input.oninput = updatePreview;
  document.getElementById('cancelLog').onclick = closeModal;
  document.getElementById('confirmLog').onclick = () => {
    const qty = parseFloat(input.value) || step;
    logActivity(activityId, qty);
    closeModal();
  };
}

function openAddActivityModal() {
  openModal(`
    <h3>Add Activity</h3>
    <label class="qty-label">Name</label>
    <input id="newActName" type="text" placeholder="e.g. Yoga">
    <label class="qty-label">Category</label>
    <select id="newActCat">
      <option value="fitness">Fitness</option>
      <option value="growth">Growth</option>
    </select>
    <label class="qty-label">Unit</label>
    <select id="newActUnit">
      <option value="session">Per session</option>
      <option value="km">Per km</option>
    </select>
    <label class="qty-label">Points</label>
    <input id="newActPoints" type="number" min="1" value="10">
    <div class="modal-actions">
      <button class="btn-secondary" id="cancelAct">Cancel</button>
      <button class="btn-primary" id="confirmAct">Add</button>
    </div>
  `);
  document.getElementById('cancelAct').onclick = closeModal;
  document.getElementById('confirmAct').onclick = () => {
    const name = document.getElementById('newActName').value.trim();
    if (!name) { toast('Enter a name'); return; }
    addActivity({
      name,
      category: document.getElementById('newActCat').value,
      unit: document.getElementById('newActUnit').value,
      points: parseInt(document.getElementById('newActPoints').value) || 10,
      icon: '⭐'
    });
    closeModal();
  };
}

function openAddRewardModal() {
  openModal(`
    <h3>Add Reward</h3>
    <label class="qty-label">Name</label>
    <input id="newRewName" type="text" placeholder="e.g. Bubble Tea">
    <label class="qty-label">Cost (${state.settings.currency})</label>
    <input id="newRewKip" type="number" min="0" value="20000">
    <label class="qty-label">Icon (emoji)</label>
    <input id="newRewIcon" type="text" value="🎁" maxlength="4">
    <div class="modal-actions">
      <button class="btn-secondary" id="cancelRew">Cancel</button>
      <button class="btn-primary" id="confirmRew">Add</button>
    </div>
  `);
  document.getElementById('cancelRew').onclick = closeModal;
  document.getElementById('confirmRew').onclick = () => {
    const name = document.getElementById('newRewName').value.trim();
    if (!name) { toast('Enter a name'); return; }
    addReward({
      name,
      costKip: parseFloat(document.getElementById('newRewKip').value) || 0,
      icon: document.getElementById('newRewIcon').value || '🎁'
    });
    closeModal();
  };
}

function openCustomRedeemModal() {
  openModal(`
    <h3>💸 Quick Redeem</h3>
    <p class="modal-sub">Enter any amount — see how many points it costs.</p>
    <label class="qty-label">Amount (${state.settings.currency})</label>
    <input id="customKip" type="number" min="0" value="10000">
    <p class="qty-preview">= <span id="customPreview">${kipToPoints(10000)}</span> pts · Balance: ${getBalance()} pts</p>
    <div class="modal-actions">
      <button class="btn-secondary" id="cancelCustom">Cancel</button>
      <button class="btn-primary" id="confirmCustom">Redeem</button>
    </div>
  `);
  const input = document.getElementById('customKip');
  const preview = document.getElementById('customPreview');
  input.oninput = () => { preview.textContent = kipToPoints(parseFloat(input.value) || 0); };
  document.getElementById('cancelCustom').onclick = closeModal;
  document.getElementById('confirmCustom').onclick = () => {
    const kip = parseFloat(input.value) || 0;
    if (kip <= 0) { toast('Enter a valid amount'); return; }
    customRedeem(kip);
    closeModal();
  };
}

function openResetConfirm() {
  openModal(`
    <h3>⚠️ Reset Everything?</h3>
    <p class="modal-sub">This deletes all points, history, activities and rewards. This cannot be undone. Consider exporting a backup first.</p>
    <div class="modal-actions">
      <button class="btn-secondary" id="cancelReset">Cancel</button>
      <button class="btn-danger" id="confirmReset">Reset</button>
    </div>
  `);
  document.getElementById('cancelReset').onclick = closeModal;
  document.getElementById('confirmReset').onclick = () => {
    resetAllData();
    closeModal();
    toast('All data reset');
  };
}

/* ---------------------------------------------------------------------
   Event wiring
--------------------------------------------------------------------- */
document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('.nav-btn').forEach(btn => {
    btn.addEventListener('click', () => switchView(btn.dataset.view));
  });

  document.getElementById('views').addEventListener('click', (e) => {
    const actBtn = e.target.closest('[data-act]');
    if (actBtn) { openLogModal(actBtn.dataset.act); return; }

    const redeemBtn = e.target.closest('[data-redeem]');
    if (redeemBtn) { redeemReward(redeemBtn.dataset.redeem); return; }

    const delRewBtn = e.target.closest('[data-delreward]');
    if (delRewBtn) { deleteReward(delRewBtn.dataset.delreward); return; }

    const delActBtn = e.target.closest('[data-delact]');
    if (delActBtn) { deleteActivity(delActBtn.dataset.delact); return; }

    if (e.target.id === 'addRewardBtn') openAddRewardModal();
    if (e.target.id === 'customRedeemBtn') openCustomRedeemModal();
    if (e.target.id === 'addActivityBtn') openAddActivityModal();
    if (e.target.id === 'exportBtn') exportData();
    if (e.target.id === 'resetBtn') openResetConfirm();
  });

  document.getElementById('views').addEventListener('change', (e) => {
    if (e.target.id === 'rateInput') {
      const v = parseFloat(e.target.value);
      if (v > 0) { state.settings.pointToKip = v; saveData(); render(); }
    }
    if (e.target.id === 'currencyInput') {
      state.settings.currency = e.target.value || '₭';
      saveData(); render();
    }
    if (e.target.id === 'importFile' && e.target.files[0]) {
      importData(e.target.files[0]);
    }
    if (e.target.dataset.editpoints) {
      const v = parseInt(e.target.value);
      if (v > 0) updateActivity(e.target.dataset.editpoints, { points: v });
    }
  });

  render();

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }
});
