import os
OUT="/home/user/final51/out-"+os.environ.get("SLASH","prompt"); os.makedirs(OUT+"/layers",exist_ok=True)
MODES={
 "hell":   dict(bg=("#0E1626","#05070C"), gold="#E2B55A", gold2="#F3D08A", cyan="#67E8F9", cyan2="#D8FBFF", mint="#5EEAD4", red="#FF4D5E", win=("#1A2436","#0B1220"), halo=0.20, bgtr=0.15),
 "dunkel": dict(bg=("#06080D","#000000"), gold="#EBC171", gold2="#F7DA9C", cyan="#7CEEFB", cyan2="#E6FDFF", mint="#74F0DD", red="#FF6170", win=("#141B28","#070A11"), halo=0.16, bgtr=0.09),
 "getoent":dict(bg=("#121212","#000000"), gold="#A6A6A6", gold2="#C8C8C8", cyan="#FFFFFF", cyan2="#FFFFFF", mint="#D0D0D0", red="#B8B8B8", win=("#2A2A2A","#141414"), halo=0.08, bgtr=0.07),
}
WX0,WY0,WX1,WY1,WR=164,262,860,822,104   # Fenster
TB=WY0+108                                # Titelleiste
CX,CY=518,TB+(WY1-TB)/2-10                 # Code-Mitte
BW=60                                     # Strichstärke Code
def defs(m):
    return f'''<defs>
<linearGradient id="bg" x1="0.15" y1="0" x2="0.85" y2="1"><stop offset="0" stop-color="{m['bg'][0]}"/><stop offset="1" stop-color="{m['bg'][1]}"/></linearGradient>
<radialGradient id="halo" cx="0.5" cy="0.55" r="0.5"><stop offset="0" stop-color="{m['cyan']}" stop-opacity="{m['halo']}"/><stop offset="0.6" stop-color="{m['cyan']}" stop-opacity="{m['halo']*0.25}"/><stop offset="1" stop-color="{m['cyan']}" stop-opacity="0"/></radialGradient>
<linearGradient id="win" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="{m['win'][0]}"/><stop offset="1" stop-color="{m['win'][1]}"/></linearGradient>
<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.15"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0.04"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0.02"/></linearGradient>
<linearGradient id="rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.9"/><stop offset="0.35" stop-color="{m['cyan']}" stop-opacity="0.35"/><stop offset="0.65" stop-color="{m['red']}" stop-opacity="0.22"/><stop offset="1" stop-color="{m['gold']}" stop-opacity="0.7"/></linearGradient>
<linearGradient id="goldg" gradientUnits="userSpaceOnUse" x1="300" y1="430" x2="720" y2="760"><stop offset="0" stop-color="{m['gold2']}"/><stop offset="1" stop-color="{m['gold']}"/></linearGradient>
<linearGradient id="cyang" gradientUnits="userSpaceOnUse" x1="560" y1="430" x2="460" y2="760"><stop offset="0" stop-color="{m['cyan2']}"/><stop offset="0.4" stop-color="{m['cyan']}"/><stop offset="1" stop-color="{m['cyan']}"/></linearGradient>
<linearGradient id="cloudg" gradientUnits="userSpaceOnUse" x1="0" y1="150" x2="0" y2="340"><stop offset="0" stop-color="{m['cyan2']}"/><stop offset="1" stop-color="{m['cyan']}"/></linearGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="16" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<filter id="led" x="-100%" y="-100%" width="300%" height="300%"><feGaussianBlur stdDeviation="7" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<filter id="drop" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="22" stdDeviation="26" flood-color="#000" flood-opacity="0.6"/></filter>
<filter id="cdrop" x="-30%" y="-30%" width="160%" height="180%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="#000" flood-opacity="0.55"/></filter>
</defs>'''
def background(m):
    s='<rect width="1024" height="1024" fill="url(#bg)"/>'
    g=m['gold']; op=m['bgtr']
    for d in ["M384 822 V900 L340 944 V1040","M640 822 V880 L700 940 V1040","M164 520 H110 L70 480 H-10","M860 600 H920 L960 640 H1040"]:
        s+=f'<path d="{d}" fill="none" stroke="{g}" stroke-opacity="{op}" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>'
    s+='<circle cx="512" cy="560" r="470" fill="url(#halo)"/>'
    return s
def window(m, flat=False):
    w,h=WX1-WX0,WY1-WY0
    if flat: return f'<rect x="{WX0}" y="{WY0}" width="{w}" height="{h}" rx="{WR}" fill="{m["win"][0]}"/>'
    s=f'<g filter="url(#drop)"><rect x="{WX0}" y="{WY0}" width="{w}" height="{h}" rx="{WR}" fill="url(#win)"/></g>'
    s+=f'<rect x="{WX0}" y="{WY0}" width="{w}" height="{h}" rx="{WR}" fill="url(#glass)"/>'
    s+=f'<path d="M{WX0+8} {TB} H{WX1-8}" stroke="#FFFFFF" stroke-opacity="0.07" stroke-width="4"/>'
    s+=f'<rect x="{WX0+3}" y="{WY0+3}" width="{w-6}" height="{h-6}" rx="{WR-3}" fill="none" stroke="url(#rim)" stroke-width="6"/>'
    s+=f'<path d="M{WX0+WR} {WY0+14} H{WX1-WR-40}" stroke="#FFFFFF" stroke-opacity="0.32" stroke-width="5" stroke-linecap="round"/>'
    return s
def dots(m, flat=False):
    s=""
    for k,c in enumerate([m["red"],m["gold"],m["mint"]]):
        x=WX0+86+k*56; y=WY0+54
        s+=f'<circle cx="{x}" cy="{y}" r="18" fill="{c}"/>' + ("" if flat else f'<circle cx="{x-5}" cy="{y-6}" r="6" fill="#FFFFFF" opacity="0.45"/>')
    return s
def brackets(m, flat=False):
    if SLASH=="prompt":
        f=m['gold'] if flat else "url(#goldg)"
        pd=f"M{CX-190} {CY-110} L{CX-60} {CY} L{CX-190} {CY+110}"
        r=f'<path d="{pd}" fill="none" stroke="{f}" stroke-width="{BW}" stroke-linecap="round" stroke-linejoin="round"/>'
        if not flat: r+=f'<path d="{pd}" fill="none" stroke="#FFFFFF" stroke-opacity="0.16" stroke-width="9" stroke-linecap="round" stroke-linejoin="round" transform="translate(-3,-5)"/>'
        g='' if flat else f'<rect x="{CX-10}" y="{CY+82}" width="190" height="{BW}" rx="{BW/2}" fill="{m["cyan"]}" filter="url(#led)" opacity="0.6"/>'
        return r+g+f'<rect x="{CX-10}" y="{CY+82}" width="190" height="{BW}" rx="{BW/2}" fill="{m["cyan"]}"/>'
    i,o=(104,222) if SLASH in ("kurz","gold") else (82,200)
    L=f"M{CX-i} {CY-118} L{CX-o} {CY} L{CX-i} {CY+118}"; R=f"M{CX+i} {CY-118} L{CX+o} {CY} L{CX+i} {CY+118}"
    f=m['gold'] if flat else "url(#goldg)"
    s=""
    for d in (L,R):
        s+=f'<path d="{d}" fill="none" stroke="{f}" stroke-width="{BW}" stroke-linecap="round" stroke-linejoin="round"/>'
        if not flat: s+=f'<path d="{d}" fill="none" stroke="#FFFFFF" stroke-opacity="0.16" stroke-width="9" stroke-linecap="round" stroke-linejoin="round" transform="translate(-3,-5)"/>'
    return s
SLASH=os.environ.get("SLASH","prompt")
def slash(m, flat=False):
    if SLASH=="orig":
        d=f"M{CX+46} {CY-150} L{CX-46} {CY+150}"
        if flat: return f'<path d="{d}" stroke="{m["cyan"]}" stroke-width="{BW}" stroke-linecap="round"/>'
        return (f'<path d="{d}" stroke="{m["cyan"]}" stroke-width="{BW}" stroke-linecap="round" filter="url(#glow)" opacity="0.9"/>'
                f'<path d="{d}" stroke="url(#cyang)" stroke-width="{BW}" stroke-linecap="round"/>'
                f'<path d="{d}" stroke="#FFFFFF" stroke-opacity="0.65" stroke-width="16" stroke-linecap="round"/>')
    if SLASH=="kurz":   # gleiche Höhe wie die Klammern, satt Cyan, nur leichter Schein
        d=f"M{CX+34} {CY-112} L{CX-34} {CY+112}"
        g='' if flat else f'<path d="{d}" stroke="{m["cyan"]}" stroke-width="{BW}" stroke-linecap="round" filter="url(#led)" opacity="0.55"/>'
        return g+f'<path d="{d}" stroke="{m["cyan"]}" stroke-width="{BW}" stroke-linecap="round"/>'
    if SLASH=="gold":   # alles Gold, Cyan nur in der Wolke
        d=f"M{CX+34} {CY-112} L{CX-34} {CY+112}"
        return f'<path d="{d}" stroke="{m["gold"] if flat else "url(#goldg)"}" stroke-width="{BW}" stroke-linecap="round"/>'
    if SLASH=="cursor": # < █ > : Cursor-Block statt Schrägstrich
        g='' if flat else f'<rect x="{CX-34}" y="{CY-62}" width="68" height="124" rx="14" fill="{m["cyan"]}" filter="url(#led)" opacity="0.6"/>'
        return g+f'<rect x="{CX-34}" y="{CY-62}" width="68" height="124" rx="14" fill="{m["cyan"]}"/>'
    if SLASH=="prompt": # >_ statt </>
        return ""
# Wolke: eine Kontur aus Bögen, sitzt auf der Titelleisten-Kante rechts oben
CLOUD="M626 330 A52 52 0 0 1 618 228 A76 76 0 0 1 760 196 A60 60 0 0 1 806 330 Z"
def cloud(m, flat=False):
    if flat: return f'<path d="{CLOUD}" fill="{m["cyan"]}"/>'
    s=f'<g filter="url(#cdrop)"><path d="{CLOUD}" fill="{m["cyan"]}" filter="url(#glow)"/></g>'
    s+=f'<path d="{CLOUD}" fill="url(#cloudg)"/>'
    s+=f'<path d="M640 236 A62 62 0 0 1 742 206" fill="none" stroke="#FFFFFF" stroke-opacity="0.75" stroke-width="10" stroke-linecap="round"/>'
    # Upload-Pfeil, ausgestanzt
    s+=f'<path d="M716 312 V256 M690 280 L716 254 L742 280" fill="none" stroke="{m["win"][1]}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.85"/>'
    return s
def svg(body,m): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{defs(m)}{body}</svg>'
for mode,m in MODES.items():
    open(f"{OUT}/AppIcon-{mode}.svg","w").write(svg(f'<g id="background">{background(m)}</g><g id="window">{window(m)}{dots(m)}</g><g id="code">{brackets(m)}{slash(m)}</g><g id="cloud">{cloud(m)}</g>',m))
mk=dict(MODES["getoent"]); mk.update(gold="#FFFFFF",gold2="#FFFFFF",cyan="#FFFFFF",cyan2="#FFFFFF",mint="#FFFFFF",red="#FFFFFF",win=("rgba(255,255,255,0.20)","rgba(255,255,255,0.08)"))
open(f"{OUT}/AppIcon-klar-vorschau.svg","w").write(svg(f'<g>{window(mk)}{dots(mk,True)}<g opacity="0.95">{brackets(mk)}{slash(mk)}</g>{cloud(mk,True)}</g>',mk))
m=MODES["hell"]
open(f"{OUT}/layers/0-hintergrund.svg","w").write(svg(background(m),m))
open(f"{OUT}/layers/1-fenster.svg","w").write(svg(window(m,True),m))
open(f"{OUT}/layers/2-punkte.svg","w").write(svg(dots(m,True),m))
open(f"{OUT}/layers/3-prompt.svg","w").write(svg(brackets(m,True),m))
open(f"{OUT}/layers/4-cursor.svg","w").write(svg(slash(m,True),m))
open(f"{OUT}/layers/5-wolke.svg","w").write(svg(cloud(m,True),m))
