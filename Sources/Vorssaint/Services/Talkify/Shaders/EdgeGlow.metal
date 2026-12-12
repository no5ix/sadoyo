#include <metal_stdlib>
using namespace metal;

// Voice-reactive radial mask for the glowing Notch silhouette.
[[ stitchable ]] half4 edgeGlow(float2 position, half4 color, float2 origin, float2 size, float amplitude, float progress) {
    float2 uv = position / max(size, float2(1.0));
    float2 source = origin / max(size, float2(1.0));
    float distance = length(uv - source);
    float intensity = smoothstep(0.0, 1.0, progress) * exp(-distance * distance) * amplitude;
    intensity *= smoothstep(0.0, 1.0, 1.0 - distance / max(progress, 1e-3));
    return color * half(intensity);
}
