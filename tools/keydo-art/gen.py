#!/usr/bin/env python3
"""Draws the KeyDo illustrations (flat shapes, deep green outline) and writes KeyDoArt-<name>.png.
Usage: python3 gen.py [output dir]   (needs rsvg-convert and the Inter / Inter Tight fonts installed)"""
import math, subprocess, sys, os
INK='#17302E'; CREAM='#FFFAF1'; SAND='#F4ECDB'; MINT='#DDEEE3'; TEAL='#2A5E4F'; ORG='#EE8A4B'; BURNT='#B5532A'; GOLD='#EBB872'; LAV='#CFC8EC'; WHITE='#FFFFFF'; SKY='#B9D9D3'; LEAF='#3F8A6F'
SW=5
def S(extra=''):
    sw='' if 'stroke-width' in extra else f'stroke-width="{SW}" '
    return f'stroke="{INK}" {sw}stroke-linejoin="round" stroke-linecap="round" {extra}'
def rect(x,y,w,h,fill,rx=14,extra=''): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" {S(extra)}/>'
def circ(cx,cy,r,fill,extra=''): return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" {S(extra)}/>'
def path(d,fill='none',extra=''): return f'<path d="{d}" fill="{fill}" {S(extra)}/>'
def text(x,y,t,size,fill=INK,weight=800,anchor='middle',fam='Inter Tight'): return f'<text x="{x}" y="{y}" font-family="{fam}" font-weight="{weight}" font-size="{size}" fill="{fill}" text-anchor="{anchor}">{t}</text>'
def sparkle(cx,cy,r,fill=GOLD): return path(f'M{cx} {cy-r} Q{cx} {cy} {cx+r} {cy} Q{cx} {cy} {cx} {cy+r} Q{cx} {cy} {cx-r} {cy} Q{cx} {cy} {cx} {cy-r}Z',fill,'stroke-width="4"')
def keycap(x,y,w,h,fill,label,fs,lc=INK):
    return (rect(x,y+14,w,h,INK,22)+rect(x,y,w,h,fill,22)+f'<rect x="{x+10}" y="{y+8}" width="{w-20}" height="{h*0.22}" rx="10" fill="{WHITE}" opacity="0.35"/>'+text(x+w/2,y+h/2+fs*0.36,label,fs,lc))
def leaf(x,y,rot,l,fill):
    return f'<g transform="translate({x} {y}) rotate({rot})">'+path(f'M0 0 Q{l*0.35} {-l*0.32} {l} 0 Q{l*0.35} {l*0.32} 0 0Z',fill)+path(f'M4 0 L{l*0.8} 0','none','stroke-width="3"')+'</g>'
def plant(x,y,s=1.0):
    g=f'<g transform="translate({x} {y}) scale({s})">'
    for rot,l,f in [(-100,120,TEAL),(-70,150,LEAF),(-40,125,TEAL),(-130,110,LEAF),(-85,95,MINT)]: g+=leaf(0,0,rot,l,f)
    return g+path('M-46 0 L46 0 L36 70 L-36 70Z',BURNT)+rect(-54,-12,108,24,ORG,8)+'</g>'
def bubble(x,y,w,h,t,fill,fs=30,tail='left'):
    tx = x+40 if tail=='left' else x+w-40
    return path(f'M{tx} {y+h} L{tx-14 if tail=="left" else tx+14} {y+h+34} L{tx+34 if tail=="left" else tx-34} {y+h}Z',fill)+rect(x,y,w,h,fill,h/2)+text(x+w/2,y+h/2+fs*0.35,t,fs)
def window(x,y,w,h,bar=INK,body=WHITE):
    return (rect(x,y,w,h,body,18)+f'<path d="M{x} {y+46} L{x} {y+18} Q{x} {y} {x+18} {y} L{x+w-18} {y} Q{x+w} {y} {x+w} {y+18} L{x+w} {y+46}Z" fill="{bar}" {S()}/>'+circ(x+26,y+23,7,ORG,'stroke-width="0"')+circ(x+50,y+23,7,GOLD,'stroke-width="0"')+circ(x+74,y+23,7,'#6FBF9A','stroke-width="0"'))
def lines(x,y,ws,gap=26,col=SKY,h=12): return ''.join(f'<rect x="{x}" y="{y+i*gap}" width="{w}" height="{h}" rx="6" fill="{col}"/>' for i,w in enumerate(ws))
def gear(cx,cy,R,fill,teeth=10):
    pts=[]
    for i in range(teeth*2):
        a=math.pi*i/teeth; rr=R if i%2==0 else R*0.80
        a0=a-math.pi/(teeth*2)*0.55; a1=a+math.pi/(teeth*2)*0.55
        pts+=[(cx+rr*math.cos(a0),cy+rr*math.sin(a0)),(cx+rr*math.cos(a1),cy+rr*math.sin(a1))]
    return path('M'+' L'.join(f'{x:.1f} {y:.1f}' for x,y in pts)+'Z',fill)+circ(cx,cy,R*0.34,CREAM)
def blob(cx,cy,rx,ry,fill,rot=0): return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}" transform="rotate({rot} {cx} {cy})"/>'
def cursor(x,y): return f'<g transform="translate({x} {y})">'+path('M0 0 L0 58 L16 44 L28 72 L42 66 L30 40 L52 38Z',INK,'stroke-width="3"')+'</g>'
def wrap(body): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 640" width="1000" height="640">{body}</svg>'
def base(r=-4): return blob(520,330,440,270,SAND,r)+blob(420,360,300,210,MINT,6)

def home():
    b=base()+window(300,60,400,250)
    b+=rect(322,118,356,46,MINT,12)+text(345,150,'hbd-Rahul',26,INK,700,'start')+text(656,150,'card',22,TEAL,700,'end')
    b+=rect(322,174,356,46,WHITE,12,'stroke-width="2.5"')+text(345,206,'thanks',26,INK,700,'start')+text(656,206,'reply',22,BURNT,700,'end')
    b+=rect(322,230,356,46,WHITE,12,'stroke-width="2.5"')+text(345,262,'invoice',26,INK,700,'start')+text(656,262,'doc',22,TEAL,700,'end')
    b+=keycap(170,380,170,170,CREAM,'/',84)+keycap(380,350,230,200,ORG,'\\',112)+keycap(650,380,170,170,CREAM,'go',64)
    b+=sparkle(120,150,34)+sparkle(880,120,26,ORG)+sparkle(900,300,20)+sparkle(210,300,18,TEAL)+bubble(60,200,170,64,'hello',WHITE,28)+bubble(780,180,170,64,'/thanks',LAV,26,'right')+plant(900,560,0.8)
    return wrap(b)
def create():
    b=blob(500,330,430,270,SAND,3)+blob(560,320,280,200,MINT,-6)
    b+=f'<g transform="rotate(-8 280 330)">'+rect(130,190,300,300,WHITE,20)+rect(150,210,260,150,GOLD,14)+path('M280 330 C230 290 215 250 245 240 C265 234 280 248 280 262 C280 248 295 234 315 240 C345 250 330 290 280 330Z',BURNT)+lines(160,390,[200,150,180],28,SKY,12)+'</g>'
    b+=rect(450,300,260,210,TEAL,18)+rect(430,262,300,60,LEAF,16)+rect(560,262,40,248,ORG,6)+path('M580 262 C520 190 470 220 500 250 C520 268 565 262 580 262Z',ORG)+path('M580 262 C640 190 690 220 660 250 C640 268 595 262 580 262Z',ORG)
    b+=path('M760 420 C700 380 690 480 740 520 C790 560 880 540 900 470 C915 420 850 380 800 395 C780 400 790 440 760 420Z',CREAM)+circ(770,450,15,BURNT)+circ(815,430,15,TEAL)+circ(860,455,15,ORG)+circ(820,500,15,LAV)
    b+=f'<g transform="rotate(35 780 190)">'+rect(770,90,22,200,INK,8)+rect(770,90,22,70,CREAM,8)+'</g>'
    b+=sparkle(650,110,40)+sparkle(870,200,26,ORG)+sparkle(90,120,28,TEAL)+sparkle(190,560,22)+plant(110,580,0.7)
    return wrap(b)
def manage():
    b=blob(500,330,440,270,SAND,2)+blob(430,340,290,200,MINT,-5)
    def folder(x,y,fill,rot): return f'<g transform="rotate({rot} {x+130} {y+100})">'+path(f'M{x} {y+30} Q{x} {y} {x+30} {y} L{x+90} {y} L{x+120} {y+34} L{x+250} {y+34} Q{x+270} {y+34} {x+270} {y+54} L{x+270} {y+190} Q{x+270} {y+210} {x+250} {y+210} L{x+20} {y+210} Q{x} {y+210} {x} {y+190}Z',fill)+'</g>'
    b+=folder(90,250,GOLD,-7)+folder(150,280,MINT,3)+folder(210,310,ORG,-2)+text(345,440,'files',44)
    b+=rect(560,110,290,380,WHITE,22)+rect(650,90,110,48,TEAL,14)+circ(705,114,9,CREAM,'stroke-width="3"')
    for i,(c,w) in enumerate([(TEAL,170),(ORG,140),(TEAL,185),(GOLD,120)]):
        yy=190+i*72
        b+=rect(590,yy,34,34,MINT if i!=1 else CREAM,9,'stroke-width="3.5"')+(path(f'M597 {yy+17} L606 {yy+26} L620 {yy+8}','none','stroke-width="5"') if i!=1 else '')+f'<rect x="640" y="{yy+8}" width="{w}" height="16" rx="8" fill="{c}" opacity="0.85"/>'
    b+=path('M620 520 L620 560 Q620 590 650 590 L810 590 Q840 590 840 560 L840 520Z',LAV)+text(730,572,'saved',30)
    b+=sparkle(500,100,30)+sparkle(910,330,24,ORG)+sparkle(70,180,22,TEAL)+plant(940,600,0.6)
    return wrap(b)
def browse():
    b=blob(500,330,440,270,SAND,-3)+blob(560,340,300,210,MINT,5)+window(170,90,620,400)
    b+=rect(200,150,560,52,CREAM,26,'stroke-width="3.5"')+circ(230,176,10,TEAL,'stroke-width="3"')+text(260,186,'keydo.app/anything',26,INK,600,'start','Inter')
    b+=rect(200,226,250,150,SKY,14,'stroke-width="3.5"')+rect(470,226,290,64,MINT,14,'stroke-width="3.5"')+rect(470,308,290,68,GOLD,14,'stroke-width="3.5"')+lines(200,398,[300,220],28,SKY,14)
    b+=circ(820,430,110,TEAL)+f'<ellipse cx="820" cy="430" rx="48" ry="110" fill="none" {S("stroke-width=\"3.5\"")}/>'+path('M710 430 L930 430','none','stroke-width="3.5"')+path('M728 372 Q820 392 912 372','none','stroke-width="3.5"')+path('M728 488 Q820 468 912 488','none','stroke-width="3.5"')
    b+=circ(400,430,72,'rgba(255,250,241,0.55)')+path('M452 482 L520 552','none','stroke-width="22"')+path('M452 482 L520 552','none','stroke-width="9"').replace(INK,ORG)+sparkle(400,430,24,GOLD)
    b+=cursor(560,300)+sparkle(110,140,30)+sparkle(900,150,24,ORG)+sparkle(140,520,20,TEAL)+plant(100,600,0.7)
    return wrap(b)
def setup():
    b=blob(500,330,440,270,SAND,2)+blob(470,340,290,200,MINT,-4)+gear(360,320,150,ORG,12)+gear(560,190,86,GOLD,9)+gear(580,440,64,TEAL,8)
    def toggle(x,y,on): return rect(x,y,150,66,TEAL if on else CREAM,33)+circ(x+(112 if on else 38),y+33,24,WHITE if on else MINT)
    b+=toggle(740,170,True)+toggle(740,270,False)+toggle(740,370,True)
    for i,v in enumerate([0.65,0.35]):
        y=500+i*50; b+=path(f'M130 {y} L520 {y}','none','stroke-width="10"')+circ(130+390*v,y,18,ORG)
    return wrap(b+sparkle(120,110,30)+sparkle(880,540,24,ORG)+sparkle(680,100,18,TEAL))
def empty():
    b=blob(500,340,400,250,SAND,2)+blob(500,350,260,170,MINT,-4)
    b+=path('M280 330 L500 270 L720 330 L500 390Z',GOLD)+path('M280 330 L280 500 L500 560 L500 390Z',ORG)+path('M720 330 L720 500 L500 560 L500 390Z','#D9732E')
    b+=path('M280 330 L220 250 L430 205 L500 270Z',BURNT)+path('M720 330 L790 250 L570 205 L500 270Z','#C9622F')
    return wrap(b+sparkle(500,160,44)+sparkle(380,130,24,ORG)+sparkle(640,120,26,TEAL)+sparkle(860,420,22)+sparkle(150,450,20,ORG)+plant(130,600,0.9)+plant(880,610,0.6))
def clipboard():
    b=base(3)
    b+=rect(330,80,340,450,WHITE,24)+rect(430,58,140,56,TEAL,16)+circ(500,86,10,CREAM,'stroke-width="3"')
    b+=rect(360,140,280,80,MINT,14,'stroke-width="3.5"')+lines(378,160,[210,150],26,TEAL,12)
    b+=rect(360,238,280,120,WHITE,14,'stroke-width="3.5"')+rect(374,252,92,92,SKY,10,'stroke-width="3"')+circ(402,280,10,GOLD,'stroke-width="2.5"')+path('M374 344 L412 306 L436 330 L452 314 L466 328 L466 344Z',LEAF,'stroke-width="3"')+lines(482,262,[130,100,120],26,SAND,12)
    b+=rect(360,376,280,64,GOLD,32,'stroke-width="3.5"')+text(400,418,'https://',26,INK,700,'start','Inter')+circ(610,408,13,CREAM,'stroke-width="3"')
    b+=rect(360,456,150,44,LAV,22,'stroke-width="3.5"')+text(435,487,'/thanks',24)
    # clock
    b+=circ(190,400,92,GOLD)+circ(190,400,70,CREAM,'stroke-width="3.5"')+path('M190 400 L190 352 M190 400 L226 418','none','stroke-width="7"')+circ(190,400,8,INK)
    # sticky
    b+=f'<g transform="rotate(7 820 360)">'+rect(730,260,200,200,LAV,10)+lines(752,296,[150,120,140,90],34,WHITE,14)+'</g>'
    return wrap(b+sparkle(150,170,32)+sparkle(870,150,26,ORG)+sparkle(260,560,20,TEAL)+plant(910,600,0.7))
def update():
    b=base(2)+window(150,100,430,260)
    b+=lines(180,165,[300,240],30,SKY,14)+rect(180,250,370,34,CREAM,17,'stroke-width="3.5"')+rect(184,254,250,26,ORG,13,'stroke-width="0"')+text(365,325,'updating\u2026',26,INK,700)
    b+=path('M600 430 L760 380 L900 430 L740 490Z',GOLD)+path('M600 430 L600 560 L740 620 L740 490Z',ORG)+path('M900 430 L900 560 L740 620 L740 490Z','#D9732E')
    b+=path('M600 430 L560 380 L700 340 L760 380Z',BURNT)+path('M900 430 L940 380 L790 340 L740 380Z','#C9622F')
    b+=circ(750,300,62,TEAL)+path('M750 330 L750 270 M722 296 L750 266 L778 296','none','stroke-width="12"').replace(INK,CREAM)
    b+=f'<g transform="translate(260 470)">'+path('M0 60 Q-10 20 30 20 Q40 -20 90 0 Q130 -10 140 30 Q170 30 160 60Z',WHITE)+'</g>'
    return wrap(b+sparkle(100,160,32)+sparkle(860,200,28,ORG)+sparkle(500,530,22,TEAL)+plant(110,590,0.7))
def welcome():
    b=base(-2)
    b+=path('M170 150 L400 120 L600 160 L830 120 L830 500 L600 540 L400 500 L170 540Z',WHITE)+path('M400 120 L400 500 M600 160 L600 540','none','stroke-width="3.5"')
    b+=path('M240 460 C300 380 380 470 450 400 C520 330 560 420 640 330 C700 270 740 300 790 220','none','stroke-width="7" stroke-dasharray="4 18"')
    def pin(x,y,c): return path(f'M{x} {y} C{x-44} {y-60} {x-44} {y-120} {x} {y-120} C{x+44} {y-120} {x+44} {y-60} {x} {y}Z',c)+circ(x,y-82,14,CREAM,'stroke-width="3.5"')
    b+=pin(240,470,ORG)+pin(500,420,TEAL)+pin(790,230,GOLD)
    b+=circ(150,530,0,'none') + circ(860,540,70,CREAM)+path('M860 490 L878 540 L860 590 L842 540Z',ORG)+path('M860 490 L878 540 L842 540Z',INK)
    return wrap(b+bubble(90,60,150,60,'hi!',LAV,30)+sparkle(900,110,30)+sparkle(120,300,24,ORG)+sparkle(680,80,20,TEAL)+plant(60,600,0.5))
def search():
    b=base(4)
    b+=rect(250,120,300,380,WHITE,18)+lines(280,170,[200,150,220,120,180],44,SKY,16)
    b+=rect(520,170,240,300,CREAM,18)+lines(545,215,[170,110,150],44,SAND,16)
    b+=circ(540,360,110,'rgba(255,250,241,0.6)','stroke-width="9"')+path('M618 438 L720 540','none','stroke-width="30"')+path('M618 438 L720 540','none','stroke-width="12"').replace(INK,ORG)
    b+=text(540,395,'?',120,BURNT)
    return wrap(b+sparkle(150,170,32)+sparkle(860,150,26,ORG)+sparkle(220,520,20,TEAL)+plant(910,600,0.7))
def shortcuts():
    b=base(-2)
    def card(x,y,rot,fill,label,sub): return f'<g transform="rotate({rot} {x+150} {y+60})">'+rect(x,y,300,120,fill,20)+text(x+24,y+60,label,44,INK,800,'start')+text(x+24,y+98,sub,24,TEAL,600,'start','Inter')+keycap(x+212,y+22,64,64,CREAM,'\\\\',40).replace('\\\\','\\')+'</g>'
    b+=card(120,110,-6,GOLD,'/hbd','birthday card')+card(250,260,3,MINT,'/thanks','a quick reply')+card(160,410,-3,WHITE,'/inv','invoice')
    b+=keycap(640,200,200,200,ORG,'\\',120)+bubble(690,120,150,60,'Tab',LAV,28)
    return wrap(b+sparkle(880,500,34)+sparkle(110,90,28,ORG)+sparkle(600,560,22,TEAL)+plant(900,600,0.7))

SCENES=[('home',home),('create',create),('manage',manage),('browse',browse),('setup',setup),('empty',empty),('clipboard',clipboard),('update',update),('welcome',welcome),('search',search),('shortcuts',shortcuts)]
if __name__=='__main__':
    out=sys.argv[1] if len(sys.argv)>1 else '.'
    for name,fn in SCENES:
        svg=os.path.join(out,name+'.svg'); open(svg,'w').write(fn())
        subprocess.run(['rsvg-convert','-w','1600','-o',os.path.join(out,f'KeyDoArt-{name}.png'),svg],check=True)
    print('ok')
