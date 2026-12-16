extends SceneTree

## Runs every test suite and prints one line per suite plus a total.
##
##   godot --headless --path godot --script res://tests/run_all.gd
##   godot --headless --path godot --script res://tests/run_all.gd -- --only=card_look,theme
##
## Every suite runs in its own Godot process, because each suite ends the process with
## `get_tree().quit(code)` and an autoload left dirty by one suite must never leak into
## the next. Each process gets `--isolated-settings` (see `SettingsManager.ISOLATED_ARG`),
## so no suite reads or writes the developer's `settings.json`.
##
## Discovery is automatic: every `res://tests/test_*.tscn` is a suite. A suite that needs
## more than one process (the ENet tests: a host and a client) is declared in
## `MULTI_PROCESS`; every other suite runs as a single process with no extra arguments.
##
## Exit code: 0 when every suite passed, 1 otherwise. There is no CI: run this before and
## after every refactor step.

const TESTS_DIR: String = "res://tests"
## Seconds a suite may run before it is killed and reported as TIMEOUT.
const SUITE_TIMEOUT_SEC: float = 120.0
## Gap between launching the processes of one suite, so a host listens before its client joins.
const ROLE_STAGGER_MSEC: int = 400
const POLL_MSEC: int = 5

## Suites that run as several cooperating processes. Each entry is one run: a display
## name, the scene, and the user arguments of each process (launched in this order).
## Every process must exit 0 for the run to pass. Add a new multi-process suite here.
const MULTI_PROCESS: Array[Dictionary] = [
	{"name": "test_musicquiz_network", "scene": "test_musicquiz_network",
		"roles": [["--quiz-host"], ["--quiz-client"]]},
	{"name": "test_musicabanda_network", "scene": "test_musicabanda_network",
		"roles": [["--banda-host"], ["--banda-client"]]},
	{"name": "test_musicabanda_network (hardcore)", "scene": "test_musicabanda_network",
		"roles": [["--banda-host", "--banda-hardcore"], ["--banda-client", "--banda-hardcore"]]},
	{"name": "test_pause_sync", "scene": "test_pause_sync",
		"roles": [["--pause-host"], ["--pause-client"]]},
	{"name": "test_classic_network", "scene": "test_classic_network",
		"roles": [["--classic-host"], ["--classic-client"]]},
	{"name": "test_tape_drop_network", "scene": "test_tape_drop_network",
		"roles": [["--tape-host"], ["--tape-client"]]},
	{"name": "test_track_relay", "scene": "test_track_relay",
		"roles": [["--relay-host"], ["--relay-client"]]},
	{"name": "test_net_transport", "scene": "test_net_transport",
		"roles": [["--net-host"], ["--net-client"]]},
]

## Lines of a failing suite's output worth repeating in the summary.
const FAILURE_MARKERS: PackedStringArray = ["[FAIL]", "SCRIPT ERROR", "Parse Error", "FAILURES="]
const MAX_FAILURE_LINES: int = 8
## Last lines of a suite's output shown when it fails without a `[FAIL]` line.
const TAIL_LINES: int = 4
## Windows' STATUS_ACCESS_VIOLATION as a process exit code. About 1-2 % of Godot 4.7 processes
## end with it *after* the suite printed its result and quit, in engine teardown, with no
## backtrace and no `[FAIL]` (traced 2026-10-20: not the log file, the GDExtension or our threads).
## Such a run is retried once: a suite that crashes again, or prints a `[FAIL]`, still fails.
const EXIT_CRASH_CODE: int = -1073741819
## Output that fails a suite whatever its exit code.
const SCRIPT_ERROR_MARKERS: PackedStringArray = ["SCRIPT ERROR", "Parse Error"]


func _initialize() -> void:
	var only: PackedStringArray = _only_filter()
	var runs: Array[Dictionary] = _collect_runs(only)
	if runs.is_empty():
		print("[run_all] no suite matches the filter")
		quit(1)
		return

	var jobs: int = _jobs_count()
	print("[run_all] %d suite(s) (concurrency: %d)\n" % [runs.size(), jobs])
	var failed: Array[String] = []
	## Suites that passed only on their retry after a crash on exit.
	var retried: Array[String] = []
	var total_start: int = Time.get_ticks_msec()

	var parallel_runs: Array[Dictionary] = []
	var serial_runs: Array[Dictionary] = []
	for run: Dictionary in runs:
		if jobs > 1:
			parallel_runs.append(run)
		else:
			serial_runs.append(run)

	# 1. Parallel worker pool for single-process suites
	if not parallel_runs.is_empty():
		var pending: Array[Dictionary] = parallel_runs.duplicate()
		var active: Array[Dictionary] = []
		while not pending.is_empty() or not active.is_empty():
			while active.size() < jobs and not pending.is_empty():
				var run: Dictionary = pending.pop_front()
				var job: Dictionary = _launch_job(run)
				if job.is_empty():
					failed.append(run["name"])
					print("%-8s %-44s %6.1fs" % ["[FAIL]", run["name"], 0.0])
					print("           could not launch Godot")
				else:
					active.append(job)

			var still_active: Array[Dictionary] = []
			for job: Dictionary in active:
				_drain(job["procs"])
				var elapsed: float = (Time.get_ticks_msec() - job["start"]) / 1000.0
				if elapsed > SUITE_TIMEOUT_SEC:
					job["timed_out"] = true
					for info: Dictionary in job["procs"]:
						if OS.is_process_running(info["pid"]):
							OS.kill(info["pid"])

				if _any_running(job["procs"]):
					still_active.append(job)
				else:
					var result: Dictionary = _finish_job(job)
					var retry: Dictionary = _retry_of(job["run"], result)
					if not retry.is_empty():
						pending.push_front(retry)
						continue
					if result["passed"] and job["run"].get("retried", false):
						retried.append(job["run"]["name"])
					var status: String = "PASS" if result["passed"] else ("TIMEOUT" if result["timed_out"] else "FAIL")
					print("%-8s %-44s %6.1fs" % ["[" + status + "]", job["run"]["name"], result["seconds"]])
					if not result["passed"]:
						failed.append(job["run"]["name"])
						for line: String in result["failure_lines"]:
							print("           ", line)
			active = still_active
			if not active.is_empty():
				OS.delay_msec(POLL_MSEC)

	# 2. Sequential execution for multi-process ENet suites (or when jobs == 1)
	for run: Dictionary in serial_runs:
		var result: Dictionary = _run_suite(run)
		var retry: Dictionary = _retry_of(run, result)
		if not retry.is_empty():
			result = _run_suite(retry)
			if result["passed"]:
				retried.append(run["name"])
		var status: String = "PASS" if result["passed"] else ("TIMEOUT" if result["timed_out"] else "FAIL")
		print("%-8s %-44s %6.1fs" % ["[" + status + "]", run["name"], result["seconds"]])
		if not result["passed"]:
			failed.append(run["name"])
			for line: String in result["failure_lines"]:
				print("           ", line)

	var total_sec: float = (Time.get_ticks_msec() - total_start) / 1000.0
	print("\n[run_all] %d passed, %d failed, %.1fs" % [runs.size() - failed.size(), failed.size(), total_sec])
	if not retried.is_empty():
		print("[run_all] passed on retry after a crash on exit: ", ", ".join(PackedStringArray(retried)))
	if not failed.is_empty():
		print("[run_all] failed: ", ", ".join(PackedStringArray(failed)))
	quit(0 if failed.is_empty() else 1)


func _jobs_count() -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--jobs="):
			return maxi(1, int(arg.trim_prefix("--jobs=")))
		if arg.begins_with("-j"):
			return maxi(1, int(arg.trim_prefix("-j")))
	return maxi(1, mini(OS.get_processor_count() - 1, 4))


## `-- --only=a,b` keeps the suites whose name contains any of the given fragments.
func _only_filter() -> PackedStringArray:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return arg.trim_prefix("--only=").split(",", false)
	return PackedStringArray()


func _collect_runs(only: PackedStringArray) -> Array[Dictionary]:
	var multi_scenes: Dictionary = {}
	for spec: Dictionary in MULTI_PROCESS:
		multi_scenes[spec["scene"]] = true

	var runs: Array[Dictionary] = []
	var files: PackedStringArray = DirAccess.get_files_at(TESTS_DIR)
	files.sort()
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".tscn")):
			continue
		var scene: String = file.get_basename()
		if multi_scenes.has(scene):
			continue
		runs.append({"name": scene, "scene": scene, "roles": [[]]})
	runs.append_array(MULTI_PROCESS)

	if only.is_empty():
		return runs
	var kept: Array[Dictionary] = []
	for run: Dictionary in runs:
		for fragment: String in only:
			if String(run["name"]).contains(fragment):
				kept.append(run)
				break
	return kept


## Launches every process of one run.
func _launch_job(run: Dictionary) -> Dictionary:
	var start: int = Time.get_ticks_msec()
	var scene_path: String = "%s/%s.tscn" % [TESTS_DIR, run["scene"]]
	var procs: Array[Dictionary] = []
	for role: Array in run["roles"]:
		var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"), scene_path, "--", "--isolated-settings"]
		for extra: String in role:
			args.append(extra)
		var info: Dictionary = OS.execute_with_pipe(OS.get_executable_path(), args, false)
		if info.is_empty():
			return {}
		info["output"] = ""
		procs.append(info)
		if run["roles"].size() > 1:
			OS.delay_msec(ROLE_STAGGER_MSEC)
	return {
		"run": run,
		"start": start,
		"procs": procs,
		"timed_out": false
	}


## Drains remaining output, closes pipes, and packages the run result.
func _finish_job(job: Dictionary) -> Dictionary:
	_drain(job["procs"])
	var passed: bool = not job["timed_out"]
	var failure_lines: Array[String] = []
	var codes: Array[int] = []
	var tails: Array[String] = []
	for info: Dictionary in job["procs"]:
		var code: int = OS.get_process_exit_code(info["pid"])
		codes.append(code)
		if code != 0:
			passed = false
		var lines: PackedStringArray = String(info["output"]).strip_edges().split("\n")
		tails.append(" | ".join(lines.slice(maxi(0, lines.size() - TAIL_LINES))))
		# A script that fails to parse, or a check that crashes, can still end with exit 0 (the
		# remaining checks never run, so none fails): any script error fails the suite.
		for marker: String in SCRIPT_ERROR_MARKERS:
			if String(info["output"]).contains(marker):
				passed = false
		(info["stdio"] as FileAccess).close()
		(info["stderr"] as FileAccess).close()
		if passed:
			continue
		for line: String in String(info["output"]).split("\n"):
			var trimmed: String = line.strip_edges()
			for marker: String in FAILURE_MARKERS:
				if trimmed.contains(marker) and failure_lines.size() < MAX_FAILURE_LINES:
					failure_lines.append(trimmed)
					break
	# Only a crash with nothing else wrong may be retried (see EXIT_CRASH_CODE).
	var exit_crash: bool = not passed and not job["timed_out"] and failure_lines.is_empty() and codes.has(EXIT_CRASH_CODE)
	if not passed and failure_lines.is_empty() and not job["timed_out"]:
		failure_lines.append("exit code %s, no [FAIL] line printed; last output: %s" % [codes, " || ".join(PackedStringArray(tails))])
	return {
		"passed": passed,
		"timed_out": job["timed_out"],
		"exit_crash": exit_crash,
		"seconds": (Time.get_ticks_msec() - job["start"]) / 1000.0,
		"failure_lines": failure_lines
	}


## A run to try again after a crash on exit, or an empty Dictionary when it may not be retried.
func _retry_of(run: Dictionary, result: Dictionary) -> Dictionary:
	if not result["exit_crash"] or run.get("retried", false):
		return {}
	var again: Dictionary = run.duplicate()
	again["retried"] = true
	print("%-8s %-44s %6.1fs" % ["[RETRY]", run["name"], result["seconds"]])
	print("           crashed on exit (0xC0000005) with no [FAIL]: running it once more")
	return again


## Launches every process of one run, drains their output while they run, and kills
## them all on timeout. Pipes are drained continuously: a full pipe would block the child.
func _run_suite(run: Dictionary) -> Dictionary:
	var job: Dictionary = _launch_job(run)
	if job.is_empty():
		return {"passed": false, "timed_out": false, "seconds": 0.0, "failure_lines": ["could not launch Godot"]}
	while _any_running(job["procs"]):
		_drain(job["procs"])
		if (Time.get_ticks_msec() - job["start"]) / 1000.0 > SUITE_TIMEOUT_SEC:
			job["timed_out"] = true
			for info: Dictionary in job["procs"]:
				if OS.is_process_running(info["pid"]):
					OS.kill(info["pid"])
			break
		OS.delay_msec(POLL_MSEC)
	return _finish_job(job)


func _any_running(procs: Array[Dictionary]) -> bool:
	for info: Dictionary in procs:
		if OS.is_process_running(info["pid"]):
			return true
	return false


func _drain(procs: Array[Dictionary]) -> void:
	for info: Dictionary in procs:
		for key: String in ["stdio", "stderr"]:
			var pipe: FileAccess = info[key]
			var chunk: PackedByteArray = pipe.get_buffer(65536)
			while not chunk.is_empty():
				info["output"] += chunk.get_string_from_utf8()
				chunk = pipe.get_buffer(65536)
