#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Chromatic fringing, bloom and a moving metallic specular band.
[[ stitchable ]] half4 waveformSheen(float2 position, SwiftUI::Layer layer, float2 size, float time, float level) {
    float centered = (position.x / max(size.x, 1.0)) * 2.0 - 1.0;
    float offset = (1.0 + 2.2 * level) * centered;
    half4 base = layer.sample(position);
    half4 color = half4(layer.sample(position + float2(offset, 0)).r, base.g, layer.sample(position - float2(offset, 0)).b, base.a);
    half4 bloom = layer.sample(position + float2(3,0)) + layer.sample(position - float2(3,0)) + layer.sample(position + float2(0,3)) + layer.sample(position - float2(0,3));
    color += bloom * half(0.12 + 0.10 * level);
    float phase = fmod(time / 2.8, 2.0);
    float linear = phase < 1.0 ? phase : 2.0 - phase;
    float sweep = linear * linear * (3.0 - 2.0 * linear);
    float band = exp(-pow((position.x / max(size.x, 1.0) - sweep) * 7.0, 2.0));
    color.rgb *= half(1.0 + (0.55 + 0.45 * level) * band);
    return min(color, half4(1.0));
}
