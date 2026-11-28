#version 440
// Dragón de referencia: se muestra la imagen ASCII original tal cual (textura) y solo se anima encima:
//  - ojo con brillo pulsante (Ahorro y Completo)
//  - chorro de fuego/humo (Completo): la región del chorro se recolorea y fluye hacia la derecha.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float level;       // 1 = Ahorro, 2 = Completo
    vec4 cPrimary;
    vec4 cSurface;
};
layout(binding = 1) uniform sampler2D mask;   // imagen de referencia (gris)

float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

const int NP = 9;
const vec2 JET[NP] = vec2[NP](vec2(0.371, 0.537), vec2(0.483, 0.565), vec2(0.5875, 0.565), vec2(0.742, 0.472),
                              vec2(0.9875, 0.380), vec2(0.996, 0.981), vec2(0.742, 0.944), vec2(0.5375, 0.806), vec2(0.4625, 0.694));
bool inJet(vec2 p) {
    bool c = false;
    int j = NP - 1;
    for (int i = 0; i < NP; i++) {
        vec2 a = JET[i], b = JET[j];
        if ((a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) c = !c;
        j = i;
    }
    return c;
}
vec3 fireColor(float f) {
    vec3 hot = vec3(1.0, 0.95, 0.65), mid = vec3(1.0, 0.45, 0.08), cool = vec3(0.55, 0.08, 0.03);
    return f > 0.55 ? mix(mid, hot, (f - 0.55) / 0.45) : mix(cool, mid, f / 0.55);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float L = texture(mask, uv).r;
    vec3 col = vec3(L) * mix(vec3(1.0), vec3(0.93, 0.96, 1.0), 0.6);   // blanco y negro, ligerísimo tinte frío

    // Ojo (centro y radio en uv de la imagen de referencia)
    vec2 e = (uv - vec2(0.358, 0.324)) * vec2(1.78, 1.0);
    float ed = length(e);
    float pulse = 0.5 + 0.5 * sin(time * 2.4);
    col += vec3(1.0, 0.55, 0.2) * smoothstep(0.045, 0.0, ed) * (0.25 + 0.45 * pulse) * (0.4 + L);

    if (level > 1.5 && inJet(uv)) {
        vec2 pn = vec2(uv.x * 14.0 - time * 1.4, uv.y * 9.0 - time * 0.25);
        float n = vnoise(pn) * 0.6 + vnoise(pn * 2.4 + 5.0) * 0.4;
        float heat = clamp(1.0 - (uv.x - 0.371) / 0.62, 0.0, 1.0);
        float f = clamp(L * (0.5 + 1.1 * n) * (0.65 + 0.6 * heat), 0.0, 1.0);
        col = fireColor(f) * smoothstep(0.02, 0.35, L) * (0.35 + 0.9 * f);
        // brasas
        vec2 cell = floor(uv * vec2(240.0, 108.0));
        if (hash21(cell + floor(time * 6.0)) > 0.996 && L > 0.15) col = vec3(1.0, 0.75, 0.3);
    }
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
