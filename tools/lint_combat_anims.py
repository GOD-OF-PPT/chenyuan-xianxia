#!/usr/bin/env python3
"""TA-12 ② CI Data Lint for 《尘缘问道》 combat animations & SSOT timing.

Verifies:
1. SSOT schema integrity: 0 `hit_delay_sec` in `skills.json`, 0 `hit_u` or `hit_delay_sec` in `anim_clip_timing.json`.
2. Full `(actor, anim_state)` coverage across `characters.json`, `enemies.json`, `skills.json`, and core combat states (0 unmapped / 0 fallbacks).
3. CB-12 ② derived timing windows (`contact_u * clip_len / play_rate`) against `tools/qa_capture/combat_gate_thresholds.json`.
4. Multi-hit `contact_events` / `damage_splits` integrity (sums to 1.0, sorted ascending).
5. `.res` AnimationLibrary dead-clip & 60Hz foot-lock consistency via `tools/inspect_anim_libs.gd`.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
PROJECT_DIR = REPO_ROOT / "project"
TIMING_PATH = PROJECT_DIR / "data" / "anim_clip_timing.json"
SKILLS_PATH = PROJECT_DIR / "data" / "skills.json"
CHARS_PATH = PROJECT_DIR / "data" / "characters.json"
ENEMIES_PATH = PROJECT_DIR / "data" / "enemies.json"
THRESHOLDS_PATH = REPO_ROOT / "tools" / "qa_capture" / "combat_gate_thresholds.json"
INSPECT_GD = REPO_ROOT / "tools" / "inspect_anim_libs.gd"

# M2 preserved compatibility/showcase alias clips in gu_wuxia_anims.res (kept bit-for-bit per M2 quantitative gate)
ALLOWED_M2_ALIAS_CLIPS = {"wuxia/sword_slash", "wuxia/sword_slash_combo"}

# Roles that are allowed to share a skill from skills.json
SKILL_OWNER_BY_PREFIX = {
    "sk_gu_": ["gu_changqing"],
    "sk_shen_": ["shen_qinghe"],
    "sk_pei_": ["pei_zhao"],
    "sk_pet_fox_": ["pet_fire_fox"],
    "sk_pet_turtle_": ["pet_spirit_turtle"],
    "sk_enemy_rogue_": ["enemy_rogue_cultivator"],
    "sk_enemy_miasma_": ["enemy_miasma_shaman"],
    "sk_enemy_golem_": ["enemy_wood_golem"],
    "sk_boss_": ["boss_mist_wolf_king"],
    "ult_qinglian_": ["gu_changqing", "shen_qinghe"],
    "stunt_poxue_": ["gu_changqing", "pei_zhao"],
    "stunt_jingqing_": ["gu_changqing", "shen_qinghe", "pei_zhao"],
}

CORE_STATES_BY_ROLE = {
    "gu_changqing": ["attack_1", "attack_2", "attack_3", "cast_loop", "cast_release", "hit", "hit_heavy", "idle_combat"],
    "shen_qinghe": ["attack_1", "attack_2", "attack_3", "cast_loop", "cast_release", "hit", "hit_heavy", "idle_combat", "assist_lotus"],
    "pei_zhao": ["attack_1", "attack_2", "attack_3", "cast_loop", "cast_release", "hit", "hit_heavy", "idle_combat", "assist_slam"],
    "enemy_rogue_cultivator": ["attack_1", "attack_2", "cast_loop", "cast_release", "hit", "hit_heavy", "idle_combat"],
    "enemy_miasma_shaman": ["attack_1", "attack_2", "cast_loop", "cast_release", "hit", "hit_heavy", "idle_combat"],
    "enemy_wood_golem": ["attack_1", "attack_2", "cast_loop", "cast_release", "hit", "hit_heavy", "idle_combat"],
    "enemy_rot_wolf": ["attack_1", "attack_2", "hit", "hit_heavy"],
    "boss_mist_wolf_king": ["attack_1", "attack_2", "wolf_pounce_windup", "wolf_pounce", "wolf_roar_windup", "wolf_roar", "stagger", "hit", "hit_heavy"],
    "pet_fire_fox": ["attack_1", "attack_2", "fox_flare", "hit", "hit_heavy"],
    "pet_spirit_turtle": ["attack_1", "attack_2", "turtle_guard", "hit", "hit_heavy"],
}


def _load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def _find_godot_bin() -> str | None:
    cand = shutil.which("godot")
    if cand:
        return cand
    local_bin = Path.home() / ".local" / "bin" / "godot"
    if local_bin.exists():
        return str(local_bin)
    return None


def _run_godot_inspect() -> dict[str, Any]:
    godot = _find_godot_bin()
    if not godot:
        raise RuntimeError("Godot binary not found on PATH or ~/.local/bin/godot")
    scratch_root = Path.home() / ".gemini" / "jetski" / "scratch" / "lint_combat_anims"
    for sub in ("cfg", "data", "cache"):
        (scratch_root / sub).mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["XDG_CONFIG_HOME"] = str(scratch_root / "cfg")
    env["XDG_DATA_HOME"] = str(scratch_root / "data")
    env["XDG_CACHE_HOME"] = str(scratch_root / "cache")

    proc = subprocess.run(
        [godot, "--headless", "--path", str(PROJECT_DIR), "-s", str(INSPECT_GD)],
        capture_output=True,
        text=True,
        env=env,
        timeout=90,
        check=False,
    )
    out = proc.stdout
    s_idx = out.find("INSPECT_JSON_START")
    e_idx = out.find("INSPECT_JSON_END")
    if proc.returncode != 0 or s_idx < 0 or e_idx < 0:
        raise RuntimeError(
            f"inspect_anim_libs.gd failed (rc={proc.returncode}):\nSTDOUT:\n{out}\nSTDERR:\n{proc.stderr}"
        )
    raw = out[s_idx + len("INSPECT_JSON_START"):e_idx].strip()
    return json.loads(raw)


def _resolve_skill_owners(skill_id: str, char_skills: dict[str, set[str]], enemy_skills: dict[str, set[str]]) -> list[str]:
    owners: list[str] = []
    for role, sk_set in char_skills.items():
        if skill_id in sk_set and role not in owners:
            owners.append(role)
    for role, sk_set in enemy_skills.items():
        if skill_id in sk_set and role not in owners:
            owners.append(role)
    if owners:
        return owners
    for pref, roles in SKILL_OWNER_BY_PREFIX.items():
        if skill_id.startswith(pref):
            return list(roles)
    return []


def run_lint(skip_godot: bool = False) -> tuple[list[str], dict[str, Any]]:
    errors: list[str] = []
    timing = _load_json(TIMING_PATH)
    skills_doc = _load_json(SKILLS_PATH)
    chars_doc = _load_json(CHARS_PATH)
    enemies_doc = _load_json(ENEMIES_PATH)
    thresholds = _load_json(THRESHOLDS_PATH)
    windows = thresholds["G_C4_plus"]["windows_sec"]
    max_drift_mm = float(thresholds["G_C10"]["foot_lock_world_drift_max_mm"])

    # 1. SSOT schema integrity checks
    if int(timing.get("schema_version", 0)) < 3:
        errors.append(f"anim_clip_timing.json schema_version={timing.get('schema_version')} < 3")

    for role_k, role_v in timing.items():
        if not isinstance(role_v, dict):
            continue
        for st_k, st_v in role_v.items():
            if not isinstance(st_v, dict):
                continue
            if "hit_u" in st_v:
                errors.append(f"Legacy key 'hit_u' still present in anim_clip_timing.json: {role_k}.{st_k}")
            if "hit_delay_sec" in st_v:
                errors.append(f"Redundant key 'hit_delay_sec' present in anim_clip_timing.json: {role_k}.{st_k}")

    skills_list: list[dict[str, Any]] = skills_doc.get("skills", [])
    skills_by_id: dict[str, dict[str, Any]] = {}
    for sk in skills_list:
        sid = str(sk.get("id", ""))
        skills_by_id[sid] = sk
        if "hit_delay_sec" in sk:
            errors.append(f"Forbidden key 'hit_delay_sec' still present in skills.json: {sid}")
        if not str(sk.get("anim_state", "")).strip():
            errors.append(f"Missing 'anim_state' in skills.json: {sid}")

    # 2. Collect all (role, state) requirements from characters.json, enemies.json, skills.json, and core states
    char_skills: dict[str, set[str]] = {}
    for ch in chars_doc.get("characters", []):
        role = str(ch.get("sprite_id", ch.get("id", "")))
        s = char_skills.setdefault(role, set())
        if ch.get("default_treasure_skill"):
            s.add(str(ch["default_treasure_skill"]))
        for sp in (ch.get("specializations", {}) or {}).values():
            for sk_id in (sp.get("skill_bar", {}) or {}).values():
                if sk_id:
                    s.add(str(sk_id))
    for pet in chars_doc.get("pets", []):
        role = str(pet.get("sprite_id", pet.get("id", "")))
        s = char_skills.setdefault(role, set())
        for k in ("skill_1", "skill_2"):
            if pet.get(k):
                s.add(str(pet[k]))

    enemy_skills: dict[str, set[str]] = {}
    for en in enemies_doc.get("enemies", []):
        if en.get("is_training_dummy"):
            continue
        role = str(en.get("sprite_id", en.get("id", "")))
        s = enemy_skills.setdefault(role, set())
        for field in ("skills", "skills_p1", "skills_p2"):
            for sk_id in (en.get(field, []) or []):
                s.add(str(sk_id))

    required_pairs: set[tuple[str, str]] = set()
    for role, states in CORE_STATES_BY_ROLE.items():
        for st in states:
            required_pairs.add((role, st))

    for sid, sk in skills_by_id.items():
        owners = _resolve_skill_owners(sid, char_skills, enemy_skills)
        if not owners:
            errors.append(f"Could not resolve owner role(s) for skill '{sid}'")
            continue
        st = str(sk.get("anim_state", ""))
        cst = str(sk.get("cast_anim_state", ""))
        for role in owners:
            required_pairs.add((role, st))
            if cst:
                required_pairs.add((role, cst))

    # Map aliases for gu_changqing combo_1/2/3 <-> attack_1/2/3
    def _lookup_entry(role: str, state: str) -> dict[str, Any] | None:
        rdict = timing.get(role)
        if not isinstance(rdict, dict):
            return None
        if state in rdict and isinstance(rdict[state], dict):
            return rdict[state]
        if role == "gu_changqing" and state in ("attack_1", "attack_2", "attack_3"):
            alias = "combo_" + state.split("_")[1]
            if alias in rdict and isinstance(rdict[alias], dict):
                return rdict[alias]
        return None

    missing_pairs = 0
    for role, state in sorted(required_pairs):
        if _lookup_entry(role, state) is None:
            errors.append(f"Unmapped (actor, anim_state) in anim_clip_timing.json: ({role}, {state})")
            missing_pairs += 1

    # 3. Validate CB-12 ② timing windows & multi-hit damage_splits for ALL timing entries
    checked_timing_entries = 0
    referenced_clips: set[str] = set()
    for role_k, role_v in timing.items():
        if not isinstance(role_v, dict):
            continue
        for st_k, entry in role_v.items():
            if not isinstance(entry, dict):
                continue
            clip = str(entry.get("clip", ""))
            if clip:
                referenced_clips.add(clip)
            wclass = str(entry.get("window_class", ""))
            if wclass in ("loop", "recoil") or bool(entry.get("is_loop", False)):
                continue
            checked_timing_entries += 1
            clip_len = float(entry.get("clip_len", 0.0))
            play_rate = float(entry.get("play_rate", 1.0))
            contact_u = float(entry.get("contact_u", 0.0))
            if clip_len <= 0.0 or play_rate <= 0.0 or contact_u <= 0.0:
                errors.append(f"Invalid timing scalars for {role_k}.{st_k}: len={clip_len} rate={play_rate} contact_u={contact_u}")
                continue
            derived_sec = contact_u * clip_len / play_rate
            if wclass == "player_light":
                lo, hi = windows["player_light"]
                if not (lo - 1e-4 <= derived_sec <= hi + 1e-4):
                    errors.append(f"CB-12 window breach [{lo},{hi}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "player_heavy":
                lo, hi = windows["player_heavy"]
                if not (lo - 1e-4 <= derived_sec <= hi + 1e-4):
                    errors.append(f"CB-12 window breach [{lo},{hi}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "player_ult":
                lo, hi = windows["player_ult"]
                if not (lo - 1e-4 <= derived_sec <= hi + 1e-4):
                    errors.append(f"CB-12 window breach [{lo},{hi}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "enemy_normal":
                lo = float(windows["enemy_normal_min"])
                if derived_sec < lo - 1e-4:
                    errors.append(f"CB-12 window breach [>={lo}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "elite_heavy":
                lo = float(windows["elite_heavy_min"])
                if derived_sec < lo - 1e-4:
                    errors.append(f"CB-12 window breach [>={lo}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "boss_post_cast_windup":
                lo, hi = windows["boss_post_cast_windup"]
                if not (lo - 1e-4 <= derived_sec <= hi + 1e-4):
                    errors.append(f"CB-12 window breach [{lo},{hi}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "instant_snap":
                hi = float(windows["instant_snap_max"])
                if derived_sec > hi + 1e-4:
                    errors.append(f"CB-12 window breach [<={hi}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            elif wclass == "cast_release":
                lo, hi = windows["cast_release"]
                if not (lo - 1e-4 <= derived_sec <= hi + 1e-4):
                    errors.append(f"CB-12 window breach [{lo},{hi}] for {role_k}.{st_k}: {derived_sec:.3f}s")
            else:
                errors.append(f"Unknown window_class '{wclass}' for {role_k}.{st_k}")

            if "contact_events" in entry:
                cevs = entry["contact_events"]
                splits = entry.get("damage_splits", [])
                if not isinstance(cevs, list) or len(cevs) < 2:
                    errors.append(f"contact_events must have >=2 entries for {role_k}.{st_k}")
                elif cevs != sorted(cevs):
                    errors.append(f"contact_events not sorted ascending for {role_k}.{st_k}")
                if not isinstance(splits, list) or len(splits) != len(cevs):
                    errors.append(f"damage_splits length mismatch for {role_k}.{st_k}")
                elif abs(sum(float(x) for x in splits) - 1.0) > 0.002:
                    errors.append(f"damage_splits sum != 1.0 for {role_k}.{st_k}: {splits}")

    # 4. Inspect .res AnimationLibraries & 60Hz foot-lock + anatomical sanity via headless Godot
    dead_clips: list[str] = []
    missing_res_clips: list[str] = []
    foot_lock_failures: list[str] = []
    anatomy_failures: list[str] = []
    runtime_failures: list[str] = []
    runtime_states_checked = 0
    total_res_clips = 0
    max_observed_drift_mm = 0.0
    anat_limits = thresholds.get("anatomy_limits", {})
    anat_worst: dict[str, Any] = {
        "max_wrist_bend_deg": 0.0,
        "max_wrist_flex_deg": 0.0,
        "max_wrist_dev_deg": 0.0,
        "max_wrist_twist_deg": 0.0,
        "min_elbow_flex_deg": 180.0,
        "max_elbow_flex_deg": 0.0,
        "max_elbow_hinge_err_deg": 0.0,
        "max_knee_hinge_err_deg": 0.0,
        "max_knee_flex_deg": 0.0,
        "max_upper_arm_twist_deg": 0.0,
        "max_forearm_back_fold": 0.0,
        "max_thigh_twist_deg": 0.0,
        "max_hip_foot_yaw_delta_deg": 0.0,
        "max_neck_chest_yaw_deg": 0.0,
        "max_neck_chest_pitch_deg": 0.0,
        "max_thrust_blade_elevation_deg": 0.0,
        "min_elbow_torso_m": 9.0,
        "min_wrist_torso_m": 9.0,
        "max_locked_sole_skyward_deg": 0.0,
        "max_locked_toe_pitch_deg": 0.0,
        "max_finger_hyperext_deg": 0.0,
        "max_finger_joint_bend_deg": 0.0,
        "min_weapon_grip_inward_deg": 180.0,
    }
    runtime_worst: dict[str, Any] = {
        "max_upper_arm_twist_deg": 0.0,
        "max_elbow_hinge_err_deg": 0.0,
        "max_elbow_flex_deg": 0.0,
        "max_forearm_back_fold": 0.0,
        "max_wrist_bend_deg": 0.0,
    }

    if not skip_godot:
        insp = _run_godot_inspect()
        for err in insp.get("errors", []):
            errors.append(f"inspect_anim_libs: {err}")
        all_res_clips: dict[str, dict[str, Any]] = {}
        for _pref, clips_map in (insp.get("libraries", {}) or {}).items():
            for cname, cmeta in clips_map.items():
                all_res_clips[cname] = cmeta
        total_res_clips = len(all_res_clips)

        # Every non-quad clip referenced in anim_clip_timing.json must exist in .res
        for ref_c in sorted(referenced_clips):
            if ref_c.startswith("quad/"):
                continue
            if ref_c not in all_res_clips:
                missing_res_clips.append(ref_c)
                errors.append(f"Referenced clip missing from .res AnimationLibrary: {ref_c}")

        # Every clip in .res AnimationLibrary must be referenced (0 dead clips)
        for res_c in sorted(all_res_clips.keys()):
            if res_c not in referenced_clips and res_c not in ALLOWED_M2_ALIAS_CLIPS:
                dead_clips.append(res_c)
                errors.append(f"Dead/unreferenced clip in .res AnimationLibrary: {res_c}")

        # Check foot-lock drift consistency
        for chk in insp.get("foot_lock_checks", []):
            if chk.get("is_m2_preserved"):
                continue
            drift = float(chk.get("max_locked_drift_mm", 0.0))
            max_observed_drift_mm = max(max_observed_drift_mm, drift)
            if int(chk.get("locked_violations", 0)) > 0 or drift > max_drift_mm:
                foot_lock_failures.append(f"{chk['clip']} (max_drift={drift:.2f}mm > {max_drift_mm:.1f}mm)")
                errors.append(
                    f"G-C10 foot-lock consistency failure on {chk['clip']}: max_drift={drift:.2f}mm > {max_drift_mm:.1f}mm"
                )

        # Check 60Hz biomechanical / anatomical constraints:
        # - Wrist, 5-digit finger, 1-DOF elbow/knee hinge alignment, knee flexion, and combat arm biomechanics
        #   (upper_arm_twist, elbow_flex_max, forearm_back_fold) apply to ALL combat clips (including Gu M2 slash clips!).
        # - Only non-combat M2 locomotion/down clips (`wuxia/sword_run`, `wuxia/sword_down`) are exempted from forearm_back_fold.
        wb_lim = float(anat_limits.get("wrist_bend_max_deg", 30.0))
        wfl_lim = float(anat_limits.get("wrist_flex_max_deg", 28.0))
        wdv_lim = float(anat_limits.get("wrist_dev_max_deg", 22.0))
        wt_lim = float(anat_limits.get("wrist_twist_max_deg", 18.0))
        ef_min = float(anat_limits.get("elbow_flex_min_deg", 7.0))
        ef_max = float(anat_limits.get("elbow_flex_max_deg", 118.0))
        eh_lim = float(anat_limits.get("elbow_hinge_err_max_deg", 12.0))
        kh_lim = float(anat_limits.get("knee_hinge_err_max_deg", 12.0))
        kf_lim = float(anat_limits.get("knee_flex_max_deg", 142.0))
        uat_lim = float(anat_limits.get("upper_arm_twist_max_deg", 84.0))
        fbf_lim = float(anat_limits.get("forearm_back_fold_max", 0.28))
        rt_uat_lim = float(anat_limits.get("runtime_upper_arm_twist_max_deg", 84.0))
        rt_eh_lim = float(anat_limits.get("runtime_elbow_hinge_err_max_deg", 12.0))
        rt_ef_lim = float(anat_limits.get("runtime_elbow_flex_max_deg", 118.0))
        rt_fbf_lim = float(anat_limits.get("runtime_forearm_back_fold_max", 0.28))
        tht_lim = float(anat_limits.get("thigh_twist_max_deg", 50.0))
        hfy_lim = float(anat_limits.get("hip_foot_yaw_delta_max_deg", 54.0))
        ncy_lim = float(anat_limits.get("neck_chest_yaw_max_deg", 48.0))
        ncp_lim = float(anat_limits.get("neck_chest_pitch_max_deg", 34.0))
        tbe_lim = float(anat_limits.get("thrust_blade_elevation_max_deg", 24.0))
        ec_min = float(anat_limits.get("elbow_torso_clearance_min_m", 0.11))
        wc_min = float(anat_limits.get("wrist_torso_clearance_min_m", 0.095))
        sky_lim = float(anat_limits.get("locked_sole_skyward_max_deg", 8.0))
        toe_lim = float(anat_limits.get("locked_toe_pitch_max_deg", 12.0))
        fhyp_lim = float(anat_limits.get("finger_hyperext_max_deg", 15.0))
        fjb_lim = float(anat_limits.get("finger_joint_bend_max_deg", 65.0))
        grip_min = float(anat_limits.get("weapon_grip_inward_min_deg", 35.0))

        m2_non_combat_arm_exempt = {"wuxia/sword_run", "wuxia/sword_down"}

        for achk in insp.get("anatomy_checks", []):
            is_m2 = bool(achk.get("is_m2_preserved"))
            cn = str(achk["clip"])
            wb = float(achk.get("max_wrist_bend_deg", 0.0))
            wfl = float(achk.get("max_wrist_flex_deg", 0.0))
            wdv = float(achk.get("max_wrist_dev_deg", 0.0))
            wt = float(achk.get("max_wrist_twist_deg", 0.0))
            fhyp = float(achk.get("max_finger_hyperext_deg", 0.0))
            fjb = float(achk.get("max_finger_joint_bend_deg", 0.0))
            grip = achk.get("min_weapon_grip_inward_deg", None)
            eh = float(achk.get("max_elbow_hinge_err_deg", 0.0))
            kh = float(achk.get("max_knee_hinge_err_deg", 0.0))
            kf = float(achk.get("max_knee_flex_deg", 0.0))
            el_hi_all = float(achk.get("max_elbow_flex_deg", 0.0))
            uat_all = float(achk.get("max_upper_arm_twist_deg", 0.0))
            fbf_all = float(achk.get("max_forearm_back_fold", 0.0))

            anat_worst["max_wrist_bend_deg"] = max(anat_worst["max_wrist_bend_deg"], wb)
            anat_worst["max_wrist_flex_deg"] = max(anat_worst["max_wrist_flex_deg"], wfl)
            anat_worst["max_wrist_dev_deg"] = max(anat_worst["max_wrist_dev_deg"], wdv)
            anat_worst["max_wrist_twist_deg"] = max(anat_worst["max_wrist_twist_deg"], wt)
            anat_worst["max_finger_hyperext_deg"] = max(anat_worst["max_finger_hyperext_deg"], fhyp)
            anat_worst["max_finger_joint_bend_deg"] = max(anat_worst["max_finger_joint_bend_deg"], fjb)
            anat_worst["max_elbow_hinge_err_deg"] = max(anat_worst["max_elbow_hinge_err_deg"], eh)
            anat_worst["max_knee_hinge_err_deg"] = max(anat_worst["max_knee_hinge_err_deg"], kh)
            anat_worst["max_knee_flex_deg"] = max(anat_worst["max_knee_flex_deg"], kf)
            if grip is not None:
                anat_worst["min_weapon_grip_inward_deg"] = min(anat_worst["min_weapon_grip_inward_deg"], float(grip))

            clip_issues: list[str] = []
            if wb > wb_lim:
                clip_issues.append(f"wrist_bend={wb:.1f}deg>{wb_lim:.1f} ({achk.get('worst_wrist_bend')})")
            if wfl > wfl_lim:
                clip_issues.append(f"wrist_flex={wfl:.1f}deg>{wfl_lim:.1f} ({achk.get('worst_wrist_flex')})")
            if wdv > wdv_lim:
                clip_issues.append(f"wrist_dev={wdv:.1f}deg>{wdv_lim:.1f} ({achk.get('worst_wrist_dev')})")
            if wt > wt_lim:
                clip_issues.append(f"wrist_twist={wt:.1f}deg>{wt_lim:.1f} ({achk.get('worst_wrist_twist')})")
            if fhyp > fhyp_lim:
                clip_issues.append(f"finger_hyperext={fhyp:.1f}deg>{fhyp_lim:.1f} ({achk.get('worst_finger_hyperext')})")
            if fjb > fjb_lim:
                clip_issues.append(f"finger_joint_bend={fjb:.1f}deg>{fjb_lim:.1f} ({achk.get('worst_finger_joint')})")
            if grip is not None and float(grip) < grip_min:
                clip_issues.append(f"weapon_grip_inward={float(grip):.1f}deg<{grip_min:.1f}")
            if eh > eh_lim:
                clip_issues.append(f"elbow_hinge_err={eh:.1f}deg>{eh_lim:.1f} ({achk.get('worst_elbow_hinge')})")
            if kh > kh_lim:
                clip_issues.append(f"knee_hinge_err={kh:.1f}deg>{kh_lim:.1f} ({achk.get('worst_knee_hinge')})")
            if kf > kf_lim:
                clip_issues.append(f"knee_flex={kf:.1f}deg>{kf_lim:.1f}")

            # Enforce combat arm biomechanics across ALL combat clips (including M2 sword_slash_1/2/3/combo!)
            if cn not in m2_non_combat_arm_exempt:
                anat_worst["max_elbow_flex_deg"] = max(anat_worst["max_elbow_flex_deg"], el_hi_all)
                anat_worst["max_upper_arm_twist_deg"] = max(anat_worst["max_upper_arm_twist_deg"], uat_all)
                anat_worst["max_forearm_back_fold"] = max(anat_worst["max_forearm_back_fold"], fbf_all)
                if el_hi_all > ef_max:
                    clip_issues.append(f"elbow_flex_max={el_hi_all:.1f}deg>{ef_max:.1f}")
                if uat_all > uat_lim:
                    clip_issues.append(f"upper_arm_twist={uat_all:.1f}deg>{uat_lim:.1f}")
                if fbf_all > fbf_lim:
                    clip_issues.append(f"forearm_back_fold={fbf_all:.2f}>{fbf_lim:.2f} ({achk.get('worst_forearm_back_fold')})")

            if not is_m2:
                el_lo = float(achk.get("min_elbow_flex_deg", 180.0))
                tht = float(achk.get("max_thigh_twist_deg", 0.0))
                hfy = float(achk.get("max_hip_foot_yaw_delta_deg", 0.0))
                ncy = float(achk.get("max_neck_chest_yaw_deg", 0.0))
                ncp = float(achk.get("max_neck_chest_pitch_deg", 0.0))
                tbe = achk.get("contact_blade_elevation_deg", None)
                ec = float(achk.get("min_elbow_torso_m", 9.0))
                wc = float(achk.get("min_wrist_torso_m", 9.0))
                sky = float(achk.get("max_locked_sole_skyward_deg", 0.0))
                toe = float(achk.get("max_locked_toe_pitch_deg", 0.0))
                anat_worst["min_elbow_flex_deg"] = min(anat_worst["min_elbow_flex_deg"], el_lo)
                anat_worst["max_thigh_twist_deg"] = max(anat_worst["max_thigh_twist_deg"], tht)
                anat_worst["max_hip_foot_yaw_delta_deg"] = max(anat_worst["max_hip_foot_yaw_delta_deg"], hfy)
                anat_worst["max_neck_chest_yaw_deg"] = max(anat_worst["max_neck_chest_yaw_deg"], ncy)
                anat_worst["max_neck_chest_pitch_deg"] = max(anat_worst["max_neck_chest_pitch_deg"], ncp)
                if tbe is not None:
                    anat_worst["max_thrust_blade_elevation_deg"] = max(anat_worst["max_thrust_blade_elevation_deg"], abs(float(tbe)))
                anat_worst["min_elbow_torso_m"] = min(anat_worst["min_elbow_torso_m"], ec)
                anat_worst["min_wrist_torso_m"] = min(anat_worst["min_wrist_torso_m"], wc)
                anat_worst["max_locked_sole_skyward_deg"] = max(anat_worst["max_locked_sole_skyward_deg"], sky)
                anat_worst["max_locked_toe_pitch_deg"] = max(anat_worst["max_locked_toe_pitch_deg"], toe)
                if el_lo < ef_min:
                    clip_issues.append(f"elbow_flex_min={el_lo:.1f}deg<{ef_min:.1f}")
                if tht > tht_lim:
                    clip_issues.append(f"thigh_twist={tht:.1f}deg>{tht_lim:.1f}")
                if hfy > hfy_lim:
                    clip_issues.append(f"hip_foot_yaw_delta={hfy:.1f}deg>{hfy_lim:.1f}")
                if ncy > ncy_lim:
                    clip_issues.append(f"neck_chest_yaw={ncy:.1f}deg>{ncy_lim:.1f}")
                if ncp > ncp_lim:
                    clip_issues.append(f"neck_chest_pitch={ncp:.1f}deg>{ncp_lim:.1f}")
                if tbe is not None and abs(float(tbe)) > tbe_lim:
                    clip_issues.append(f"thrust_blade_elevation={float(tbe):.1f}deg (|elev|>{tbe_lim:.1f})")
                if ec < ec_min:
                    clip_issues.append(f"elbow_torso={ec:.3f}m<{ec_min:.2f}")
                if wc < wc_min:
                    clip_issues.append(f"wrist_torso={wc:.3f}m<{wc_min:.3f}")
                if sky > sky_lim:
                    clip_issues.append(f"sole_skyward={sky:.1f}deg>{sky_lim:.1f}")
                if toe > toe_lim:
                    clip_issues.append(f"toe_pitch={toe:.1f}deg>{toe_lim:.1f}")

            if clip_issues:
                msg = f"{cn}: " + "; ".join(clip_issues)
                anatomy_failures.append(msg)
                errors.append(f"Anatomy limit failure on {msg}")

        # Check live 60Hz TripoCharacterRig3D.step_rig() runtime checks (catches slew-lag / crossfade / spin defects!)
        rt_list = insp.get("runtime_checks", [])
        if not rt_list:
            errors.append("Missing runtime_checks from inspect_anim_libs.gd (live 60Hz step_rig verification required)")
        for rchk in rt_list:
            runtime_states_checked += 1
            rlabel = f"{rchk.get('role')}/{rchk.get('state')} ({rchk.get('clip')})"
            r_uat = float(rchk.get("max_upper_arm_twist_deg", 0.0))
            r_eh = float(rchk.get("max_elbow_hinge_err_deg", 0.0))
            r_ef = float(rchk.get("max_elbow_flex_deg", 0.0))
            r_fbf = float(rchk.get("max_forearm_back_fold", 0.0))
            r_wb = float(rchk.get("max_wrist_bend_deg", 0.0))
            runtime_worst["max_upper_arm_twist_deg"] = max(runtime_worst["max_upper_arm_twist_deg"], r_uat)
            runtime_worst["max_elbow_hinge_err_deg"] = max(runtime_worst["max_elbow_hinge_err_deg"], r_eh)
            runtime_worst["max_elbow_flex_deg"] = max(runtime_worst["max_elbow_flex_deg"], r_ef)
            runtime_worst["max_forearm_back_fold"] = max(runtime_worst["max_forearm_back_fold"], r_fbf)
            runtime_worst["max_wrist_bend_deg"] = max(runtime_worst["max_wrist_bend_deg"], r_wb)
            rt_issues: list[str] = []
            if r_uat > rt_uat_lim:
                rt_issues.append(f"rt_upper_arm_twist={r_uat:.1f}deg>{rt_uat_lim:.1f} ({rchk.get('worst_upper_arm_twist')})")
            if r_eh > rt_eh_lim:
                rt_issues.append(f"rt_elbow_hinge_err={r_eh:.1f}deg>{rt_eh_lim:.1f} ({rchk.get('worst_elbow_hinge')})")
            if r_ef > rt_ef_lim:
                rt_issues.append(f"rt_elbow_flex={r_ef:.1f}deg>{rt_ef_lim:.1f}")
            if r_fbf > rt_fbf_lim:
                rt_issues.append(f"rt_forearm_back_fold={r_fbf:.2f}>{rt_fbf_lim:.2f} ({rchk.get('worst_forearm_back_fold')})")
            if r_wb > wb_lim + 1.0:
                rt_issues.append(f"rt_wrist_bend={r_wb:.1f}deg>{wb_lim + 1.0:.1f}")
            if rt_issues:
                rmsg = f"{rlabel}: " + "; ".join(rt_issues)
                runtime_failures.append(rmsg)
                errors.append(f"Runtime 60Hz rig failure on {rmsg}")

    summary = {
        "skills_checked": len(skills_list),
        "required_role_state_pairs": len(required_pairs),
        "missing_pairs": missing_pairs,
        "timing_entries_checked": checked_timing_entries,
        "res_clips_total": total_res_clips,
        "missing_res_clips": missing_res_clips,
        "dead_clips": dead_clips,
        "max_locked_foot_drift_mm": round(max_observed_drift_mm, 2),
        "foot_lock_failures": foot_lock_failures,
        "anatomy_worst": anat_worst,
        "anatomy_failures": anatomy_failures,
        "runtime_states_checked": runtime_states_checked,
        "runtime_worst": runtime_worst,
        "runtime_failures": runtime_failures,
        "error_count": len(errors),
        "passed": len(errors) == 0,
    }
    return errors, summary


def main() -> int:
    parser = argparse.ArgumentParser(description="TA-12 ② Combat Animation SSOT & Data Lint")
    parser.add_argument("--skip-godot", action="store_true", help="Skip headless Godot .res inspection")
    parser.add_argument("--json", action="store_true", help="Print JSON summary")
    args = parser.parse_args()

    errors, summary = run_lint(skip_godot=args.skip_godot)
    if args.json:
        print(json.dumps({"summary": summary, "errors": errors}, ensure_ascii=False, indent=2))
    else:
        print("=== TA-12 ② Combat Animation Data Lint ===")
        print(json.dumps(summary, ensure_ascii=False, indent=2))
        if errors:
            print("\nERRORS:")
            for e in errors:
                print(f"  - {e}")
        else:
            print("\nLINT_COMBAT_ANIMS_ALL_PASSED")
    return 0 if not errors else 1


if __name__ == "__main__":
    sys.exit(main())
