#version 440
// Dragón en ASCII REAL: charmap (233x94, R = índice del carácter en la rampa) + atlas de glifos.
// Cada celda dibuja el glifo de su carácter. Sobre eso: respiración (Completo), ojo pulsante (Ahorro/Completo)
// y chorro de fuego animado (Completo), donde los propios caracteres cambian con el flujo.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float level;       // 1 = Ahorro, 2 = Completo
    float heat;        // 0..1 temperatura de CPU: el fuego vira a rojo
    float load;        // 0..1 carga de CPU: llama más intensa
    float ram;         // 0..1 RAM usada: el ojo late más rápido
    vec4 cPrimary;
    vec4 cSurface;
};
layout(binding = 1) uniform sampler2D charmap;
layout(binding = 2) uniform sampler2D atlas;

const vec2 GRID = vec2(233.0, 94.0);
const vec2 ATLAS = vec2(10.0, 8.0);      // columnas x filas del atlas
const float RAMPN = 72.0;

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
    // CPU caliente: toda la paleta vira hacia rojo intenso (hot -> naranja-rojo, mid -> rojo, cool -> granate)
    hot = mix(hot, vec3(1.0, 0.16, 0.06), heat);
    mid = mix(mid, vec3(0.85, 0.05, 0.02), heat);
    cool = mix(cool, vec3(0.40, 0.02, 0.02), heat);
    return f > 0.55 ? mix(mid, hot, (f - 0.55) / 0.45) : mix(cool, mid, f / 0.55);
}
float glyphAt(float idx, vec2 p) {
    vec2 ac = vec2(mod(idx, ATLAS.x), floor(idx / ATLAS.x));
    return texture(atlas, (ac + clamp(p, 0.03, 0.97)) / ATLAS).r;
}

void main() {
    vec2 uv = qt_TexCoord0;
    bool full = level > 1.5;
    // Respiración: cabeza y cuello suben/bajan y se expanden suavemente (desplazamiento continuo del lienzo).
    if (full) {
        float b = sin(time * 0.9);
        float w = smoothstep(0.02, 0.45, uv.x) * (1.0 - smoothstep(0.50, 0.80, uv.x));
        uv.y -= b * 1.4 / GRID.y * w;
        uv.x -= b * 0.7 / GRID.x * w;
    }
    vec2 cf = uv * GRID;
    vec2 cell = floor(cf);
    vec2 p = fract(cf);
    bool inside = all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, GRID));
    float idx = inside ? floor(texture(charmap, (cell + 0.5) / GRID).r * 255.0 + 0.5) : 0.0;
    vec2 uvc = (cell + 0.5) / GRID;     // posición de la celda en la imagen (para ojo y chorro)

    float cov = glyphAt(idx, p);
    vec3 col = vec3(clamp(pow(cov, 0.6) * 1.5, 0.0, 1.0)) * vec3(0.93, 0.96, 1.0);

    // Ojo
    vec2 e = (uvc - vec2(0.358, 0.324)) * vec2(1.78, 1.0);
    float pulse = 0.5 + 0.5 * sin(time * (2.4 + 2.0 * ram));
    col += vec3(1.0, 0.55, 0.2) * smoothstep(0.06, 0.0, length(e)) * (0.35 + 0.65 * pulse) * (0.5 + cov);

    // Chorro de fuego (Completo): los caracteres cambian con el flujo y se colorean
    if (full && inJet(uvc)) {
        vec2 pn = vec2(uvc.x * 14.0 - time * 1.4, uvc.y * 9.0 - time * 0.25);
        float n = vnoise(pn) * 0.6 + vnoise(pn * 2.4 + 5.0) * 0.4;
        float jh = clamp(1.0 - (uvc.x - 0.371) / 0.62, 0.0, 1.0);
        float dens = idx / (RAMPN - 1.0);
        float f = clamp(dens * (0.55 + 1.2 * n) * (0.7 + 0.6 * jh) * (1.5 + 0.5 * load), 0.0, 1.0);
        float fi = clamp(floor(f * (RAMPN - 1.0) * 0.9 + (hash21(cell + floor(time * 8.0)) - 0.5) * 6.0), 0.0, RAMPN - 1.0);
        float fc = glyphAt(fi, p);
        col = fireColor(f) * fc * (0.45 + 0.9 * f) * step(0.04, dens);
        if (hash21(cell + floor(time * 6.0)) > 0.996 && dens > 0.1) col = vec3(1.0, 0.75, 0.3) * glyphAt(7.0, p);
    }
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
