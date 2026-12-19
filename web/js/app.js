// Entry point: loads data, registers the service worker and routes between tabs.
import * as store from './store.js';
import { requestPersistence } from './db.js';
import { dayKey, weekdayNumber } from './units.js';
import { toast } from './ui.js';
import * as onboarding from './views/onboarding.js';
import * as today from './views/today.js';
import * as food from './views/food.js';
import * as workouts from './views/workouts.js';
import * as progress from './views/progress.js';
import * as settings from './views/settings.js';

const views = { today, food, workouts, progress, settings };
const main = document.getElementById('app');
const tabbar = document.getElementById('tabbar');

export function route() {
  const [tab = 'today', ...params] = location.hash.replace(/^#\/?/, '').split('/');
  return { tab: views[tab] ? tab : 'today', params };
}

/** Each render gets a new container, so listeners a view attaches never pile up across renders. */
function freshView() {
  const view = document.createElement('div');
  main.replaceChildren(view);
  return view;
}

let scheduled = false;
export function render() {
  if (scheduled) return;
  scheduled = true;
  requestAnimationFrame(() => {
    scheduled = false;
    if (!store.state.profile) {
      tabbar.hidden = true;
      onboarding.render(freshView());
      return;
    }
    tabbar.hidden = false;
    const { tab, params } = route();
    tabbar.querySelectorAll('a').forEach((a) => {
      if (a.dataset.tab === tab) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current');
    });
    views[tab].render(freshView(), params);
  });
}

window.addEventListener('hashchange', () => { render(); window.scrollTo(0, 0); });
// Coming back to the app only re-renders if the date rolled over, so half-typed forms survive app switching.
let renderedDay = dayKey();
document.addEventListener('visibilitychange', () => {
  if (document.hidden) return;
  if (dayKey() !== renderedDay) { renderedDay = dayKey(); render(); }
  checkReminder();
});
store.subscribe(render);

// ---- Workout reminder (works while the app is open or recently backgrounded) ----
async function checkReminder() {
  const p = store.state.profile;
  if (!p?.remindersEnabled) return;
  const now = new Date();
  const key = dayKey(now);
  const [h, m] = (p.reminderTime || '18:00').split(':').map(Number);
  const due = now.getHours() > h || (now.getHours() === h && now.getMinutes() >= m);
  const flag = `fittrack.reminded.${key}`;
  if (!due || !p.trainingWeekdays.includes(weekdayNumber(now)) || localStorage.getItem(flag)) return;
  if (store.workoutDone(store.dailyLog(key))) return;
  localStorage.setItem(flag, '1');
  toast('No workout logged yet today.', { label: 'Open', run: () => { location.hash = '#workouts'; } });
  if ('Notification' in window && Notification.permission === 'granted') {
    const reg = await navigator.serviceWorker?.getRegistration();
    const opts = { body: 'No workout logged yet today. Even a short session keeps your streak alive.', icon: 'icons/icon-192.png', tag: 'workout-reminder' };
    if (reg) reg.showNotification('Workout reminder', opts); else new Notification('Workout reminder', opts);
  }
}
setInterval(checkReminder, 60_000);

// ---- Service worker + update prompt ----
// Reload only when the user taps "Update" in the banner. The first install also fires
// controllerchange (clients.claim), and reloading then would wipe a half-filled form.
let updateRequested = false;

function registerServiceWorker() {
  if (!('serviceWorker' in navigator)) return;
  navigator.serviceWorker.register('./sw.js').then((reg) => {
    const banner = document.getElementById('update-banner');
    const showUpdate = (worker) => {
      banner.hidden = false;
      document.getElementById('update-btn').onclick = () => { updateRequested = true; worker.postMessage('skipWaiting'); };
    };
    if (reg.waiting && navigator.serviceWorker.controller) showUpdate(reg.waiting);
    reg.addEventListener('updatefound', () => {
      const w = reg.installing;
      w?.addEventListener('statechange', () => {
        if (w.state === 'installed' && navigator.serviceWorker.controller) showUpdate(w);
      });
    });
  }).catch((e) => console.warn('Service worker registration failed', e));
  navigator.serviceWorker.addEventListener('controllerchange', () => {
    if (updateRequested) { updateRequested = false; location.reload(); }
  });
}

async function start() {
  try {
    await store.load();
  } catch (e) {
    main.innerHTML = `<div class="empty"><p>Couldn't open the database.</p><p class="small">${e.message}</p></div>`;
    return;
  }
  if (store.state.profile) await store.refreshAllMet(dayKey());
  render();
  registerServiceWorker();
  requestPersistence();
  checkReminder();
}

start();
