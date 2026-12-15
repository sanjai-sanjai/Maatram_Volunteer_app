import{S as e}from"./story-Dp34wrWN.js";import{h as t}from"./helperFunctions-vPvhfbYo.js";import{i as a,h as o}from"./hdrFilteringFunctions-C8dgfNS5.js";import{p as c}from"./pbrBRDFFunctions-DmU4h37x.js";import"./index-CRyr9vsX.js";const i="hdrIrradianceFilteringPixelShader",n=`#include<helperFunctions>
#include<importanceSampling>
#include<pbrBRDFFunctions>
#include<hdrFilteringFunctions>
var inputTextureSampler: sampler;var inputTexture: texture_cube<f32>;
#ifdef IBL_CDF_FILTERING
var icdfTextureSampler: sampler;var icdfTexture: texture_2d<f32>;
#endif
uniform vFilteringInfo: vec2f;uniform hdrScale: f32;varying direction: vec3f;@fragment
fn main(input: FragmentInputs)->FragmentOutputs {var color: vec3f=irradiance(inputTexture,inputTextureSampler,input.direction,uniforms.vFilteringInfo,0.0,vec3f(1.0),input.direction
#ifdef IBL_CDF_FILTERING
,icdfTexture,icdfTextureSampler
#endif
);fragmentOutputs.color= vec4f(color*uniforms.hdrScale,1.0);}`;e.ShadersStoreWGSL[i]||(e.ShadersStoreWGSL[i]=n);const u=[t,a,c,o];for(const r of u)e.IncludesShadersStoreWGSL[r.name]||(e.IncludesShadersStoreWGSL[r.name]=r.shader);const l={name:i,shader:n};export{l as hdrIrradianceFilteringPixelShaderWGSL};
