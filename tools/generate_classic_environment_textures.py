#!/usr/bin/env python3
"""Generate lightweight, tileable classic military environment textures.

Requirements: Python 3, Pillow, NumPy
Run from project root: python tools/generate_classic_environment_textures.py
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageFilter, ImageDraw

OUT = Path("assets/textures/terrain")
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(20261129)

def periodic_noise(w, h, cells, seed):
    r = np.random.default_rng(seed)
    grid = r.random((cells, cells), dtype=np.float32)
    img = Image.fromarray(np.uint8(grid * 255)).resize((w, h), Image.Resampling.BICUBIC)
    # Blend opposite edges so the repeat seam is not visible.
    a = np.asarray(img, dtype=np.float32) / 255.0
    edge = max(8, min(w, h) // 24)
    for k in range(edge):
        t = k / max(1, edge - 1)
        a[:, k] = a[:, k] * t + a[:, w-edge+k] * (1-t)
        a[k, :] = a[k, :] * t + a[h-edge+k, :] * (1-t)
    return a

def fbm(w, h, seed, octaves=5):
    result = np.zeros((h, w), np.float32)
    total = 0.0
    for i in range(octaves):
        weight = 0.55 ** i
        result += periodic_noise(w, h, max(3, 5 * (2 ** i)), seed + i * 31) * weight
        total += weight
    return result / total

def colorize(n, low, high):
    t = np.clip(n, 0, 1)[..., None]
    lo = np.array(low, dtype=np.float32)
    hi = np.array(high, dtype=np.float32)
    return np.uint8(np.clip(lo + (hi-lo)*t, 0, 255))

def save_rgb(name, arr):
    Image.fromarray(np.uint8(np.clip(arr, 0, 255)), "RGB").save(OUT/name, optimize=True)

# Dry field: olive grass, dusty sand, dark gravel patches and fine grain.
w = h = 1024
n = fbm(w, h, 110, 6)
fine = periodic_noise(w, h, 180, 901)
gravel = periodic_noise(w, h, 46, 902)
base = colorize(n, (78,72,51), (147,134,100)).astype(np.float32)
dark = np.clip((0.43-gravel)*2.4, 0, 0.58)[...,None]
base = base*(1-dark) + np.array((78,72,54),np.float32)*dark
olive = np.clip((0.60-n)*0.85,0,0.48)[...,None]
base = base*(1-olive) + np.array((104,107,73),np.float32)*olive
grain = (fine-0.5)[...,None]*17
save_rgb("ground_field.png", base+grain)

# Macro variation: large dust scuffs and faint tire arcs.
w = h = 512
macro = fbm(w,h,120,5)
yy,xx=np.mgrid[0:h,0:w]
tire = np.zeros((h,w),np.float32)
for offset in (-0.12,0.0,0.12):
    curve = np.abs((yy/h) - (0.52 + 0.11*np.sin((xx/w)*math.pi*2 + offset*8)))
    tire += np.exp(-curve*180)*0.07
m = np.clip(0.72 + (macro-0.5)*0.52 - tire,0.40,1.10)
macro_rgb=np.stack([m*255,m*249,m*232],axis=-1)
save_rgb("ground_macro.png",macro_rgb)

# Dry mountain rock with weathered vertical erosion bands.
w = h = 1024
rock_n=fbm(w,h,130,6)
yy,xx=np.mgrid[0:h,0:w]
strata=(np.sin(xx*0.052 + np.sin(yy*0.018)*2.2)+np.sin(xx*0.113+1.7))*0.035
erosion=np.clip((periodic_noise(w,h,110,131)-0.58)*0.18,-0.10,0.08)
rock= colorize(np.clip(rock_n+strata+erosion,0,1),(91,87,66),(124,116,93))
save_rgb("mountain_rock.png",rock)

# Panorama cloud generator: equirectangular, horizon at lower half.
def sky_panorama(name, top, horizon, cloud_seed, dusk=False, night=False):
    w,h=2048,1024
    yy,xx=np.mgrid[0:h,0:w]
    v=yy/(h-1)
    top=np.array(top,np.float32); hor=np.array(horizon,np.float32)
    t=np.clip(v/0.76,0,1)[...,None]
    sky=top[None,None,:]*(1-t)+hor[None,None,:]*t
    cloud=fbm(w,h//2,cloud_seed,5)
    cloud=np.asarray(Image.fromarray(np.uint8(cloud*255)).resize((w,h),Image.Resampling.BILINEAR),dtype=np.float32)/255
    cloud_mask=np.clip((cloud-0.53)*4.3,0,0.76)
    cloud_mask*=np.clip((v-0.12)/0.28,0,1)*np.clip((0.98-v)/0.30,0,1)
    shade=np.clip((cloud-0.46)*3.0,0,0.45)
    cloud_rgb=np.zeros_like(sky)
    if night:
        cloud_rgb[:]=np.array((75,91,119),np.float32)
    elif dusk:
        cloud_rgb[:]=np.array((235,190,160),np.float32)
    else:
        cloud_rgb[:]=np.array((246,247,244),np.float32)
    sky=sky*(1-cloud_mask[...,None])+cloud_rgb*cloud_mask[...,None]
    sky-=shade[...,None]*np.array((28,30,34),np.float32)
    # Soft horizon haze.
    haze=np.clip((v-0.70)/0.25,0,0.35)[...,None]
    haze_color=np.array((212,226,239),np.float32)
    if dusk: haze_color=np.array((210,160,145),np.float32)
    if night: haze_color=np.array((48,64,91),np.float32)
    sky=sky*(1-haze)+haze_color*haze
    save_rgb(name,sky)

sky_panorama("sky_clouds_day.png",(74,123,199),(212,226,240),141)
sky_panorama("sky_clouds_dusk.png",(67,74,120),(218,151,120),142,True)
sky_panorama("sky_clouds_night.png",(9,18,43),(43,61,86),143,night=True)

# Weathered concrete: pale upper wall, mud staining at the base and hairline cracks.
w=h=512
n=fbm(w,h,150,5); yy,xx=np.mgrid[0:h,0:w]
dirt=np.clip((yy/h-0.70)*2.5,0,0.72)
stain=np.clip((periodic_noise(w,h,30,151)-0.55)*0.45,0,0.18)
concrete=colorize(n,(190,185,174),(218,214,203)).astype(np.float32)
concrete=concrete*(1-dirt[...,None]*0.48)+np.array((107,96,82),np.float32)*dirt[...,None]*0.48
concrete=concrete*(1-stain[...,None])+np.array((115,104,89),np.float32)*stain[...,None]
cracks=np.zeros((h,w),np.float32)
for _ in range(32):
    x=int(rng.integers(0,w)); y=int(rng.integers(0,h)); length=int(rng.integers(12,65))
    for j in range(length):
        x=max(0,min(w-1,x+int(rng.integers(-1,2))))
        y=max(0,min(h-1,y+1))
        cracks[y,x]=0.28
concrete*=1-cracks[...,None]
save_rgb("wall_concrete_weathered.png",concrete)

# Faded diagonal red/dirty-white canvas.
w=h=512
yy,xx=np.mgrid[0:h,0:w]
stripe=((xx+yy*0.72)//42)%2
canvas=np.where(stripe[...,None]==0,np.array((181,68,52),np.float32),np.array((221,215,203),np.float32))
fabric=fbm(w,h,160,4)
canvas*=0.91+fabric[...,None]*0.13
save_rgb("tarp_red_white.png",canvas)

# Dusty corrugated hangar metal with panel seams and vent grille.
w=h=512
yy,xx=np.mgrid[0:h,0:w]
metal_n=fbm(w,h,170,5)
rib=(np.sin(xx*0.22)*0.045+np.sin(xx*0.44)*0.018)
panels=((xx%128)<3)*0.25
hangar=colorize(metal_n,(112,119,117),(174,177,168)).astype(np.float32)
hangar=hangar*(1+rib[...,None]-panels[...,None])
vent=((yy>90)&(yy<170)&((xx%128)>16)&((xx%128)<112))
vent_lines=((yy%9)<3)&vent
hangar[vent_lines]=np.array((47,54,54),np.float32)
save_rgb("hangar_metal.png",hangar)

# Large pale segmented silo panels with vertical seams and subtle rust.
w=h=512
yy,xx=np.mgrid[0:h,0:w]
silo_n=fbm(w,h,180,4)
seams=(np.sin(xx*0.098)>0.985).astype(np.float32)*0.18
rust=np.clip((periodic_noise(w,h,24,181)-0.78)*0.5,0,0.12)
silo=colorize(silo_n,(151,157,153),(211,214,205)).astype(np.float32)
silo=silo*(1-seams[...,None])+np.array((91,99,99),np.float32)*seams[...,None]
silo=silo*(1-rust[...,None])+np.array((133,91,66),np.float32)*rust[...,None]
save_rgb("silo_metal.png",silo)

print("Generated texture files:")
for p in sorted(OUT.glob("*.png")):
    im=Image.open(p)
    im.verify()
    im=Image.open(p)
    print(f"{p}: {im.size}, {im.mode}, {p.stat().st_size:,} bytes")
