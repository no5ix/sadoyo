#include <SwiftUI/SwiftUI.h>
#include <metal_stdlib>
using namespace metal;

[[ stitchable ]] half4 ripple(float2 position, SwiftUI::Layer layer, float2 origin, float time, float amplitude, float frequency, float decay, float speed) {
    float distance = length(position - origin);
    float elapsed = max(0.0, time - distance / max(speed, 1.0));
    float amount = amplitude * sin(frequency * elapsed) * exp(-decay * elapsed);
    float2 direction = normalize(position - origin);
    half4 color = layer.sample(position + amount * direction);
    color.rgb += half((amount / max(amplitude, 1e-3)) * color.a);
    return color;
}
