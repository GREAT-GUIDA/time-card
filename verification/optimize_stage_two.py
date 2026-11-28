"""Run decision policies on identical hard-mode seeds through the second boss."""
import concurrent.futures, json, os, subprocess, sys, tempfile, time
from pathlib import Path
root=Path(__file__).resolve().parents[1]
verify=root/"verification"
engine=os.environ.get("GODOT_EXE","E:/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe")
start,count=map(int,sys.argv[1:3])
policies=sys.argv[3:]
dest=verify/"stage-two-savings-shop"
dest.mkdir(exist_ok=True)

def run(job):
    policy,first,number=job
    output=dest/f"{policy}-{first}-{number}.jsonl"
    with tempfile.TemporaryDirectory() as folder:
        folder=Path(folder)
        board=folder/"board.gd"
        board.write_text('extends "res://table.gd"\nfunc begin_screen_transition(): pass\n',"utf8")
        parent=(verify/"hard_two_stages.gd").read_text("utf-8-sig")
        parent=parent.replace('if t.state=="shop":shop()', 'if t.state=="shop":\n\t\t\t\t\tt.shop_enter_left=0\n\t\t\t\t\tshop()').replace('C.EXTRA_TIME:v=96','C.SALARY:v=101 if t.pending<10 and C.SALARY not in owned else 75\n\t\t\t\tC.EXTRA_TIME:v=96')
        parent=parent.replace('for policy in ([4] if opening_control else range(4)):','for policy in [4]:').replace('for n in 500:',f'for n in {number}:').replace('var key=base_seed+n',f'var key={first}+n')
        line=next(l for l in parent.splitlines() if 'output=FileAccess.open' in l)
        parent=parent.replace(line,f'\toutput=FileAccess.open("{output.as_posix()}",FileAccess.WRITE)').replace('load("res://table.gd")',f'load("{board.as_posix()}")').replace('\n\tquit()',f'\n\tFileAccess.open("{(folder/"done").as_posix()}",FileAccess.WRITE).store_line("ok")\n\tquit()')
        base=folder/"base.gd";base.write_text(parent,"utf8")
        script=folder/"trial.gd"
        script.write_text((verify/"stage_two_policy.gd").read_text("utf-8-sig").replace('res://verification/hard_two_stages.gd',base.as_posix()),"utf8")
        log=folder/"trial.log"
        proc=subprocess.Popen([engine,"--headless","--path",str(root),"--script",str(script),"--log-file",str(log)],env=dict(os.environ,TC_POLICY=policy),stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        try:
            until=time.monotonic()+500
            while proc.poll() is None and not (folder/"done").exists():
                if time.monotonic()>until or log.exists() and "SCRIPT ERROR" in log.read_text("utf8",errors="replace"):
                    raise RuntimeError(log.read_text("utf8",errors="replace")[-1800:])
                time.sleep(.4)
            assert (folder/"done").exists()
        finally:
            if proc.poll() is None:proc.kill()
            proc.wait()
    a=list(map(json.loads,output.read_text("utf8").splitlines()))
    assert len(a)==number and all(x[10]<8000 for x in a) and [x[1] for x in a]==list(range(first,first+number))
    print(policy,first,number,sum(x[2]>=1 for x in a),sum(x[2]==2 for x in a),flush=True)

with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
    list(pool.map(run,[(p,i,min(250,start+count-i)) for i in range(start,start+count,250) for p in policies]))
