"""Textures and sky for the pack: python prep.py <polyhaven dir> <world dir> <pack dir>"""
import sys,os
os.environ['OPENCV_IO_ENABLE_OPENEXR']='1'
import cv2,numpy as np
PH,WD,PK=sys.argv[1:4]; os.makedirs(PK+'/tex',exist_ok=True); os.makedirs(PK+'/world',exist_ok=True)
def save(n,a,q): cv2.imwrite(f'{PK}/tex/{n}.webp',a,[cv2.IMWRITE_WEBP_QUALITY,q]); print(n,a.shape,os.path.getsize(f'{PK}/tex/{n}.webp')//1024,'KB')
for n,src,sz,k in(('plaster','painted_plaster_wall',1024,.5),('tile','granite_tile',1024,.9),('dirt','dirt_aerial_03',1024,1),('paver','interlocking_concrete_pavers',1024,.9),('asphalt','asphalt_02',512,.9),('wood','wood_table_001',512,.8)):
    a=cv2.resize(cv2.imread(f'{PH}/{src}/Diffuse.jpg'),(sz,sz),interpolation=cv2.INTER_AREA).astype(np.float32)/255
    m=a.mean((0,1)); g=a.mean(-1,keepdims=True); d=(a/m*.35+(g/g.mean())*.65-1)*k+1
    # take out large blotches so the tiling does not show
    lo=cv2.resize(cv2.GaussianBlur(np.tile(cv2.resize(d,(64,64),interpolation=cv2.INTER_AREA),(3,3,1)),(0,0),64/9)[64:128,64:128],(sz,sz),interpolation=cv2.INTER_CUBIC); d=d/(.35+.65*lo)
    save(n,(np.clip(d*.5,0,1)*255).astype(np.uint8),80)
    nr=cv2.resize(cv2.imread(f'{PH}/{src}/nor_gl.jpg'),(512,512),interpolation=cv2.INTER_AREA); save(n+'_n',nr,80)
h=cv2.imread(f'{PH}/kloofendal_48d_partly_cloudy_puresky/kloofendal_48d_partly_cloudy_puresky.hdr',cv2.IMREAD_UNCHANGED)
H,W=h.shape[:2]; y,x=np.unravel_index(cv2.GaussianBlur(h.sum(-1),(0,0),3).argmax(),(H,W)); az=(x+.5)/W*2*np.pi; print('sky sun u',x/W,'el',90-180*y/H)
env=np.clip(cv2.resize(h,(512,256),interpolation=cv2.INTER_AREA),0,6); low=env[128:]; env[128:]=np.array([.16,.21,.28])*1.3+0*low
cv2.imwrite(PK+'/world/sky.hdr',env); print('hdr',os.path.getsize(PK+'/world/sky.hdr')//1024)
up=h[:H//2]; up=cv2.resize(up,(2048,512),interpolation=cv2.INTER_CUBIC); v=np.clip(up/1.55*.95,0,1)**(1/2.2); save('sky',(np.clip(v,0,1)[::-1]*255).astype(np.uint8),86)
for g in('room','ground','bldg','home','college'):
    a=cv2.imread(f'{WD}/lm_{g}.png')[...,:3]; save('lm_'+g,a,88)
