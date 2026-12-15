import{S as e}from"./story-Dp34wrWN.js";import{h as o}from"./helperFunctions-CTG8EBZr.js";import{i as t,h as c}from"./hdrFilteringFunctions-DTukc_DU.js";import{p as a}from"./pbrBRDFFunctions-BJn5shkn.js";import"./index-CRyr9vsX.js";const i="hdrIrradianceFilteringPixelShader",n=`#include<helperFunctions>
#include<importanceSampling>
#include<pbrBRDFFunctions>
#include<hdrFilteringFunctions>
uniform samplerCube inputTexture;
#ifdef IBL_CDF_FILTERING
uniform sampler2D icdfTexture;
#endif
uniform vec2 vFilteringInfo;uniform float hdrScale;varying vec3 direction;void main() {vec3 color=irradiance(inputTexture,direction,vFilteringInfo,0.0,vec3(1.0),direction
#ifdef IBL_CDF_FILTERING
,icdfTexture
#endif
);gl_FragColor=vec4(color*hdrScale,1.0);}`;e.ShadersStore[i]||(e.ShadersStore[i]=n);const d=[o,t,a,c];for(const r of d)e.IncludesShadersStore[r.name]||(e.IncludesShadersStore[r.name]=r.shader);const h={name:i,shader:n};export{h as hdrIrradianceFilteringPixelShader};
