#include <metal_stdlib>
using namespace metal;

struct HalationUniforms {
    float4 halationTint;
    float4 lutDomainMin;
    float4 lutDomainMax;
    float exposureEV;
    float halationIntensity;
    float halationThreshold;
    float blurStepPixels;
    float grainAmount;
    float grainSize;
    float vignetteAmount;
    float chromaticAberration;
    float leakIntensity;
    float leakSeed;
    float lutStrength;
    float frameSeed;
};

static inline float3 srgbToLinear(float3 c) {
    float3 low = c / 12.92;
    float3 high = pow(max((c + 0.055) / 1.055, float3(0.0)), float3(2.4));
    return select(high, low, c <= 0.04045);
}

static inline float3 linearToSrgb(float3 c) {
    float3 clamped = max(c, float3(0.0));
    float3 low = clamped * 12.92;
    float3 high = 1.055 * pow(clamped, float3(1.0 / 2.4)) - 0.055;
    return clamp(select(high, low, clamped <= 0.0031308), 0.0, 1.0);
}

static inline float luminance(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

static inline float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

constant float kGaussianWeights[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };

static inline float3 separableGaussianBlur(
    texture2d<float, access::sample> inTexture,
    uint2 gid,
    uint2 outSize,
    float2 axisStepUV
) {
    constexpr sampler linearClamp(address::clamp_to_edge, filter::linear);
    float2 texSize = float2(float(outSize.x), float(outSize.y));
    float2 uv = (float2(gid) + 0.5) / texSize;

    float3 acc = inTexture.sample(linearClamp, uv).rgb * kGaussianWeights[0];
    for (int i = 1; i < 5; ++i) {
        float2 offset = float(i) * axisStepUV;
        acc += inTexture.sample(linearClamp, uv + offset).rgb * kGaussianWeights[i];
        acc += inTexture.sample(linearClamp, uv - offset).rgb * kGaussianWeights[i];
    }
    return acc;
}

/// Pass 1: Unpremultiplies input, applies exposure compensation in linear space, and extracts tinted highlights.
kernel void halationExtractKernel(
    texture2d<float, access::read> inTexture [[texture(0)]],
    texture2d<float, access::write> linearTexture [[texture(1)]],
    texture2d<float, access::write> highlightTexture [[texture(2)]],
    constant HalationUniforms &uniforms [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inTexture.get_width() || gid.y >= inTexture.get_height()) {
        return;
    }

    float4 src = inTexture.read(gid);
    float alpha = src.a;
    float3 unpremul = (alpha > 1e-4) ? (src.rgb / alpha) : float3(0.0);
    float3 linearRGB = srgbToLinear(clamp(unpremul, 0.0, 1.0));
    linearRGB *= exp2(uniforms.exposureEV);

    linearTexture.write(float4(linearRGB, alpha), gid);

    float lum = luminance(linearRGB);
    float excess = max(0.0, lum - uniforms.halationThreshold);
    float normDenom = max(0.05, 1.0 - uniforms.halationThreshold);
    float mask = smoothstep(0.0, normDenom, excess);

    float3 highlight = linearRGB * mask * uniforms.halationTint.rgb;
    highlightTexture.write(float4(highlight, 1.0), gid);
}

/// Pass 2: Box-filters full-res highlights down to 1/4 resolution before wide Gaussian blur.
kernel void downsampleQuarterKernel(
    texture2d<float, access::sample> inTexture [[texture(0)]],
    texture2d<float, access::write> outTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = outTexture.get_width();
    uint height = outTexture.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }

    constexpr sampler linearClamp(address::clamp_to_edge, filter::linear);
    float2 outSize = float2(float(width), float(height));
    float2 uv = (float2(gid) + 0.5) / outSize;
    float2 texel = 1.0 / float2(float(inTexture.get_width()), float(inTexture.get_height()));

    float3 c0 = inTexture.sample(linearClamp, uv + float2(-texel.x, -texel.y)).rgb;
    float3 c1 = inTexture.sample(linearClamp, uv + float2( texel.x, -texel.y)).rgb;
    float3 c2 = inTexture.sample(linearClamp, uv + float2(-texel.x,  texel.y)).rgb;
    float3 c3 = inTexture.sample(linearClamp, uv + float2( texel.x,  texel.y)).rgb;
    outTexture.write(float4((c0 + c1 + c2 + c3) * 0.25, 1.0), gid);
}

/// Pass 3: Horizontal separable 9-tap Gaussian blur on quarter-resolution buffer.
kernel void gaussianBlurHorizontalKernel(
    texture2d<float, access::sample> inTexture [[texture(0)]],
    texture2d<float, access::write> outTexture [[texture(1)]],
    constant HalationUniforms &uniforms [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = outTexture.get_width();
    uint height = outTexture.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }

    float2 axisStep = float2(uniforms.blurStepPixels / float(width), 0.0);
    float3 blurred = separableGaussianBlur(inTexture, gid, uint2(width, height), axisStep);
    outTexture.write(float4(blurred, 1.0), gid);
}

/// Pass 4: Vertical separable 9-tap Gaussian blur on quarter-resolution buffer.
kernel void gaussianBlurVerticalKernel(
    texture2d<float, access::sample> inTexture [[texture(0)]],
    texture2d<float, access::write> outTexture [[texture(1)]],
    constant HalationUniforms &uniforms [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = outTexture.get_width();
    uint height = outTexture.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }

    float2 axisStep = float2(0.0, uniforms.blurStepPixels / float(height));
    float3 blurred = separableGaussianBlur(inTexture, gid, uint2(width, height), axisStep);
    outTexture.write(float4(blurred, 1.0), gid);
}

/// Pass 5: Composites halation glow, 3D LUT color grading, chromatic aberration, grain, vignette, and light leak.
kernel void filmCompositeKernel(
    texture2d<float, access::sample> linearTexture [[texture(0)]],
    texture2d<float, access::sample> halationTexture [[texture(1)]],
    texture3d<float, access::sample> lutTexture [[texture(2)]],
    texture2d<float, access::write> outTexture [[texture(3)]],
    constant HalationUniforms &uniforms [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = outTexture.get_width();
    uint height = outTexture.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }

    constexpr sampler linearClamp(address::clamp_to_edge, filter::linear);
    float2 texSize = float2(float(width), float(height));
    float2 uv = (float2(gid) + 0.5) / texSize;
    float2 centered = uv - 0.5;
    float radialDist = length(centered);

    float4 baseCenter = linearTexture.sample(linearClamp, uv);
    float alpha = baseCenter.a;
    if (alpha <= 1e-4) {
        outTexture.write(float4(0.0), gid);
        return;
    }

    // Radial chromatic aberration in linear space before LUT grading.
    float caShift = uniforms.chromaticAberration * 0.0045 * (radialDist * radialDist);
    float2 caDir = (radialDist > 1e-5) ? (centered / radialDist) : float2(0.0);

    float rSample = linearTexture.sample(linearClamp, uv + caDir * caShift).r;
    float bSample = linearTexture.sample(linearClamp, uv - caDir * caShift).b;
    float3 linearColor = float3(rSample, baseCenter.g, bSample);

    // Screen-blend halation glow in linear RGB space.
    float3 glow = halationTexture.sample(linearClamp, uv).rgb * uniforms.halationIntensity;
    float3 glowClamped = clamp(glow, 0.0, 1.0);
    float3 baseClamped = clamp(linearColor, 0.0, 1.0);
    float3 halatedLinear = 1.0 - (1.0 - baseClamped) * (1.0 - glowClamped);
    halatedLinear += max(linearColor - 1.0, float3(0.0));

    // Convert to sRGB and normalize against the LUT domain before 3D LUT lookup.
    float3 srgb = linearToSrgb(halatedLinear);
    float3 domainSpan = max(uniforms.lutDomainMax.rgb - uniforms.lutDomainMin.rgb, float3(1e-5));
    float3 normalizedInput = clamp((srgb - uniforms.lutDomainMin.rgb) / domainSpan, 0.0, 1.0);

    float lutDim = float(lutTexture.get_width());
    float3 lutCoord = (normalizedInput * (lutDim - 1.0) + 0.5) / lutDim;
    float3 graded = lutTexture.sample(linearClamp, lutCoord).rgb;
    float3 color = mix(srgb, graded, uniforms.lutStrength);

    // Luminance-weighted organic film grain scaled inversely to short-edge resolution.
    float shortEdge = min(texSize.x, texSize.y);
    float grainCell = max(1.0, (shortEdge / 720.0) * uniforms.grainSize);
    float2 grainCoord = floor(float2(gid) / grainCell) + float2(uniforms.frameSeed, uniforms.frameSeed * 1.73);
    float n1 = hash12(grainCoord);
    float n2 = hash12(grainCoord + float2(57.0, 113.0));
    float gaussianApprox = (n1 + n2 - 1.0);
    float lum = luminance(color);
    float midtoneWeight = clamp(4.0 * lum * (1.0 - lum), 0.15, 1.0);
    color += gaussianApprox * uniforms.grainAmount * 0.14 * midtoneWeight;

    // Warm edge light leak when enabled.
    if (uniforms.leakIntensity > 0.001) {
        float edgeMask = smoothstep(0.35, 0.95, 1.0 - uv.x + 0.18 * sin(uv.y * 4.0 + uniforms.leakSeed * 6.28));
        float3 leakColor = float3(1.0, 0.34, 0.09) * edgeMask * uniforms.leakIntensity;
        color = 1.0 - (1.0 - clamp(color, 0.0, 1.0)) * (1.0 - clamp(leakColor, 0.0, 1.0));
    }

    // Subtle optical vignette.
    float vignette = 1.0 - uniforms.vignetteAmount * smoothstep(0.28, 0.85, radialDist);
    color *= clamp(vignette, 0.2, 1.0);

    float3 clampedOut = clamp(color, 0.0, 1.0);
    outTexture.write(float4(clampedOut * alpha, alpha), gid);
}
