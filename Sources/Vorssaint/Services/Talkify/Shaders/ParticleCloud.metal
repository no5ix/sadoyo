#include <metal_stdlib>
using namespace metal;

struct TalkifyParticle {
    float4 color;
    float radius;
    float lifespan;
    float2 position;
    float2 velocity;
};
struct TalkifyParticleCloudInfo { float2 center; float progress; };

static float talkifyRandom(float2 seed) {
    return fract(sin(dot(seed, float2(12.9898, 78.233))) * 43758.5453);
}

kernel void talkifyCleanParticles(texture2d<half, access::write> output [[texture(0)]], uint2 id [[thread_position_in_grid]]) {
    if (id.x < output.get_width() && id.y < output.get_height()) output.write(half4(0), id);
}

kernel void talkifyDrawParticles(
    texture2d<half, access::write> output [[texture(0)]],
    device TalkifyParticle *particles [[buffer(0)]],
    constant TalkifyParticleCloudInfo &info [[buffer(1)]],
    uint id [[thread_position_in_grid]]
) {
    if (id >= 32) return;
    float width = output.get_width(), height = output.get_height();
    float2 center = float2(width * info.center.x, height * info.center.y);
    TalkifyParticle particle = particles[id];
    float2 position = particle.position;
    float lifespan = particle.lifespan;
    if (length(center - position) < 12.0 || all(position == float2(0.0)) || lifespan > 100.0) {
        float2 seed = position + float2(id, lifespan);
        position = float2(talkifyRandom(seed) * width, talkifyRandom(seed.yx + 1.37) * height);
        lifespan = 0.0;
    } else {
        float2 direction = normalize(center - position);
        position += direction * length(particle.velocity);
        lifespan += 1.0;
    }
    particle.position = position;
    particle.lifespan = lifespan;
    particles[id] = particle;
    half4 tint = half4(particle.color) * half(min(lifespan / 100.0, 1.0) * info.progress);
    int radius = int(particle.radius * info.progress);
    int2 origin = int2(position);
    for (int y = -radius; y <= radius; ++y) {
        for (int x = -radius; x <= radius; ++x) {
            if (x*x + y*y > radius*radius) continue;
            int2 pixel = origin + int2(x,y);
            if (pixel.x >= 0 && pixel.y >= 0 && pixel.x < int(width) && pixel.y < int(height))
                output.write(tint, uint2(pixel));
        }
    }
}
