#version 440
// Dragón ASCII en shader: la máscara (1 píxel = 1 celda) elige el glifo procedural de cada celda.
// Dragón gigante que asoma por la derecha y lanza fuego hacia la izquierda. Rejilla = pantalla completa.
// level: 1 = Ahorro (quieto, brillo en ojos), 2 = Completo (respiración + fuego + brasas). Colores de matugen.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float level;
    vec2 grid;       // columnas, filas de la máscara
    float fireX;     // columna de la boca (origen del fuego)
    float fireLen;   // longitud del chorro en columnas
    float fireDir;   // +1 el chorro sale hacia la derecha, -1 hacia la izquierda
    vec4 cPrimary;
    vec4 cSecondary;
    vec4 cTertiary;
    vec4 cSurface;
};
layout(binding = 1) uniform sampler2D mask;

float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
float box(vec2 q, vec2 c, vec2 h) { vec2 d = abs(q - c) - h; return 1.0 - smoothstep(-0.02, 0.04, max(d.x, d.y)); }
float disc(vec2 q, vec2 c, float r) { return 1.0 - smoothstep(r - 0.04, r + 0.04, length(q - c)); }

// Glifo para el nivel de densidad 0..9 (equivale a la rampa " .:-=+*#%@"). q en coordenadas físicas de la celda (x∈±0.5, y∈±1).
float glyph(vec2 q, int l) {
    if (l <= 0) return 0.0;
    if (l == 1) return disc(q, vec2(0.0, 0.55), 0.14);
    if (l == 2) return max(disc(q, vec2(0.0, 0.55), 0.14), disc(q, vec2(0.0, -0.25), 0.14));
    if (l == 3) return box(q, vec2(0.0), vec2(0.30, 0.07));
    if (l == 4) return max(box(q, vec2(0.0, 0.3), vec2(0.30, 0.07)), box(q, vec2(0.0, -0.3), vec2(0.30, 0.07)));
    if (l == 5) return max(box(q, vec2(0.0), vec2(0.30, 0.07)), box(q, vec2(0.0), vec2(0.07, 0.55)));
    if (l == 6) {
        float a = 1.0 - smoothstep(0.05, 0.12, abs(q.x - q.y * 0.5));
        float b = 1.0 - smoothstep(0.05, 0.12, abs(q.x + q.y * 0.5));
        return max(a, b) * box(q, vec2(0.0), vec2(0.42, 0.9));
    }
    if (l == 7) return max(box(q, vec2(0.0, 0.0), vec2(0.40, 0.08)), max(box(q, vec2(-0.2, 0.0), vec2(0.07, 0.8)), box(q, vec2(0.2, 0.0), vec2(0.07, 0.8))));
    if (l == 8) return box(q, vec2(0.0), vec2(0.40, 0.85)) * (1.0 - 0.6 * disc(q, vec2(0.0), 0.12));
    return box(q, vec2(0.0), vec2(0.42, 0.9));
}

// Trazo diagonal "/" (el fuego se dibuja como rayos): grosor según densidad d 0..1.
float rayGlyph(vec2 q, float d) {
    float dist = abs(q.y + 2.0 * q.x) / 2.2360680;
    float w = 0.06 + 0.30 * d;
    return (1.0 - smoothstep(w * 0.7, w, dist)) * (1.0 - smoothstep(0.8, 1.0, abs(q.y))) * step(0.04, d);
}

float rayGlyphBack(vec2 q, float d) {   // trazo "\\"
    float dist = abs(q.y - 2.0 * q.x) / 2.2360680;
    float w = 0.06 + 0.30 * d;
    return (1.0 - smoothstep(w * 0.7, w, dist)) * (1.0 - smoothstep(0.8, 1.0, abs(q.y))) * step(0.04, d);
}
float eyeAt(vec2 cell) {
    if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= grid.x || cell.y >= grid.y) return 0.0;
    return texture(mask, (cell + 0.5) / grid).g;
}
float emitterAt(vec2 cell) {
    if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= grid.x || cell.y >= grid.y) return 0.0;
    return texture(mask, (cell + 0.5) / grid).b;
}

void main() {
    vec2 uv = qt_TexCoord0;
    bool full = level > 1.5;
    // Respiración: escala suave alrededor del pecho (solo nivel completo).
    if (full) {
        vec2 c = vec2(0.3, 0.6);
        float s = 1.0 + 0.006 * sin(time * 0.9);
        uv = (uv - c) / s + c;
    }
    vec2 cellF = uv * grid;
    vec2 cell = floor(cellF);
    vec2 p = fract(cellF);
    vec2 q = vec2(p.x - 0.5, (p.y - 0.5) * 2.0);
    bool inside = all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, grid));

    vec4 m = inside ? texture(mask, (cell + 0.5) / grid) : vec4(0.0);
    float d = m.r;
    // Ligero parpadeo de densidad para dar vida al cuerpo (solo completo).
    if (full) d = clamp(d + (hash21(cell + floor(time * 2.0)) - 0.5) * 0.12 * step(0.05, d), 0.0, 1.0);
    int l = int(floor(pow(d, 0.75) * 9.0 + 0.5));

    vec3 col = vec3(0.0);
    float a = 0.0;
    float body = glyph(q, l) * step(0.5, m.a);
    if (body > 0.0) {
        col = mix(cSecondary.rgb, cPrimary.rgb, d);
        a = body * 0.9;
    }
    // Ojos: brillo pulsante (4 FPS en ahorro, 12 FPS en completo).
    if (m.g > 0.5) {
        float pulse = 0.65 + 0.35 * sin(time * (full ? 3.0 : 2.0));
        float g = max(glyph(q, 8), 0.0);
        col = mix(vec3(1.0, 0.5, 0.15), cTertiary.rgb, 0.5) * (1.0 + pulse);
        a = max(a, g * pulse);
    }
    // Halo del ojo
    if (full || level > 0.5) {
        float near = 0.0;
        for (int dy = -1; dy <= 1; dy++) for (int dx = -2; dx <= 2; dx++) near = max(near, eyeAt(cell + vec2(dx, dy)));
        if (near > 0.5 && m.g < 0.5 && body <= 0.0) {
            float pulse = 0.5 + 0.5 * sin(time * 2.5);
            col = vec3(1.0, 0.5, 0.15); a = glyph(q, 2) * (0.35 + 0.4 * pulse);
        }
    }
    // Fuego: las celdas del canal B (región del chorro) se animan, fluyendo desde la boca hacia la izquierda.
    if (m.b > 0.5 && m.a > 0.5) {
        if (full) {
            vec2 pn = vec2(cell.x * 0.16 - fireDir * time * 5.0, cell.y * 0.35 - time * 0.9);
            float n = vnoise(pn) * 0.65 + vnoise(pn * 2.3 + 7.0) * 0.35;
            float heat = clamp(1.0 - (cell.x - fireX) * fireDir / fireLen, 0.0, 1.0);
            float fd = clamp(d * (0.45 + 1.25 * n) * (0.55 + 0.7 * heat), 0.0, 1.0);
            float fg = glyph(q, int(floor(fd * 7.0 + 0.5)));
            vec3 hot = vec3(1.0, 0.95, 0.6), mid = vec3(1.0, 0.45, 0.08), cool = vec3(0.6, 0.1, 0.03);
            col = fd > 0.55 ? mix(mid, hot, (fd - 0.55) / 0.45) : mix(cool, mid, fd / 0.55);
            a = fg * clamp(0.3 + fd, 0.0, 1.0);
            if (hash21(cell + floor(time * 6.0)) > 0.993 && fd > 0.1) { col = vec3(1.0, 0.7, 0.2); a = max(a, glyph(q, 1)); }
        } else {
            col = mix(cSecondary.rgb, cPrimary.rgb, 0.6); a = glyph(q, l) * 0.9;
        }
    }
    // Brillo que recorre el abanico superior (solo completo)
    if (full && m.b < 0.5 && d > 0.05 && d < 0.30) {
        float sh = vnoise(cell * 0.12 + vec2(time * 0.6, -time * 0.3));
        col = mix(col, cPrimary.rgb, smoothstep(0.55, 0.9, sh) * 0.9 + 0.1);
    }
    fragColor = vec4(col * a, a) * qt_Opacity;
}
