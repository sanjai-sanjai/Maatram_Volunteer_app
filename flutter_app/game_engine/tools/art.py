"""Turns the photographs of tools/art.mjs into the files the game and the app use. art.py <photos> <pack dir> <app cards dir>"""
import sys,os
from PIL import Image,ImageEnhance
src,pack,app=sys.argv[1:4]
for d in (f'{pack}/slides',f'{pack}/ui',app): os.makedirs(d,exist_ok=True)
for n in ('s01','s02','s03','s04','s05','s06','s09','s10'): im=Image.open(f'{src}/{n}.png').convert('RGB'); im.thumbnail((900,900)); im.save(f'{pack}/slides/{n}.webp',quality=82,method=6)
for n in ('male','female'): im=Image.open(f'{src}/face_{n}.png').convert('RGB').crop((70,40,462,432)).resize((192,192),Image.LANCZOS); im.save(f'{pack}/ui/face_{n}.webp',quality=88,method=6)
for i,n in enumerate(('school_visit','physical_verification','admission_interview','palm_plantation','mock_interview','sangamam')):
    im=Image.open(f'{src}/card{i+1}.png').convert('RGB')
    if n in('admission_interview','mock_interview'): im=im.point([int(255*(v/255)**.78) for v in range(256)]*3)
    ImageEnhance.Color(im).enhance(1.08).resize((600,800),Image.LANCZOS).save(f'{app}/{n}.webp',quality=84,method=6)
