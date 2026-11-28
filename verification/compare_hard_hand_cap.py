"""Re-run the hard-mode policies on paired seeds with and without the hand cap."""
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
VERIFY = ROOT / "verification"
GODOT = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else "E:/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
RESULT = VERIFY / "hand-cap-comparison"
RESULT.mkdir(exist_ok=True)

def edit(source, old, new):
    if source.count(old) != 1:
        raise ValueError(old)
    return source.replace(old, new)

def run_job(job):
    cap, group = job
    with tempfile.TemporaryDirectory(prefix="timecard-cap-") as folder:
        folder = Path(folder)
        table = (ROOT / "table.gd").read_text("utf8")
        # Remove only the three capacity checks and their HUD indicator.
        if not cap:
            assert table.count("hard_mode and hand.size()>=HARD_HAND_LIMIT") == 4
            table = table.replace("hard_mode and hand.size()>=HARD_HAND_LIMIT", "false and hand.size()>=HARD_HAND_LIMIT")
        table_path = folder / "board.gd"
        table_path.write_text(table, "utf8")
        prefix = ("ten" if cap else "open") + "-" + str(group)
        output = RESULT / (prefix + ".jsonl")
        if group in ("loop","clock","slow"):
            src = (VERIFY / "hard_loop_stress.gd").read_text("utf8")
            src = src.replace("res://verification/hard-loop-stress.jsonl",output.as_posix())
            src = edit(src, "var chain=0", "var largest=t.hand.size()\n\t\tvar chain=0")
            src = edit(src, "peak=maxf(t.remaining,peak)", "peak=maxf(t.remaining,peak)\n\t\t\tlargest=maxi(largest,t.hand.size())")
            src = edit(src, "else 4]))","else 4,largest]))")
            if group != "loop":
                src = edit(src, "for n in 2000:", "for n in range(1000,1200):")
                src = edit(src, "var largest=t.hand.size()", "t.state='play'\n\t\tt.deal_in=t.round_duration\n\t\tt.deal_settles_at=0\n\t\tt.manual_speed="+("0.2" if group=="slow" else "1.0")+"\n\t\tvar largest=t.hand.size()")
                src = edit(src, "while chain<1000:", "while t.round_number==13 and t.state=='play' and chain<1000:")
                src = edit(src, "chain+=1", "chain+=1\n\t\t\tt._process(0.25)")
        else:
            src = (VERIFY / "hard_two_stages.gd").read_text("utf8")
            src = edit(src, 'var holdout=OS.get_cmdline_user_args().has("holdout")', 'var holdout='+str(group==5).lower())
            src = edit(src, 'for policy in ([4] if opening_control else range(4)):', 'for policy in [%d]:' % min(group,4))
            src = edit(src, next(x for x in src.splitlines() if 'output=FileAccess.open' in x), '\toutput=FileAccess.open("%s",FileAccess.WRITE)' % output.as_posix())
            src = edit(src, 'var ticks=0', 'var largest=t.hand.size()\n\t\t\tvar ticks=0')
            src = edit(src, 'var old_plays=t.plays_this_round', 'largest=maxi(largest,t.hand.size())\n\t\t\t\tvar old_plays=t.plays_this_round')
            src = edit(src, 'peak=maxf(t.remaining,peak)', 'largest=maxi(largest,t.hand.size())\n\t\t\t\tpeak=maxf(t.remaining,peak)')
            src = edit(src, 'bank_peak,cache_peak]))', 'bank_peak,cache_peak,largest]))')
            if not cap:
                src = edit(src, 'if not t.kept.is_empty() and t.hand.size()<10:', 'if not t.kept.is_empty():')
        src = edit(src,'load("res://table.gd")','load("%s")' % table_path.as_posix())
        script = folder / "trial.gd"
        script.write_text(src,"utf8")
        log = folder / "test.log"
        expected = 2000 if group=="loop" else 200 if group in ("clock","slow") else 500
        # A deferred audio shutdown can outlive a completed headless trial.
        script.write_text(src.replace("\n\tquit()", '\n\tFileAccess.open("%s",FileAccess.WRITE).store_line("done")\n\tquit()' % (folder / "finished").as_posix()),"utf8")
        proc=subprocess.Popen([GODOT,"--headless","--path",str(ROOT),"--log-file",str(log),"--script",str(script)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        try:
            deadline=time.monotonic()+700
            while proc.poll() is None and not (folder / "finished").exists():
                if time.monotonic()>deadline or (log.exists() and "SCRIPT ERROR" in log.read_text("utf8",errors="replace")):
                    raise RuntimeError(prefix+" failed: "+log.read_text("utf8",errors="replace")[-1000:])
                time.sleep(0.4)
        finally:
            if proc.poll() is None:
                try: proc.wait(timeout=3)
                except subprocess.TimeoutExpired: proc.kill()
            proc.wait()
        logs=log.read_text("utf8")
        if "SCRIPT ERROR" in logs or not (folder / "finished").exists():raise RuntimeError(logs[-3000:])
        rows=[json.loads(line) for line in output.read_text("utf8").splitlines()]
        assert len(rows)==(2000 if group=="loop" else 200 if group in ("clock","slow") else 500)
        print(prefix,len(rows),flush=True)

if __name__ == "__main__":
    jobs=[(cap,g) for g in (["clock","slow"] if "--clock" in sys.argv else ["loop",5,4,3,2,1,0]) for cap in [True,False]]
    if "--natural" in sys.argv:jobs=[job for job in jobs if isinstance(job[1],int)]
    if "--resume" in sys.argv:
        def incomplete(job):
            cap,g=job
            p=RESULT/(("ten" if cap else "open")+"-"+str(g)+".jsonl")
            needed=2000 if g=="loop" else 200 if g in ("clock","slow") else 500
            return not p.exists() or len(p.read_bytes().splitlines())!=needed
        jobs=[job for job in jobs if incomplete(job)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        list(pool.map(run_job,jobs))
