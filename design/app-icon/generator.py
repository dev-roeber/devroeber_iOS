import os, math
OUT="/home/user/final/out"; os.makedirs(OUT+"/layers",exist_ok=True)
GOLD="#E2B55A"; CYAN="#67E8F9"; MINT="#5EEAD4"; RED="#FF4D5E"
MODES={
 "hell":   dict(bg=("#0E1626","#05070C"), gold=GOLD, gold2="#F3D08A", cyan=CYAN, mint=MINT, red=RED, chip=("#1A2436","#0B1220"), chipop=1, halo=0.22, bgtr=0.16, core="#FFFFFF"),
 "dunkel": dict(bg=("#06080D","#000000"), gold="#EBC171", gold2="#F7DA9C", cyan="#7CEEFB", mint="#74F0DD", red="#FF6170", chip=("#141B28","#070A11"), chipop=1, halo=0.18, bgtr=0.10, core="#FFFFFF"),
 "getoent":dict(bg=("#121212","#000000"), gold="#9A9A9A", gold2="#BEBEBE", cyan="#FFFFFF", mint="#D6D6D6", red="#B0B0B0", chip=("#2A2A2A","#141414"), chipop=1, halo=0.10, bgtr=0.08, core="#FFFFFF"),
}
C=512; CH0=292; CH1=732; CHR=92   # chip 440x440
OFF=[-165,-55,55,165]; PW=34; PIN_OUT=186; PAD_R=21
R=92; SW=66
# d-Geometrie, optisch zentriert
stem_top_k=2.05
def dgeo():
    # bowl circle center (bx,by) radius R, stem at bx+R from by-stem_top_k*R to by+R
    w = 2*R+SW; h=(stem_top_k*R+R)+SW
    bx = C - w/2 + SW/2 + R + 6     # +6 optischer Ausgleich (Stamm wirkt schwerer)
    by = C - h/2 + SW/2 + stem_top_k*R + 4
    return bx,by
BX,BY=dgeo()
def dpath():
    sx=BX+R
    return f"M{sx:.1f} {BY-stem_top_k*R:.1f} V{BY+R:.1f} M{sx:.1f} {BY:.1f} A{R} {R} 0 1 0 {sx:.1f} {BY+0.01:.2f}"

def defs(m):
    return f'''<defs>
<linearGradient id="bg" x1="0.15" y1="0" x2="0.85" y2="1"><stop offset="0" stop-color="{m['bg'][0]}"/><stop offset="1" stop-color="{m['bg'][1]}"/></linearGradient>
<radialGradient id="halo" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="{m['cyan']}" stop-opacity="{m['halo']}"/><stop offset="0.6" stop-color="{m['cyan']}" stop-opacity="{m['halo']*0.25}"/><stop offset="1" stop-color="{m['cyan']}" stop-opacity="0"/></radialGradient>
<linearGradient id="chip" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="{m['chip'][0]}"/><stop offset="1" stop-color="{m['chip'][1]}"/></linearGradient>
<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.16"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0.04"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0.02"/></linearGradient>
<linearGradient id="rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.9"/><stop offset="0.35" stop-color="{m['cyan']}" stop-opacity="0.35"/><stop offset="0.65" stop-color="{m['red']}" stop-opacity="0.22"/><stop offset="1" stop-color="{m['gold']}" stop-opacity="0.7"/></linearGradient>
<linearGradient id="pin" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1024" y2="1024"><stop offset="0" stop-color="{m['gold2']}"/><stop offset="1" stop-color="{m['gold']}"/></linearGradient>
<linearGradient id="dg" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="#E6FCFF"/><stop offset="0.35" stop-color="{m['cyan']}"/><stop offset="1" stop-color="{m['cyan']}"/></linearGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="16" result="b"/><feComponentTransfer in="b" result="b2"><feFuncA type="linear" slope="0.9"/></feComponentTransfer><feMerge><feMergeNode in="b2"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<filter id="led" x="-100%" y="-100%" width="300%" height="300%"><feGaussianBlur stdDeviation="9" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<filter id="drop" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="22" stdDeviation="26" flood-color="#000" flood-opacity="0.6"/></filter>
</defs>'''

def background(m):
    s='<rect width="1024" height="1024" fill="url(#bg)"/>'
    # Leiterbahnen setzen die Pins bis zum Rand fort (ruhig, symmetrisch, 45°-Knicke)
    op=m['bgtr']; g=m['gold']
    for o in OFF:
        for side in range(4):
            def T(x,y):  # rotate around center
                for _ in range(side): x,y = 1024-y, x
                return x,y
            x0,y0=C+o, PIN_OUT-PAD_R-6
            bend = 40 if o<0 else -40
            pts=[(x0,y0),(x0,110),(x0+bend,70),(x0+bend,-10)] if abs(o)<100 else [(x0,y0),(x0,130),(x0+bend*1.6,130-64),(x0+bend*1.6,-10)]
            pts=[T(*p) for p in pts]
            d="M"+" L".join(f"{x:.0f} {y:.0f}" for x,y in pts)
            s+=f'<path d="{d}" fill="none" stroke="{g}" stroke-opacity="{op}" stroke-width="12" stroke-linejoin="round" stroke-linecap="round"/>'
    s+='<circle cx="512" cy="512" r="470" fill="url(#halo)"/>'
    return s

def pins(m, flat=False):
    s=""; fill = m['gold'] if flat else "url(#pin)"
    for side in range(4):
        for i,o in enumerate(OFF):
            x=C+o
            def T(x,y):
                for _ in range(side): x,y = 1024-y, x
                return x,y
            (x1,y1),(x2,y2)=T(x,CH0+8),T(x,PIN_OUT)
            s+=f'<path d="M{x1:.0f} {y1:.0f} L{x2:.0f} {y2:.0f}" stroke="{fill}" stroke-width="{PW}" stroke-linecap="butt"/>'
            px,py=T(x,PIN_OUT-PAD_R+4)
            lit=None
            if side==0 and i==2: lit=m['cyan']
            if side==1 and i==1: lit=m['mint']
            if lit and not flat:
                s+=f'<circle cx="{px:.0f}" cy="{py:.0f}" r="{PAD_R+6}" fill="{lit}" filter="url(#led)"/><circle cx="{px:.0f}" cy="{py:.0f}" r="{PAD_R-6}" fill="#FFFFFF"/>'
            else:
                s+=f'<circle cx="{px:.0f}" cy="{py:.0f}" r="{PAD_R+6}" fill="{fill}"/><circle cx="{px:.0f}" cy="{py:.0f}" r="{PAD_R-7}" fill="{m["bg"][1]}"/>'
    return s

def chip(m, flat=False):
    w=CH1-CH0
    if flat:
        return f'<rect x="{CH0}" y="{CH0}" width="{w}" height="{w}" rx="{CHR}" fill="{m["chip"][0]}"/>'
    s=f'<g filter="url(#drop)"><rect x="{CH0}" y="{CH0}" width="{w}" height="{w}" rx="{CHR}" fill="url(#chip)"/></g>'
    s+=f'<rect x="{CH0}" y="{CH0}" width="{w}" height="{w}" rx="{CHR}" fill="url(#glass)"/>'
    s+=f'<rect x="{CH0+3}" y="{CH0+3}" width="{w-6}" height="{w-6}" rx="{CHR-3}" fill="none" stroke="url(#rim)" stroke-width="6"/>'
    # Glanzkante oben
    s+=f'<path d="M{CH0+CHR} {CH0+14} H{CH1-CHR}" stroke="#FFFFFF" stroke-opacity="0.35" stroke-width="5" stroke-linecap="round"/>'
    # Pin-1-Markierung
    s+=f'<circle cx="{CH0+62}" cy="{CH0+62}" r="15" fill="{m["gold"]}"/>'
    return s

def glyph(m, flat=False):
    d=dpath()
    if flat:
        return f'<path d="{d}" fill="none" stroke="{m["cyan"]}" stroke-width="{SW}" stroke-linecap="round"/>'
    s=f'<path d="{d}" fill="none" stroke="{m["cyan"]}" stroke-width="{SW}" stroke-linecap="round" filter="url(#glow)" opacity="0.9"/>'
    s+=f'<path d="{d}" fill="none" stroke="url(#dg)" stroke-width="{SW}" stroke-linecap="round"/>'
    s+=f'<path d="{d}" fill="none" stroke="{m["core"]}" stroke-opacity="0.7" stroke-width="{SW*0.26:.0f}" stroke-linecap="round"/>'
    return s

def svg(body,m): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{defs(m)}{body}</svg>'
for mode,m in MODES.items():
    open(f"{OUT}/AppIcon-{mode}.svg","w").write(svg(f'<g id="background">{background(m)}</g><g id="pins">{pins(m)}</g><g id="chip">{chip(m)}</g><g id="glyph">{glyph(m)}</g>',m))
# Klar-Vorschau: ohne Hintergrund, weiß
mk=dict(MODES["getoent"]); mk.update(gold="#FFFFFF",gold2="#FFFFFF",cyan="#FFFFFF",mint="#FFFFFF",chip=("rgba(255,255,255,0.22)","rgba(255,255,255,0.10)"),bg=("#000","#000"))
open(f"{OUT}/AppIcon-klar-vorschau.svg","w").write(svg(f'<g opacity="0.92"><g id="pins" opacity="0.7">{pins(mk,flat=True)}</g><g id="chip">{chip(mk)}</g><g id="glyph">{glyph(mk)}</g></g>',mk).replace(f'fill="{mk["bg"][1]}"','fill="rgba(0,0,0,0.25)"'))
# Icon-Composer-Ebenen: flach, ohne Effekte (Glas, Schatten, Glanz macht Icon Composer)
m=MODES["hell"]
open(f"{OUT}/layers/0-hintergrund.svg","w").write(svg(background(m),m))
open(f"{OUT}/layers/1-pins.svg","w").write(svg(pins(m,flat=True).replace(f'fill="{m["bg"][1]}"','fill="#05070C"'),m))
open(f"{OUT}/layers/2-chip.svg","w").write(svg(chip(m,flat=True)+f'<circle cx="{CH0+62}" cy="{CH0+62}" r="15" fill="{m["gold"]}"/>',m))
open(f"{OUT}/layers/3-d.svg","w").write(svg(glyph(m,flat=True),m))
print(BX,BY)
