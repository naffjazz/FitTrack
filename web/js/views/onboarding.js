// First-run setup: welcome, then the profile form with a live target preview.
import * as store from '../store.js';
import { formHTML, bindForm, DEFAULT_PROFILE } from './profile-form.js';
import { toast } from '../ui.js';

let step = 'welcome';
let draftBase = DEFAULT_PROFILE; // survives re-renders while the form is half filled

export function render(el) {
  if (step === 'welcome') {
    el.innerHTML = `
      <div style="text-align:center;padding:48px 8px 24px">
        <img src="icons/icon-192.png" alt="" width="96" height="96" style="border-radius:22px">
        <h1>FitTrack</h1>
        <p class="muted">Food, goals, workouts and weight in one place. Your data stays on this device.</p>
      </div>
      <div class="card stack">
        <div class="row"><span style="font-size:24px">🎯</span><div><b>Safe targets</b><div class="small muted">Calories and macros from your body and goal, never below a safe minimum.</div></div></div>
        <div class="row"><span style="font-size:24px">⚡️</span><div><b>Fast logging</b><div class="small muted">Favorites, recents, or describe a meal and let Claude estimate it.</div></div></div>
        <div class="row"><span style="font-size:24px">🏋️</span><div><b>Weekly plans</b><div class="small muted">A training plan from Claude that adjusts to how your week went.</div></div></div>
      </div>
      <button class="primary block" data-start>Get started</button>`;
    el.querySelector('[data-start]').onclick = () => { step = 'profile'; render(el); };
    return;
  }

  el.innerHTML = `
    <h1>Your profile</h1>
    <p class="muted">You can change any of this later in Settings.</p>
    <div data-form-host>${formHTML(draftBase)}</div>
    <button class="primary block" data-save disabled>Start tracking</button>
    <div style="height:24px"></div>`;
  const save = el.querySelector('[data-save]');
  const get = bindForm(el, draftBase, (ok) => { save.disabled = !ok; });
  el.addEventListener('input', () => {
    const { draft } = get();
    draftBase = { ...draft, age: Number.isFinite(draft.age) ? draft.age : '', goalType: draft.goalTypeChoice };
  });
  save.onclick = async () => {
    const { draft, errors } = get();
    if (errors.length) return toast(errors[0]);
    const { goalTypeChoice, ...profile } = draft;
    profile.goalTypeAuto = !goalTypeChoice;
    profile.createdAt = Date.now();
    await store.saveProfile(profile);
    await store.logWeight(profile.weightKg, new Date());
    step = 'welcome';
    draftBase = DEFAULT_PROFILE;
    location.hash = '#today';
  };
}
