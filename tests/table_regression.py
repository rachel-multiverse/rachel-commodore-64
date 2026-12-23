"""Draw real hands with the production code, then read the picture back.

Each scene is drawn on a clean table and again over the scene before it. Both
must match, so nothing stale can be left behind, and every card must be where
the art says it is.
"""
import json, os, re, subprocess, sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'build/table-regression';OUT.mkdir(parents=True,exist_ok=True)
sys.path.insert(0,str(ROOT/'tools'))
import contextlib, io
with contextlib.redirect_stdout(io.StringIO()):
 import card_art as art
import face_art as faces
FELT,WHITE,YELLOW,GREEN,RED=0x05,1,7,5,2
RANKS=[art.cell(art.grid(a,8),0,0) for a in art.RANKS.values()]
SUITS=[art.cell(art.grid(a,8),0,0) for a in art.SUITS]
deck52=[s<<6|r for r in range(2,15) for s in range(4)]
# What the host sends for each seat, and what the table should make of it.
NAMES=[('C64 PLAYER','C64 PLAYE','PLAYER'),('Cassius','CASSIUS','CASSIUS'),('The Scribe','SCRIBE','SCRIBE'),('Guest Bartholomew','GUEST BAR','PLAYER'),
 ('','P5','PLAYER'),('Ashworth','ASHWORTH','ASHWORTH'),('dotty','DOTTY','PLAYER'),('Jo','JO','PLAYER')]
COLOUR=dict(BLACK=0,WHITE=1,CYAN=3,YELLOW=7,LIGHT_RED=10,LIGHT_GREEN=13,LIGHT_BLUE=14,LIGHT_GREY=15)
def scene(name,n,cursor=0,picked=(),top=0x4b,nominated=255,draws=0,left=20,start=0,me=0,turn=0,attacker=255,counts=(5,5,0,0,0,0,0,0)):
 hand=[deck52[(start+7*i)%52] for i in range(n)]
 return dict(name=name,hand=hand,cursor=cursor,picked=picked,top=top,nominated=nominated,draws=draws,left=left,me=me,turn=turn,attacker=attacker,counts=counts)
scenes=[scene('one',1),scene('first',7,turn=7,counts=(7,1,2,3,4,10,32,9)),scene('middle',9,4,(4,6),nominated=0,start=3,me=3,turn=1,counts=(8,8,8,9,0,8,0,0)),
 scene('next-to-last',12,10,(11,),draws=5,left=9,me=5,turn=3,attacker=1,counts=(12,11,10,1,2,12,3,4)),scene('last-wide',12,11,nominated=3,top=0xce),
 scene('narrow',13,5,(5,),start=5,me=1,turn=2,counts=(3,13,3,0,0,0,0,0)),scene('narrow-full',17,16,(0,16),draws=10,left=1,start=2),
 scene('two-rows',18,17,start=1),scene('two-rows-back',25,3,(3,20),nominated=1),
 scene('most',32,31,(31,),draws=15,left=0,me=7,turn=4,attacker=3,counts=(1,1,1,1,1,1,1,32)),scene('front-first',32,17,start=9),
 scene('out',0,left=33,nominated=2,turn=2,counts=(0,0,4,0,0,0,0,0))]
data=''
for s in scenes:
 row=[len(s['hand']),s['cursor'],s['top'],s['nominated'],s['draws'],s['left']]+(s['hand']+[0]*32)[:32]+[int(i in s['picked']) for i in range(32)]
 row+=[s['me'],s['turn'],s['attacker'],*s['counts'],*[int(c>0 or s['name']=='out' and i<4) for i,c in enumerate(s['counts'])]]
 data+=' !byte '+','.join(map(str,row))+'\n'
source='''!source "src/main.asm"
* = $9000
fixture_start:
 jsr init_buffers
 jsr screen_init
 jsr draw_game_screen
 lda #0
 sta scene_clean
 ; The names arrive as the host sends them, through the real parser.
 lda #<name_frames
 sta zp_ptr2
 lda #>name_frames
 sta zp_ptr2+1
next_name:
 ldy #47
- lda (zp_ptr2),y
 sta SERIAL_RX_BUF+PAYLOAD_START,y
 dey
 bpl -
 jsr rubp_parse_player_name
 lda zp_ptr2
 clc
 adc #48
 sta zp_ptr2
 bcc +
 inc zp_ptr2+1
+ inc names_read
 lda names_read
 cmp #8
 bne next_name
next_scene:
 jsr input_wait_key
 cmp #'C'
 bne +
 inc scene_clean
 jsr screen_init
 jsr draw_game_screen
 jmp next_scene
+ sec
 sbc #'A'
 tax
 lda #<scenes
 sta zp_ptr2
 lda #>scenes
 sta zp_ptr2+1
- dex
 bmi +
 lda zp_ptr2
 clc
 adc #89
 sta zp_ptr2
 bcc -
 inc zp_ptr2+1
 bne -
+ ldy #0
 lda (zp_ptr2),y
 sta zp_hand_count
 iny
 lda (zp_ptr2),y
 sta zp_cursor_pos
 iny
 lda (zp_ptr2),y
 sta DISCARD_TOP
 iny
 lda (zp_ptr2),y
 sta NOMINATED_SUIT
 iny
 lda (zp_ptr2),y
 sta PENDING_DRAWS
 iny
 lda (zp_ptr2),y
 sta DECK_COUNT
 iny
 ldx #0
- lda (zp_ptr2),y
 sta MY_HAND,x
 iny
 inx
 cpx #32
 bne -
 ldx #0
- lda (zp_ptr2),y
 sta SELECTED_CARDS,x
 iny
 inx
 cpx #32
 bne -
 lda (zp_ptr2),y
 sta zp_my_index
 iny
 lda (zp_ptr2),y
 sta zp_current_turn
 iny
 lda (zp_ptr2),y
 sta ATTACKER
 iny
 ldx #0
- lda (zp_ptr2),y
 sta PLAYER_COUNTS,x
 iny
 inx
 cpx #8
 bne -
 ldx #0
- lda (zp_ptr2),y
 sta SEAT_TAKEN,x
 iny
 inx
 cpx #8
 bne -
 lda $a2
- cmp $a2
 beq -
 lda $a2
 sta scene_time
 jsr redraw_game
 lda $a2
 sec
 sbc scene_time
 sta scene_time
 sei
 lda #$35
 sta $01
 lda #0
 sta zp_ptr1
 sta zp_ptr2
 lda #$e0
 sta zp_ptr1+1
 lda #$70
 sta zp_ptr2+1
 ldx #32
 ldy #0
- lda (zp_ptr1),y
 sta (zp_ptr2),y
 iny
 bne -
 inc zp_ptr1+1
 inc zp_ptr2+1
 dex
 bne -
 lda #$37
 sta $01
 cli
 jmp next_scene
scene_clean = $6ffe
scene_time = $6fff
names_read: !byte 0
name_frames:
'''+''.join(' !byte '+','.join(map(str,bytes([i])+n.encode().ljust(47,b'\0')))+'\n' for i,(n,_,_) in enumerate(NAMES))+'scenes:\n'+data
# 'C' clears the table, so scenes start at 'D'
source=source.replace("sbc #'A'","sbc #'D'")
(OUT/'test.asm').write_text(source)
subprocess.run(['make'],cwd=ROOT,check=True,stdout=subprocess.DEVNULL)
subprocess.run([os.environ.get('ASM198X','asm198x'),'--dialect','acme','--prg','-I','.','--sym='+str(OUT/'test.sym'),str(OUT/'test.asm'),'-o',str(OUT/'test.prg')],cwd=ROOT,check=True)
entry=int(re.search(r'^fixture_start\s*=\s*\$([0-9a-fA-F]+)',(OUT/'test.sym').read_text(),re.M)[1],16)
prg=bytearray((OUT/'test.prg').read_bytes());prg[17:20]=bytes([0x4c,entry&255,entry>>8]);(OUT/'test.prg').write_bytes(prg)
key=lambda t:{'action':'type_string','text':t,'hold_frames':2,'settle_frames':70}
script=[{'action':'run_frames','frames':200},key('RUN\n')]
order=[(i,True) for i in range(len(scenes))]+[(i,False) for i in list(range(len(scenes)))[::-1]+[9,0,8,2]]
pages=[(0x7000+k*256,256) for k in range(29)]+[(0xcc00+k*256,256) for k in range(4)]+[(0x6fff,1)]
for i,clean in order:
 if clean:script.append(key('c'))
 script.append(key(chr(ord('d')+i)))
 script+=[{'action':'memory_read','addr':a,'len':n} for a,n in pages]
(OUT/'session.json').write_text(json.dumps(script))
emu=Path(os.environ.get('EMU198X_DIR',Path.home()/'Projects/198x/Emu198x/emu198x'))/'target/release/emu198x-c64'
r=subprocess.run([str(emu),'--headless','--rom-dir',str(Path.home()/'.emu198x/roms/commodore-c64'),'--load',str(OUT/'test.prg'),'--script',str(OUT/'session.json'),'--screenshot',str(OUT/'final.png')],capture_output=True,text=True,timeout=160)
assert r.returncode==0,r.stderr
reads=[x['bytes'] for x in json.loads(r.stdout)['observations'] if x['kind']=='memory_read']
class Picture:
 def __init__(self,parts):
  self.bits=sum(parts[:29],[]);self.colours=sum(parts[29:33],[])[:920];self.time=parts[33][0]
 def cell(self,x,y):return self.bits[(y*40+x)*8:(y*40+x)*8+8],self.colours[y*40+x]
 def seen(self):
  # A blank cell's ink and a solid cell's paper cannot be seen.
  out=[]
  for i,c in enumerate(self.colours):
   b=self.bits[i*8:i*8+8];out.append((b,c&15 if not any(b) else c>>4<<4 if all(x==255 for x in b) else c))
  return out
 def same(self,o):return self.seen()==o.seen()
def index(card,lap=0,small=False):
 """Rank over suit, two cells wide, as the art has it: {(column,row): bytes}"""
 rank=RANKS[(card&63)-2];rank=[0]+rank[:7] if small else rank
 wide=[b<<5 for b in rank]+[b<<4 for b in SUITS[card>>6]]
 if small:wide[0]=0xffff
 wide=[w|(0x8000 if lap else 0) for w in wide]
 return {(c,r):[w>>(8 if c==0 else 0)&255 for w in wide[r*8:r*8+8]] for c in (0,1) for r in (0,1)}
def ink(suit):return RED if suit<2 else 0
def check(s,p):
 def expect(x,y,bits,colour,what):
  got=p.cell(x,y);assert got==(bits,colour),f"{s['name']}: {what} at {x},{y}: {got} not {(bits,colour)}"
 n=len(s['hand']);rows=[(s['hand'][:17],0,16),(s['hand'][17:],17,19)] if n>17 else [(s['hand'],0,16)]
 stride=3 if n<=12 else 2;width=stride*(min(n,17)-1)+5;left=(40-width)//2 if n else 40
 for y in range(15,23):
  for x in [*range(left),*range(left+width,40)]:
   expect(x,y,[0]*8,FELT,'felt')
 for cards,first,top in rows:
  for k,card in enumerate(cards):
   i=first+k;y=top-(i==s['cursor']);x=left+k*stride
   paper=YELLOW if i in s['picked'] else WHITE
   for (c,r),bits in index(card,k>0,n>17).items():expect(x+c,y+r+(n<=17),bits,ink(card>>6)<<4|paper,f'card {i}')
   if n<=17 and k==n-1:
    expect(x+4,y,art.corner(True,False),GREEN<<4|paper,'corner');expect(x+4,y+5,art.corner(True,True),GREEN<<4|paper,'corner')
    pip=art.grid(art.PIPS[card>>6],16)
    for c in (0,1):
     for r in (0,1):expect(x+2+c,y+3+r,art.cell(pip,c,r),ink(card>>6)<<4|paper,'pip')
 if n and n<=17:
  paper=YELLOW if 0 in s['picked'] else WHITE
  expect(left,16-(s['cursor']==0),art.corner(False,False),GREEN<<4|paper,'first corner')
 top=s['top']
 for (c,r),bits in index(top).items():
  expect(17+c,6+r,bits,ink(top>>6)<<4|WHITE,'discard')
  expect(22-c,11-r,[int(f'{b:08b}'[::-1],2) for b in bits[::-1]],ink(top>>6)<<4|WHITE,'discard, turned')
 expect(26,7,p.cell(26,7)[0],WHITE<<4|(RED if s['draws'] else GREEN),'pick-up panel')
 # Everyone else, in the order they play after us.
 taken=[i for i,c in enumerate(s['counts']) if c or s['name']=='out' and i<4]
 around=[i for i in ((s['me']+k)%8 for k in range(1,8)) if i in taken]
 xs=[1,6,12,17,23,28,34] if len(around)==7 else [20-3*len(around)+6*k for k in range(len(around))]
 def small(text,dot,width):
  rows=[0]*8
  for k,ch in enumerate(text):
   for r,v in enumerate(faces.SMALL.get(ch,'00000')):rows[r+2]|=int(v)<<(width*8-3-dot-4*k)
  return [[v>>(8*(width-1-c))&255 for v in rows] for c in range(width)]
 used=set()
 for x,i in zip(xs,around):
  _,name,face=NAMES[i];held=s['counts'][i]
  hue,paper,drawn=faces.FACES[face];col=COLOUR[hue]<<4|COLOUR[paper]
  for k,bits in enumerate(faces.cells(drawn)):expect(x+k//3,1+k%3,bits,col,face)
  if held>=10:expect(x+3,2,small(str(held),0,1)[0],0x01,'two-figure count')
  elif held:assert p.cell(x+3,2)[1]==0x01 and any(p.cell(x+3,2)[0]),f"{s['name']}: count"
  else:
   for c,bits in enumerate(small('OUT',1,2)):expect(x+3+c,2,bits,0x15,'OUT')
  label=small(name,12 if name=='P5' else max(0,16-2*len(name)),5)
  wide=(5 if len(name)==9 else 4) if i in (s['turn'],s['attacker']) else 0
  mark=0x12 if i==s['attacker'] else 0x07
  for c,bits in enumerate(label):expect(x+c,4,bits,mark if c<wide else 0x15,f'name {name}')
  used|={x+c for c in range(5)}
 for x in set(range(40))-used:
  for y in range(5):
   assert not any(p.cell(x,y)[0]) and p.cell(x,y)[1]&15==5,f"{s['name']}: stray player at {x},{y}"
 suit=s['nominated']
 if suit<4:expect(27,10,art.cell(art.grid(art.PIPS[suit],16),0,0),ink(suit)<<4|WHITE,'nominated suit')
 else:
  for y in range(9,14):
   for x in range(26,39):expect(x,y,[0]*8,FELT,'no nominated suit')
 assert (p.cell(10,8)[1]==0xe6)==(s['left']>0),f"{s['name']}: deck"
seen={};slowest=0
palette=[0x000000,0xFFFFFF,0x883932,0x67B6BD,0x8B3F96,0x55A049,0x40318D,0xBFCE72,0x8B5429,0x574200,0xB86962,0x505050,0x787878,0x94E089,0x7868C0,0x9F9F9F]
for k,(i,clean) in enumerate(order):
 p=Picture(reads[k*len(pages):(k+1)*len(pages)]);s=scenes[i]
 check(s,p);slowest=max(slowest,p.time)
 if clean:
  seen[i]=p
  rgb=b''.join(palette[(p.colours[y//8*40+x//8]>>4) if p.bits[(y//8*40+x//8)*8+y%8]>>(7-x%8)&1 else p.colours[y//8*40+x//8]&15].to_bytes(3,'big') for y in range(184) for x in range(320))
  (OUT/f"{s['name']}.ppm").write_bytes(b'P6 320 184 255\n'+rgb)
 else:assert p.same(seen[i]),f"{s['name']}: something was left behind by the scene before"
# The user-port ring holds 256 bytes, a second at 2400 baud (60 jiffies).
assert slowest<40,f'a redraw took {slowest} jiffies; the modem could overrun'
print(f'Table regression passed: {len(scenes)} tables of 1-7 others and hands of 0-32 cards, clean and over each other; slowest redraw {slowest}/60 s')
