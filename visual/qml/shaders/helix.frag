#version 440
// Fondo: hélice de ADN 3D épica (perspectiva, z-buffer, esferas y tubos con iluminación), lenta y fluida.
// Colores de matugen. `time` en segundos (el giro es muy lento a propósito).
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

const int PAIRS = 30;
const float SPACING = 0.15;
const float RADIUS = 0.26;
const float TURN = 0.50;          // radianes de giro entre pares consecutivos
const vec3 LIGHT = vec3(-0.45, 0.55, 0.70);

float hash11(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

// Proyección: eje de la hélice inclinado en el plano y metido en profundidad (el lado izquierdo está más cerca).
vec3 project(vec3 p, out float scale) {
    float yaw = 0.62;
    vec3 q = vec3(p.x * cos(yaw) + p.z * sin(yaw), p.y, -p.x * sin(yaw) + p.z * cos(yaw));
    scale = 1.35 / (1.35 - q.z * 0.8);
    float roll = -0.38;
    vec2 xy = mat2(cos(roll), sin(roll), -sin(roll), cos(roll)) * q.xy;
    return vec3(xy * scale, q.z);
}
vec3 strandPos(float k, float xoff, float s) {
    float ph = k * TURN + time * 0.16 + s * 3.14159265;
    return vec3(xoff, RADIUS * sin(ph), RADIUS * cos(ph));
}

vec3 shade(vec3 n, vec3 base, float rim) {
    vec3 L = normalize(LIGHT);
    float diff = max(dot(n, L), 0.0);
    float spec = pow(max(dot(reflect(-L, n), vec3(0.0, 0.0, 1.0)), 0.0), 36.0);
    float fres = pow(1.0 - clamp(n.z, 0.0, 1.0), 3.0);
    return base * (0.18 + 0.95 * diff) + vec3(spec * 0.75) + cTertiary.rgb * fres * rim;
}

void main() {
    vec2 uv = (qt_TexCoord0 * resolution - 0.5 * resolution) / resolution.y;
    float aspect = resolution.x / resolution.y;

    // Fondo: degradado + resplandor detrás de la hélice
    vec3 bg = cSurface.rgb * (0.35 + 0.65 * smoothstep(1.6, 0.0, length(uv * vec2(0.8, 1.1))));
    bg += cPrimary.rgb * 0.05 * smoothstep(0.7, 0.0, length(uv - vec2(0.1, 0.0)));
    vec3 col = bg;

    // Partículas lejanas (bokeh grande y suave) con deriva lenta
    for (int i = 0; i < 26; i++) {
        float fi = float(i);
        float h1 = hash11(fi + 1.0), h2 = hash11(fi + 57.0), h3 = hash11(fi + 131.0);
        vec2 pp = vec2((fract(h1 + time * (0.004 + 0.006 * h3)) - 0.5) * aspect * 1.2, (h2 - 0.5) * 1.2);
        pp.y += 0.05 * sin(time * 0.15 + fi) ; pp.x += 0.03 * cos(time * 0.12 + fi * 1.7);
        float r = 0.012 + 0.04 * h3;
        float g = smoothstep(r, r * 0.2, length(uv - pp));
        col += mix(cPrimary.rgb, cSecondary.rgb, h2) * g * (0.05 + 0.09 * (1.0 - h3));
    }

    // Hélice con z-buffer
    float t = time * 0.02;                          // desplazamiento lento
    float shift = fract(t / SPACING) * SPACING;
    float base = floor(t / SPACING);
    float bestZ = -1e9;
    vec3 glow = vec3(0.0);
    for (int i = -PAIRS / 2; i < PAIRS / 2; i++) {
        float k = float(i) + base;
        float x0 = float(i) * SPACING - shift;
        float x1 = x0 + SPACING;
        vec3 a0 = strandPos(k, x0, 0.0), b0 = strandPos(k, x0, 1.0);
        vec3 a1 = strandPos(k + 1.0, x1, 0.0), b1 = strandPos(k + 1.0, x1, 1.0);
        float sA0, sB0, sA1, sB1;
        vec3 pa0 = project(a0, sA0), pb0 = project(b0, sB0), pa1 = project(a1, sA1), pb1 = project(b1, sB1);

        // Tipo de par de bases
        float ty = floor(hash11(k * 3.7) * 4.0);
        vec3 colA = ty < 1.0 ? cPrimary.rgb : ty < 2.0 ? cTertiary.rgb : ty < 3.0 ? cSecondary.rgb : cPrimary.rgb * 0.7 + cTertiary.rgb * 0.5;
        vec3 colB = ty < 1.0 ? cTertiary.rgb : ty < 2.0 ? cPrimary.rgb : ty < 3.0 ? cPrimary.rgb : cSecondary.rgb;

        // Peldaño: dos mitades (cada una con el color de su base), con volumen
        vec3 mid = 0.5 * (pa0 + pb0);
        for (int h = 0; h < 2; h++) {
            vec3 e0 = h == 0 ? pa0 : pb0;
            vec2 ab = mid.xy - e0.xy;
            float len2 = max(dot(ab, ab), 1e-6);
            float u = clamp(dot(uv - e0.xy, ab) / len2, 0.0, 1.0);
            vec2 cp = e0.xy + ab * u;
            float rr = 0.0085 * mix(h == 0 ? sA0 : sB0, 1.0, u);
            float d = length(uv - cp);
            float z = mix(e0.z, mid.z, u);
            if (d < rr && z > bestZ - 0.02) {
                float nz = sqrt(max(1.0 - (d / rr) * (d / rr), 0.0));
                vec2 nd = d > 1e-5 ? (uv - cp) / d : vec2(0.0);
                vec3 c = shade(vec3(nd * (d / rr), nz), h == 0 ? colA : colB, 0.5);
                col = mix(col, c * (0.55 + 0.45 * smoothstep(-0.4, 0.3, z)), smoothstep(rr, rr * 0.8, d));
                bestZ = max(bestZ, z - 0.02);
            }
            glow += (h == 0 ? colA : colB) * exp(-d * 90.0) * 0.05 * smoothstep(-0.4, 0.3, z);
        }
        // Esqueleto (tubos) de las dos hebras
        for (int s = 0; s < 2; s++) {
            vec3 e0 = s == 0 ? pa0 : pb0, e1 = s == 0 ? pa1 : pb1;
            vec2 ab = e1.xy - e0.xy;
            float u = clamp(dot(uv - e0.xy, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
            vec2 cp = e0.xy + ab * u;
            float rr = 0.016 * mix(s == 0 ? sA0 : sB0, s == 0 ? sA1 : sB1, u);
            float d = length(uv - cp);
            float z = mix(e0.z, e1.z, u);
            if (d < rr && z > bestZ - 0.02) {
                float nz = sqrt(max(1.0 - (d / rr) * (d / rr), 0.0));
                vec2 nd = d > 1e-5 ? (uv - cp) / d : vec2(0.0);
                vec3 c = shade(vec3(nd * (d / rr), nz), s == 0 ? cPrimary.rgb : cSecondary.rgb, 0.8);
                col = mix(col, c * (0.5 + 0.5 * smoothstep(-0.4, 0.3, z)), smoothstep(rr, rr * 0.8, d));
                bestZ = max(bestZ, z - 0.02);
            }
            glow += (s == 0 ? cPrimary.rgb : cSecondary.rgb) * exp(-d * 60.0) * 0.045 * smoothstep(-0.4, 0.3, z);
            // Cuentas de azúcar (esferas) sobre el esqueleto
            vec3 pc = s == 0 ? pa0 : pb0;
            float sc = s == 0 ? sA0 : sB0;
            float R = 0.036 * sc;
            vec2 dd = (uv - pc.xy) / R;
            float r2 = dot(dd, dd);
            if (r2 < 1.0 && pc.z > bestZ - 0.02) {
                vec3 c = shade(vec3(dd, sqrt(1.0 - r2)), s == 0 ? cPrimary.rgb * 1.1 : cSecondary.rgb * 1.1, 1.0);
                float cov = smoothstep(1.0, 0.85, r2);
                col = mix(col, c * (0.5 + 0.5 * smoothstep(-0.4, 0.3, pc.z)), cov);
                bestZ = max(bestZ, pc.z - 0.02);
            }
            glow += (s == 0 ? cPrimary.rgb : cSecondary.rgb) * exp(-length(uv - pc.xy) * 28.0) * 0.03;
        }
    }
    col += glow;
    col = col / (1.0 + 0.30 * col);                 // tonemap suave
    col *= 1.0 - 0.35 * smoothstep(0.6, 1.5, length(uv * vec2(0.7, 1.0)));   // viñeta
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
