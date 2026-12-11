"""#663: split a FR-904 control report into frames that carry an ally action and the rest."""
import json, sys
def pct(xs, q):
    xs = sorted(xs); return xs[min(len(xs)-1, int(q*(len(xs)-1)))] if xs else float('nan')
for path in sys.argv[1:]:
    d = json.load(open(path)); frames = d['raw']['frames']; times = d['raw']['frame_interval_ms']
    assert len(frames) == len(times), (len(frames), len(times))
    act = [t for f, t in zip(frames, times) if f.get('ally_action')]
    idle = [t for f, t in zip(frames, times) if not f.get('ally_action')]
    print(f"{path.split('/')[-1]:24s} {d['environment']['video_adapter'][:30]:30s} | idle {len(idle):3d} frames p50 {pct(idle,.5):6.2f} p95 {pct(idle,.95):6.2f} max {max(idle):7.2f} | action {len(act)} frames {min(act):7.1f}–{max(act):7.1f} ms | all p95 {d['frame_interval_ms']['p95']:.2f}")
