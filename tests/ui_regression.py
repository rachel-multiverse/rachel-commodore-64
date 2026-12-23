"""Execute production rendering/input routines with ROM-backed KERNAL calls."""
import json, os, re, subprocess
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
EMU = Path(os.environ.get('EMU198X_DIR', Path.home()/'Projects/198x/Emu198x/emu198x'))
OUT = ROOT/'build/ui-regression'
OUT.mkdir(parents=True, exist_ok=True)
subprocess.run(['make'], cwd=ROOT, check=True)
subprocess.run(['asm198x','--dialect','acme','--prg','-I','.', '--sym='+str(OUT/'test.sym'),'tests/ui_regression.asm','-o',str(OUT/'test.prg')],cwd=ROOT,check=True)
symbols=(OUT/'test.sym').read_text()
entry=int(re.search(r'^test_start\s*=\s*\$([0-9a-fA-F]+)',symbols,re.M)[1],16)
data=bytearray((OUT/'test.prg').read_bytes())
# Redirect the test PRG entry after the BASIC stub, never the production PRG.
data[17:20]=bytes([0x4c,entry&255,entry>>8])
(OUT/'test.prg').write_bytes(data)
script=[{'action':'run_frames','frames':200},{'action':'type_string','text':'RUN\n','hold_frames':2,'settle_frames':40},{'action':'run_frames','frames':300}]
script += [{'action':'memory_read','addr':a,'len':n} for a,n in [(0xc400,32)]+[(a,256) for a in range(0x7000,0x8000,256)]]
(OUT/'session.json').write_text(json.dumps(script))
r=subprocess.run([str(EMU/'target/release/emu198x-c64'),'--headless','--rom-dir',str(Path.home()/'.emu198x/roms/commodore-c64'),'--load',str(OUT/'test.prg'),'--script',str(OUT/'session.json'),'--screenshot',str(OUT/'final.png')],capture_output=True,text=True,timeout=120)
(OUT/'emulator.json').write_text(r.stdout+r.stderr)
assert r.returncode==0, r.stderr
reads=[x['bytes'] for x in json.loads(r.stdout)['observations'] if x['kind']=='memory_read']
state=reads[0]
full,short,last,out=[sum(reads[i:i+4],[]) for i in (1,5,9,13)]
assert state[15]==0xaa, f'harness did not finish: {state}'
assert state[11:13]==[0,63], 'user-port frame index was corrupted'
assert state[9:11]==[1,0], 'user-port readiness convention reversed'
assert state[8]==1, 'lobby did not return after link loss'
assert state[:8]==[1,1,0x04,0x05,1,0,2,2], f'input regression: {state}'
assert state[17]<state[16], f'cursor outside replacement hand: cursor={state[17]}, count={state[16]}'
assert state[16:23]==[5,0,1,0,0x04,1,141], f'replacement Space/P selected a phantom card: {state[16:23]}'
assert state[23:27]==[3,6,4,6], f'valid cursor moved during replace/append: {state[23:27]}'
assert state[27:30]==[0,0,0], f'empty replacement allows phantom selection: {state[27:30]}'
def row(screen,n):
 return ''.join(chr((c&127)+64 if (c&127)<32 else c&127) for c in screen[n*40:n*40+40])
# The players and cards are a picture now; tests/table_regression.py reads that.
assert 'PICK UP 8' in row(full,7),row(full,7)
assert 'PICK UP' not in row(short,7),row(short,7)
assert '18 LEFT' in row(full,13),row(full,13)
def places(screen):
 return [part for y in range(5,21) for part in (row(screen,y)[:20],row(screen,y)[20:]) if 'LAST' in part or 'YOU' in part]
assert any('LAST' in p and 'YOU' in p for p in places(last)),places(last)
assert not any('LAST' in p and 'YOU' in p for p in places(out)) and any('LAST' in p for p in places(out)),places(out)
assert '1ST' in row(out,6)[:20] and 'PLAYER 4' in row(out,6)[:20],row(out,6)
assert '2ND' in row(out,10)[:20] and 'YOU' in row(out,10)[:20],row(out,10)
assert '3RD' not in row(out,14)[:20] and 'PLAYER 3' in row(out,14)[:20],row(out,14)
assert 'LAST' in row(out,18)[20:] and 'PLAYER 2' in row(out,18)[20:],row(out,18)
assert state[14]==0,'an early key would skip the results'
assert 'PRESS A KEY' in row(out,24),row(out,24)
assert 'YOUR TURN' not in row(out,24),row(out,24)
print('UI regression passed: layout, attack clearing, keyboard, hand replacement/append, Ace suit and results')
