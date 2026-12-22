#!/usr/bin/env bash
set -euo pipefail

# gdUnit4's convenience wrapper passes tcp://127.0.0.1:0 to Godot, which is
# rejected by Godot 4.7. Use the command tool directly so local runs match CI.
godot_bin="${GODOT_BIN:-godot}"
test_data_dir="${SOUL_METER_TEST_DATA_DIR:-/tmp/soul-meter-godot-data}"
mkdir -p "$test_data_dir"
export XDG_DATA_HOME="$test_data_dir"
# The suites that write recorder sessions (test_weftlumin_panels, test_dev_console_commands,
# test_combat_lab_inert) read this variable directly and have no fallback: left unset, they
# write into the working directory (an untracked weftlumin-console/ in the repo root).
export SOUL_METER_TEST_DATA_DIR="$test_data_dir"
# Every fight draws fresh dice in play (owner 2026-11-02, item 33); suites keep seed 0 so
# their historical rolls stay put. A suite that needs other dice sets `FightDice.forced_seed`.
export SOUL_METER_FIXED_DICE="${SOUL_METER_FIXED_DICE:-1}"

# Some display backends emit errors before gdUnit4 starts when XDG_RUNTIME_DIR is
# absent. Give test runs a private, permission-correct runtime directory while
# respecting an explicit caller-provided location.
if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
	export XDG_RUNTIME_DIR="$test_data_dir/runtime"
	mkdir -p "$XDG_RUNTIME_DIR"
	chmod 700 "$XDG_RUNTIME_DIR"
fi

# The headless DisplayServer opens a 64x64 window, and Maaack's AppSettings
# applies whatever resolution player_config.cfg stores — on a fresh data dir
# (every CI run) that persists 64x64, crushing GUI layout and silently breaking
# pointer-position tests (red "Godot tests" since Wave R). Seed the design
# resolution so a fresh run lays out like a real windowed session; never
# clobber an existing config.
player_config_dir="$test_data_dir/godot/app_userdata/SoulMeter"
mkdir -p "$player_config_dir"
if [ ! -f "$player_config_dir/player_config.cfg" ]; then
	printf '[VideoSettings]\n\nScreenResolution=Vector2i(1920, 1080)\n' \
		> "$player_config_dir/player_config.cfg"
fi

test_args=("$@")
if [ "${#test_args[@]}" -eq 0 ]; then
	test_args=("-a" "test")
fi

# Visual QA suites wait for rendered frames and require Xvfb. Keep them out of
# whole-tree headless runs, but allow an explicit test/manual path to run.
manual_suite_requested=0
whole_test_tree_requested=0
for ((index = 0; index < ${#test_args[@]}; index++)); do
	if [[ "${test_args[$index]}" == test/manual* ]]; then
		manual_suite_requested=1
	fi
	if [ "${test_args[$index]}" = "-a" ] && [ "$((index + 1))" -lt "${#test_args[@]}" ]; then
		if [ "${test_args[$((index + 1))]}" = "test" ]; then
			whole_test_tree_requested=1
		fi
	fi
done
if [ "$whole_test_tree_requested" -eq 1 ] && [ "$manual_suite_requested" -eq 0 ]; then
	test_args+=("-i" "test/manual")
fi

# gdUnit4 walks a directory in the order the filesystem lists it, which differs between
# checkouts and CI runner images (three orders seen, 2026-12). Name the suites in sorted order
# instead, so a whole-tree run is the same run everywhere.
if [ "$whole_test_tree_requested" -eq 1 ]; then
	sorted_args=()
	for ((index = 0; index < ${#test_args[@]}; index++)); do
		if [ "${test_args[$index]}" = "-a" ] && [ "${test_args[$((index + 1))]:-}" = "test" ]; then
			while IFS= read -r suite; do
				sorted_args+=("-a" "res://$suite")
			done < <(find test -path test/manual -prune -o -name 'test_*.gd' -print | LC_ALL=C sort)
			index=$((index + 1))
		else
			sorted_args+=("${test_args[$index]}")
		fi
	done
	test_args=("${sorted_args[@]}")
	# gdUnit4 exits 0 when it finds no tests, so an empty list must fail here.
	if [[ " ${test_args[*]} " != *" res://test/"* ]]; then
		echo "scripts/test.sh: no test suites found under test/ (run from the repository root)" >&2
		exit 1
	fi
fi

godot_args=()
runner=()
if [ "${SOUL_METER_HEADLESS:-0}" = "1" ]; then
	godot_args+=("--headless")
	test_args+=("--ignoreHeadlessMode")
else
	runner=(xvfb-run -a)
fi

run_suites() {
	"$@" ${runner[@]+"${runner[@]}"} "$godot_bin" ${godot_args[@]+"${godot_args[@]}"} --path . \
		-s res://addons/gdUnit4/bin/GdUnitCmdTool.gd "${part_args[@]}"
}

if [ "$whole_test_tree_requested" -ne 1 ]; then
	part_args=("${test_args[@]}")
	run_suites
	exit
fi

# The whole tree runs as several engine processes, one after another. As one process it stalled
# on CI until the job's 60-minute limit three times (2026-12-21 and 22), and the log kept by
# GitHub did not say where. A part that stalls is stopped after its own limit and names the test
# it was in; every other part still runs. Same suites, same order.
parts="${SOUL_METER_TEST_PARTS:-6}"
part_timeout_s="${SOUL_METER_TEST_PART_TIMEOUT_S:-900}"
suites=()
other_args=()
for ((index = 0; index < ${#test_args[@]}; index++)); do
	if [ "${test_args[$index]}" = "-a" ]; then
		suites+=("${test_args[$((index + 1))]}")
		index=$((index + 1))
	else
		other_args+=("${test_args[$index]}")
	fi
done
part_log="$(mktemp -t soul-meter-part.XXXXXX.log)"
trap 'rm -f "$part_log"' EXIT
status=0
problems=()
per_part=$(((${#suites[@]} + parts - 1) / parts))
for ((first = 0; first < ${#suites[@]}; first += per_part)); do
	part=$((first / per_part + 1))
	part_args=()
	for suite in "${suites[@]:$first:$per_part}"; do
		part_args+=("-a" "$suite")
	done
	part_args+=(${other_args[@]+"${other_args[@]}"})
	echo "TEST PART $part: starts at ${suites[$first]}"
	part_status=0
	run_suites timeout -k 30 "$part_timeout_s" 2>&1 | tee "$part_log" || part_status=$?
	# gdUnit4 can exit 0 without having run anything; its summary line is the proof that it did.
	if [ "$part_status" -eq 0 ] && ! grep -aq "Overall Summary" "$part_log"; then
		part_status=1
		problems+=("part $part ended without a test summary")
	elif [ "$part_status" -eq 124 ] || [ "$part_status" -eq 137 ]; then
		last="$(grep -a "STARTED" "$part_log" | tail -n 1 || true)"
		problems+=("part $part was stopped (exit $part_status, limit ${part_timeout_s}s); last test started: ${last:-none}")
	elif [ "$part_status" -ne 0 ]; then
		problems+=("part $part failed (exit $part_status)")
	fi
	if [ "$status" -eq 0 ]; then
		status="$part_status"
	fi
done
for problem in ${problems[@]+"${problems[@]}"}; do
	echo "TEST TREE: $problem" >&2
done
exit "$status"
