import{S as r}from"./story-Dp34wrWN.js";import{h as o}from"./helperFunctions-CTG8EBZr.js";import{i as t,h as a}from"./hdrFilteringFunctions-DTukc_DU.js";import{p as c}from"./pbrBRDFFunctions-BJn5shkn.js";import"./index-CRyr9vsX.js";const i="hdrFilteringPixelShader",n=`#include<helperFunctions>
#include<importanceSampling>
#include<pbrBRDFFunctions>
#include<hdrFilteringFunctions>
uniform float alphaG;uniform samplerCube inputTexture;uniform vec2 vFilteringInfo;uniform float hdrScale;varying vec3 direction;void main() {vec3 color=radiance(alphaG,inputTexture,direction,vFilteringInfo);gl_FragColor=vec4(color*hdrScale,1.0);}`;r.ShadersStore[i]||(r.ShadersStore[i]=n);const l=[o,t,c,a];for(const e of l)r.IncludesShadersStore[e.name]||(r.IncludesShadersStore[e.name]=e.shader);const p={name:i,shader:n};export{p as hdrFilteringPixelShader};
