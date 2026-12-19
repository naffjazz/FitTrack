// Calorie and macro math, ported from the iOS app's NutritionCalculator.
//
// References:
//  - BMR: Mifflin-St Jeor (1990).
//  - Loss ≤ ~1% body weight/week: Helms et al. 2014 (PMID 24864135).
//  - Gain 0.25–0.5%/week by experience: Iraki et al. 2019 (PMID 31247944).
//  - Protein 1.6–2.2 g/kg: Morton et al. 2018 (PMID 28698222); ISSN 2017 (PMID 28642676).
//  - Fat 20–35% of calories, ≥ 0.5 g/kg (Iraki 2019).
import { daysBetween, addDays, startOfDay, dateFromKey } from './units.js';

const toDate = (d) => (typeof d === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(d) ? dateFromKey(d) : new Date(d));

export const ACTIVITY = {
  sedentary: { label: 'Sedentary', detail: 'Desk job, little exercise', multiplier: 1.2 },
  light: { label: 'Lightly active', detail: 'Light exercise 1–3 days/week', multiplier: 1.375 },
  moderate: { label: 'Moderately active', detail: 'Moderate exercise 3–5 days/week', multiplier: 1.55 },
  active: { label: 'Very active', detail: 'Hard exercise 6–7 days/week', multiplier: 1.725 },
  veryActive: { label: 'Extremely active', detail: 'Physical job plus hard training', multiplier: 1.9 },
};

export const EXPERIENCE = {
  beginner: { label: 'Beginner', maxGainPercentPerWeek: 0.5 },
  intermediate: { label: 'Intermediate', maxGainPercentPerWeek: 0.375 },
  advanced: { label: 'Advanced', maxGainPercentPerWeek: 0.25 },
};

export const EQUIPMENT = { gym: 'Full gym', home: 'Home equipment', bodyweight: 'Bodyweight only' };
export const GOALS = { loseFat: 'Lose fat', maintain: 'Maintain', recomp: 'Recomp', gainMuscle: 'Build muscle' };
export const calorieFloor = (sex) => (sex === 'male' ? 1500 : 1200);

export const KCAL_PER_KG = 7700;
export const MAX_LOSS_PERCENT_PER_WEEK = 1.0;
export const RECOMP_DEFICIT = 0.1;

export function bmr({ sex, age, heightCm, weightKg }) {
  return 10 * weightKg + 6.25 * heightCm - 5 * age + (sex === 'male' ? 5 : -161);
}

export function suggestedGoalType(currentKg, goalKg) {
  const diff = goalKg - currentKg;
  if (diff <= -1) return 'loseFat';
  if (diff >= 1) return 'gainMuscle';
  return 'maintain';
}

/**
 * @param input {sex, age, heightCm, weightKg, goalWeightKg, targetDate, activity, experience, goalType}
 */
export function plan(input, today = new Date()) {
  const base = bmr(input);
  const tdee = base * ACTIVITY[input.activity].multiplier;
  const floor = calorieFloor(input.sex);

  const days = daysBetween(startOfDay(today), startOfDay(toDate(input.targetDate)));
  const targetDateInPast = days <= 0;
  const weeks = Math.max(days, 7) / 7;

  const weightDelta = input.goalWeightKg - input.weightKg;
  let requested = 0;
  let maxSafe = 0;
  let mismatch = false;
  let rawTarget = tdee;

  switch (input.goalType) {
    case 'loseFat':
      maxSafe = (input.weightKg * MAX_LOSS_PERCENT_PER_WEEK) / 100;
      if (weightDelta < 0) requested = weightDelta / weeks;
      else mismatch = true;
      rawTarget = tdee + (Math.max(requested, -maxSafe) * KCAL_PER_KG) / 7;
      break;
    case 'gainMuscle':
      maxSafe = (input.weightKg * EXPERIENCE[input.experience].maxGainPercentPerWeek) / 100;
      if (weightDelta > 0) requested = weightDelta / weeks;
      else mismatch = true;
      rawTarget = tdee + (Math.min(requested, maxSafe) * KCAL_PER_KG) / 7;
      break;
    case 'recomp':
      rawTarget = weightDelta < 0 ? tdee * (1 - RECOMP_DEFICIT) : tdee;
      break;
    default:
      rawTarget = tdee;
  }

  const floorApplied = rawTarget < floor;
  const target = Math.max(rawTarget, floor);
  const planned = ((target - tdee) * 7) / KCAL_PER_KG;

  const rateBased = input.goalType === 'loseFat' || input.goalType === 'gainMuscle';
  const rateCapped = rateBased && !mismatch && Math.abs(requested) > maxSafe + 1e-9;

  let suggestedTargetDate = null;
  if (rateBased && !mismatch && (rateCapped || floorApplied || targetDateInPast)) {
    const achievable = Math.abs(planned);
    if (achievable > 0.01) {
      const daysNeeded = Math.ceil((Math.abs(weightDelta) / achievable) * 7);
      suggestedTargetDate = addDays(startOfDay(today), daysNeeded);
    }
  }

  const calorieTarget = Math.round(target / 10) * 10;
  const macros = macroSplit(calorieTarget, input);

  return {
    bmr: base, tdee, calorieTarget, ...macros,
    requestedKgPerWeek: requested, plannedKgPerWeek: planned, maxSafeKgPerWeek: maxSafe,
    isRateCapped: rateCapped, calorieFloorApplied: floorApplied, suggestedTargetDate,
    goalDirectionMismatch: mismatch, targetDateInPast,
  };
}

export function macroSplit(calories, input) {
  let perKg;
  let refKg;
  switch (input.goalType) {
    case 'loseFat': perKg = 2.2; refKg = Math.min(input.weightKg, input.goalWeightKg); break;
    case 'recomp': perKg = 2.0; refKg = Math.min(input.weightKg, Math.max(input.goalWeightKg, input.weightKg * 0.9)); break;
    case 'gainMuscle': perKg = 1.8; refKg = input.weightKg; break;
    default: perKg = 1.6; refKg = input.weightKg;
  }
  const protein = Math.min(perKg * refKg, (calories * 0.4) / 4);
  const fatFloor = 0.5 * input.weightKg;
  let fat = Math.max((calories * 0.27) / 9, fatFloor);
  let carbs = (calories - protein * 4 - fat * 9) / 4;
  if (carbs < 50) {
    fat = Math.max(fatFloor, (calories - protein * 4 - 50 * 4) / 9);
    carbs = Math.max(0, (calories - protein * 4 - fat * 9) / 4);
  }
  return { proteinG: Math.round(protein), carbsG: Math.round(carbs), fatG: Math.round(fat) };
}

/** Recomputes and stores targets on a profile object. */
export function applyTargets(profile, today = new Date()) {
  const p = plan(profile, today);
  profile.bmr = p.bmr;
  profile.tdee = p.tdee;
  profile.calorieTarget = p.calorieTarget;
  profile.proteinTargetG = p.proteinG;
  profile.carbTargetG = p.carbsG;
  profile.fatTargetG = p.fatG;
  return profile;
}

export function suggestedMeal(date = new Date()) {
  const h = date.getHours();
  if (h >= 4 && h < 11) return 'breakfast';
  if (h >= 11 && h < 15) return 'lunch';
  if (h >= 17 && h < 22) return 'dinner';
  return 'snack';
}

export const MEALS = ['breakfast', 'lunch', 'dinner', 'snack'];
