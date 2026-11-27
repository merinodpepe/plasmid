#version 440
// Fondo: hélice de ADN 3D que gira y se desplaza + partículas fluidas. Colores de matugen.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 resolution;
    vec4 cPrimary;
    vec4 cSecondary;
    vec4 cTertiary;
    vec4 cSurface;
};

const int PAIRS = 34;
const float SPACING = 0.11;
const float RADIUS = 0.17;

float hash11(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float segDist(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h);
}
// Posición (x,y) y profundidad z de la hebra s (0/1) en el par k.
vec3 strand(float k, float xoff, float s) {
    float ph = k * 0.52 + time * 0.7 + s * 3.14159265;
    return vec3(xoff, RADIUS * sin(ph), RADIUS * cos(ph));
}

void main() {
    vec2 uv = (qt_TexCoord0 * resolution - 0.5 * resolution) / resolution.y;
    // Fondo: degradado radial sutil
    vec3 col = cSurface.rgb * (0.55 + 0.45 * smoothstep(1.3, 0.0, length(uv)));

    // Partículas fluidas (deriva + remolino suave)
    for (int i = 0; i < 36; i++) {
        float fi = float(i);
        float h1 = hash11(fi + 1.0), h2 = hash11(fi + 57.0), h3 = hash11(fi + 131.0);
        vec2 base = vec2(h1, h2);
        base.x = fract(base.x + time * (0.01 + 0.02 * h3));
        base.y = fract(base.y + time * 0.006 * (h1 - 0.5));
        vec2 pp = (base - 0.5) * vec2(resolution.x / resolution.y * 1.1, 1.1);
        pp += 0.04 * vec2(sin(pp.y * 6.0 + time * 0.5 + fi), cos(pp.x * 6.0 + time * 0.4 + fi * 0.7));
        float r = 0.003 + 0.004 * h3;
        float g = exp(-pow(length(uv - pp) / r, 2.0) * 0.6);
        col += mix(cPrimary.rgb, cSecondary.rgb, h2) * g * 0.55;
    }

    // Hélice: eje inclinado
    float tilt = -0.32;
    mat2 R = mat2(cos(tilt), -sin(tilt), sin(tilt), cos(tilt));
    vec2 p = R * (uv - vec2(0.0, 0.02));
    float speed = 0.045;
    float t = time * speed;
    float shift = fract(t / SPACING) * SPACING;
    float base = floor(t / SPACING);
    vec3 acc = vec3(0.0);
    for (int i = -2; i < PAIRS; i++) {
        float k = float(i) + base;               // índice absoluto: la fase continúa al desplazarse
        float x0 = -1.7 + float(i) * SPACING - shift;
        float x1 = x0 + SPACING;
        vec3 a0 = strand(k, x0, 0.0), b0 = strand(k, x0, 1.0);
        vec3 a1 = strand(k + 1.0, x1, 0.0), b1 = strand(k + 1.0, x1, 1.0);
        // Peldaño (par de bases): más brillante cuando está de cara
        float rung = segDist(p, a0.xy, b0.xy);
        float rg = exp(-rung * 260.0);
        acc += cTertiary.rgb * rg * (0.35 + 0.5 * abs(sin(k * 0.52 + time * 0.7)));
        // Esqueleto
        float da = segDist(p, a0.xy, a1.xy), db = segDist(p, b0.xy, b1.xy);
        acc += cPrimary.rgb * exp(-da * 220.0) * (0.45 + 1.2 * (a0.z / RADIUS * 0.5 + 0.5)) * 0.8;
        acc += cSecondary.rgb * exp(-db * 220.0) * (0.45 + 1.2 * (b0.z / RADIUS * 0.5 + 0.5)) * 0.8;
        // Cuentas (esferas) con tamaño por profundidad
        float ra = 0.013 * (1.0 + 0.6 * a0.z / RADIUS), rb = 0.013 * (1.0 + 0.6 * b0.z / RADIUS);
        float sa = smoothstep(ra, ra * 0.55, length(p - a0.xy));
        float sb = smoothstep(rb, rb * 0.55, length(p - b0.xy));
        acc += cPrimary.rgb * sa * (0.7 + 0.8 * (a0.z / RADIUS * 0.5 + 0.5));
        acc += cSecondary.rgb * sb * (0.7 + 0.8 * (b0.z / RADIUS * 0.5 + 0.5));
    }
    col += acc;
    col = col / (1.0 + 0.35 * col);              // tonemap suave
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
