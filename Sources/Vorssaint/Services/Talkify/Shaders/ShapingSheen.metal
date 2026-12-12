#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

[[ stitchable ]] half4 shapingSheen(float2 position, SwiftUI::Layer layer, float2 size, float time, float level, half4 colorA, half4 colorB, half4 colorC) {
    half4 base = layer.sample(position);
    half coverage = base.a;
    if (coverage <= 0.001h) return half4(0.0h);
    float x = position.x / max(size.x, 1.0);
    float ramp = fract(x * 0.85 - time * (0.09 + 0.5 * level));
    half4 color;
    if (ramp < 0.3333) color = mix(colorA, colorB, half(smoothstep(0.0, 0.3333, ramp)));
    else if (ramp < 0.6667) color = mix(colorB, colorC, half(smoothstep(0.3333, 0.6667, ramp)));
    else color = mix(colorC, colorA, half(smoothstep(0.6667, 1.0, ramp)));
    float phase = fmod(time / 2.4, 2.0);
    float linear = phase < 1.0 ? phase : 2.0 - phase;
    float sweep = linear * linear * (3.0 - 2.0 * linear);
    float band = exp(-pow((x - sweep) * 6.0, 2.0));
    color.rgb = min(color.rgb * half((1.0 + (0.25 + 0.55 * level) * band) * (0.62 + 0.38 * level)), half3(1.0h));
    return half4(color.rgb * coverage, coverage);
}
