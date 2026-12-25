#!/usr/bin/env python3
import io, json, math, os, struct, sys, zipfile
from PIL import Image, ImageDraw

CORAL = (254, 86, 99)
ORCHID = (202, 84, 174)
VIOLET = (142, 78, 248)
CYAN = (92, 225, 230)
CORAL_F = [254/255.0, 86/255.0, 99/255.0, 1.0]
ORCHID_F = [202/255.0, 84/255.0, 174/255.0, 1.0]
VIOLET_F = [142/255.0, 78/255.0, 248/255.0, 1.0]
CYAN_F = [92/255.0, 225/255.0, 230/255.0, 1.0]

def _lerp(c1, c2, t):
    return tuple(int(round(c1[i] + (c2[i] - c1[i]) * t)) for i in range(3))

def _grad_color(t):
    t = max(0.0, min(1.0, t))
    return _lerp(CORAL, ORCHID, t * 2.0) if t <= 0.5 else _lerp(ORCHID, VIOLET, (t - 0.5) * 2.0)

def _yt_badge_polygon(cx, cy, w, h, n=24):
    hw, hh = w * 0.5, h * 0.5
    def cubic(p0, p1, p2, p3):
        out = []
        for i in range(n):
            t = i / float(n)
            u = 1.0 - t
            x = (u**3)*p0[0] + 3*(u**2)*t*p1[0] + 3*u*(t**2)*p2[0] + (t**3)*p3[0]
            y = (u**3)*p0[1] + 3*(u**2)*t*p1[1] + 3*u*(t**2)*p2[1] + (t**3)*p3[1]
            out.append((cx + x * hw, cy + y * hh))
        return out
    p_top, p_tr_a, p_tr_b, p_right = (0.0,-1.0), (0.76,-0.96), (0.975,-0.66), (1.0,0.0)
    p_br_a, p_br_b, p_bot = (0.975,0.66), (0.76,0.96), (0.0,1.0)
    p_bl_a, p_bl_b, p_left = (-0.76,0.96), (-0.975,0.66), (-1.0,0.0)
    p_tl_a, p_tl_b = (-0.975,-0.66), (-0.76,-0.96)
    pts = []
    pts += cubic(p_top,(0.45,-1.0),(0.64,-0.985),p_tr_a)
    pts += cubic(p_tr_a,(0.89,-0.925),(0.955,-0.82),p_tr_b)
    pts += cubic(p_tr_b,(0.995,-0.46),(1.0,-0.22),p_right)
    pts += cubic(p_right,(1.0,0.22),(0.995,0.46),p_br_a)
    pts += cubic(p_br_a,(0.955,0.82),(0.89,0.925),p_br_b)
    pts += cubic(p_br_b,(0.64,0.985),(0.45,1.0),p_bot)
    pts += cubic(p_bot,(-0.45,1.0),(-0.64,0.985),p_bl_a)
    pts += cubic(p_bl_a,(-0.89,0.925),(-0.955,0.82),p_bl_b)
    pts += cubic(p_bl_b,(-0.995,0.46),(-1.0,0.22),p_left)
    pts += cubic(p_left,(-1.0,-0.22),(-0.995,-0.46),p_tl_a)
    pts += cubic(p_tl_a,(-0.955,-0.82),(-0.89,-0.925),p_tl_b)
    pts += cubic(p_tl_b,(-0.64,-0.985),(-0.45,-1.0),p_top)
    return pts

def render_brand_badge(width, height, bg_color=None, badge_fill_ratio=0.92, supersample=4):
    W, H = width * supersample, height * supersample
    cx, cy = W * 0.5, H * 0.5
    aspect = 1.425
    mw, mh = W * badge_fill_ratio, H * badge_fill_ratio
    if mw / mh > aspect:
        halo_h, halo_w = mh, mh * aspect
    else:
        halo_w, halo_h = mw, mw / aspect
    pad = halo_w * 0.039
    bw, bh = halo_w - pad * 2.0, halo_h - pad * 2.0
    canvas = Image.new("RGBA", (W, H), (0,0,0,0) if bg_color is None else bg_color)
    hm = Image.new("L", (W, H), 0)
    ImageDraw.Draw(hm).polygon(_yt_badge_polygon(cx, cy, halo_w, halo_h), fill=255)
    canvas = Image.composite(Image.new("RGBA", (W, H), CYAN + (246,)), canvas, hm)
    bm = Image.new("L", (W, H), 0)
    ImageDraw.Draw(bm).polygon(_yt_badge_polygon(cx, cy, bw, bh), fill=255)
    bx0, by0 = cx - bw*0.5, cy - bh*0.5
    x1, y1, x2, y2 = bx0, by0 + bh*0.10, bx0 + bw, by0 + bh*0.90
    dx, dy = x2 - x1, y2 - y1
    denom = dx*dx + dy*dy
    grad = Image.new("RGBA", (W, H), (0,0,0,0))
    lut = [_grad_color(i/255.0) + (255,) for i in range(256)]
    gpx = grad.load()
    for y in range(max(0,int(math.floor(by0))-2), min(H,int(math.ceil(by0+bh))+2)):
        py = (y - y1) * dy
        for x in range(max(0,int(math.floor(bx0))-2), min(W,int(math.ceil(bx0+bw))+2)):
            t = ((x - x1) * dx + py) / denom
            gpx[x, y] = lut[0 if t <= 0.0 else (255 if t >= 1.0 else int(t * 255.0))]
    canvas = Image.composite(grad, canvas, bm)
    tw, th = bw * 0.255, bh * 0.415
    tx, ty = cx + bw * 0.022, cy
    ImageDraw.Draw(canvas).polygon([(tx-tw*0.48, ty-th*0.5), (tx-tw*0.48, ty+th*0.5), (tx+tw*0.52, ty)], fill=(255,255,255,255))
    out = canvas.resize((width, height), Image.Resampling.LANCZOS)
    return out.convert("RGB") if (bg_color is not None and bg_color[3] == 255) else out
def _is_red(c): return isinstance(c, list) and len(c) >= 3 and c[0] > 0.85 and c[1] < 0.15 and c[2] < 0.30
def _is_mag(c): return isinstance(c, list) and len(c) >= 3 and c[0] > 0.85 and 0.08 < c[1] < 0.30 and c[2] > 0.45

def _recolor(cp, red_rep, mag_rep):
    if not isinstance(cp, dict): return False
    ch = False
    if cp.get("a") == 0 and isinstance(cp.get("k"), list):
        if _is_red(cp["k"]): cp["k"] = list(red_rep); ch = True
        elif _is_mag(cp["k"]): cp["k"] = list(mag_rep); ch = True
    elif cp.get("a") == 1 and isinstance(cp.get("k"), list):
        for kf in cp["k"]:
            if not isinstance(kf, dict): continue
            for k in ("s", "e"):
                if isinstance(kf.get(k), list):
                    if _is_red(kf[k]): kf[k] = list(red_rep); ch = True
                    elif _is_mag(kf[k]): kf[k] = list(mag_rep); ch = True
    return ch

def _add_halo(layer, sw):
    shapes = layer.get("shapes")
    if not isinstance(shapes, list) or any(isinstance(s, dict) and s.get("nm") == "YouModCyanHalo" for s in shapes): return False
    st = {"ty":"st","c":{"a":0,"k":list(CYAN_F),"ix":3},"o":{"a":0,"k":95,"ix":4},"w":{"a":0,"k":sw,"ix":5},"lc":2,"lj":2,"ml":4,"bm":0,"nm":"YouModCyanHalo","mn":"ADBE Vector Graphic - Stroke","hd":False}
    idx = next((i+1 for i,s in enumerate(shapes) if isinstance(s,dict) and s.get("ty") in ("fl","gf")), len(shapes))
    shapes.insert(idx, st)
    return True

def patch_lottie(data, fn):
    doc = json.loads(data.decode("utf-8"))
    is_cairo = "cold_start" in fn.lower()
    ch = 0
    def ws(shapes, nm=""):
        nonlocal ch
        for s in (shapes or []):
            if not isinstance(s, dict): continue
            ty = s.get("ty")
            if ty == "gr": ws(s.get("it", []), nm)
            elif ty in ("fl", "st"):
                rt = VIOLET_F if nm in ("R","1","PlayB") else (ORCHID_F if nm == "Icon" else CORAL_F)
                if _recolor(s.get("c"), rt, CORAL_F): ch += 1
    def wl(layers):
        nonlocal ch
        for l in (layers or []):
            nm = l.get("nm", "")
            if "shapes" in l:
                ws(l["shapes"], nm)
                if nm == "Icon" and _add_halo(l, 5.5 if is_cairo else 6.0): ch += 1
    wl(doc.get("layers", []))
    for a in doc.get("assets", []):
        if "layers" in a: wl(a["layers"])
    return (json.dumps(doc, separators=(",",":")).encode("utf-8"), ch) if ch else (data, 0)

def _png_dim(data):
    i = data.find(b"IHDR")
    return struct.unpack(">II", data[i+4:i+12]) if (i != -1 and len(data) >= i+12) else Image.open(io.BytesIO(data)).size

def patch_ipa(ipa_path):
    tmp, patched = ipa_path + ".brandtmp", []
    with zipfile.ZipFile(ipa_path, "r") as zin, zipfile.ZipFile(tmp, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zout:
        for info in zin.infolist():
            name, data = info.filename, zin.read(info.filename)
            base, low = os.path.basename(name), os.path.basename(name).lower()
            if name.startswith("Payload/YouTube.app/LaunchImageStoryboardCairo") and low.endswith(".png"):
                w, h = _png_dim(data)
                buf = io.BytesIO(); render_brand_badge(w, h, None, 0.94, 4).save(buf, format="PNG", optimize=True); data = buf.getvalue()
                patched.append(f"{name} ({w}x{h})")
            elif name.startswith("Payload/YouTube.app/logo_youtube") and low.endswith(".png"):
                w, h = _png_dim(data)
                buf = io.BytesIO(); render_brand_badge(w, h, (255,255,255,255), 0.76, 4).save(buf, format="PNG", optimize=True); data = buf.getvalue()
                patched.append(f"{name} ({w}x{h})")
            elif low in ("yt_cairo_cold_start_animation_dark.json","yt_cairo_cold_start_animation_light.json","yt_mnemonic_youtube_splash_v09_dark.json","yt_mnemonic_youtube_splash_v09_light.json"):
                nd, c = patch_lottie(data, base)
                if c: data = nd; patched.append(f"{name} ({c} edits)")
            ni = zipfile.ZipInfo(filename=info.filename, date_time=info.date_time)
            ni.compress_type, ni.external_attr, ni.flag_bits = info.compress_type, info.external_attr, info.flag_bits
            zout.writestr(ni, data)
    os.replace(tmp, ipa_path)
    print(f"Patched {len(patched)} brand assets:", patched)

if __name__ == "__main__":
    patch_ipa(sys.argv[1])
