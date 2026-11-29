#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// "Line boil" as in hand-drawn (rubber hose) cartoons: every frame the outlines are
// slightly displaced, as if redrawn by hand. A few fixed frames are cycled.

static float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

[[ stitchable ]] float2 boil(float2 position, float frame, float amplitude, float scale) {
    float2 seed = float2(frame * 13.7, frame * 29.3);
    float2 p = position / scale + seed;
    float dx = valueNoise(p) - 0.5;
    float dy = valueNoise(p + float2(5.2, 1.3)) - 0.5;
    return position + float2(dx, dy) * 2.0 * amplitude;
}
