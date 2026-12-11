extends SceneTree
## #663: the platform's frame floor. An empty window at the benchmark's size and settings, with
## nothing drawn and nothing processing, so the FR-904 report can separate what the game costs
## from what the machine and its display path cost per frame.
##   godot --path . --resolution 1920x1080 --disable-vsync --script res://tools/render_floor_probe.gd

const WARMUP_FRAMES := 120
const SAMPLE_FRAMES := 600


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for _frame: int in WARMUP_FRAMES:
		await process_frame
	var interval: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	for _frame: int in SAMPLE_FRAMES:
		var started := Time.get_ticks_usec()
		await process_frame
		interval.append((Time.get_ticks_usec() - started) / 1000.0)
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	print("RENDER_FLOOR " + JSON.stringify({
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"window_size": root.size,
		"interval_p50_ms": _percentile(interval, 0.5),
		"interval_p95_ms": _percentile(interval, 0.95),
		"render_cpu_p50_ms": _percentile(cpu, 0.5),
		"render_gpu_p50_ms": _percentile(gpu, 0.5),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
	}))
	quit(0)


func _percentile(values: Array[float], q: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return snappedf(float(sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]), 0.001)
