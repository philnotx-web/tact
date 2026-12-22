/// The volume as a small model: a fader, a hi-fi knob, a tube of liquid, glass marbles or a
/// neon tube. Lies on the tile and is seen from above, a little from the front. Only the
/// model, its shadow and its light are drawn; the tile shows through everywhere else.
///
/// a: kind, half length, level, wobble. b: 1 upright, columns, rows, cell.
/// key0–2: the colours from quiet to loud. glass: ink for marks; w: dark surface.
extension StageShader {
    static let level = common + """

    constant float TILT = 0.34;
    constant float TUBE = 0.345;
    constant float NEON = 0.150;

    /// x runs along the control, whichever way it lies.
    static float3 along(float3 p, constant S &s) { return s.b.x > 0.5 ? float3(-p.z, p.y, p.x) : p; }

    static float3 hue(float k, constant S &s) {
        k = saturate(k);
        return k < 0.5 ? mix(s.key0.rgb, s.key1.rgb, k * 2) : mix(s.key1.rgb, s.key2.rgb, k * 2 - 1);
    }

    static float2 join(float2 a, float2 b) { return a.x < b.x ? a : b; }

    /// Where the fader's cap stands.
    static float capAt(constant S &s) { float l = s.a.y - 0.25; return -l + 2 * l * s.a.z; }

    // Parts: 0 cap, 1 knob, 2 skirt, 3 tube, 4 marble, 5 end piece
    static float2 body(float3 world, constant S &s, constant float2 *balls) {
        int kind = int(s.a.x + 0.5);
        float3 p = along(world, s);
        if (kind == 0) {
            float3 q = p - float3(capAt(s), 0.155, 0);
            float d = slab3(q, float3(0.165, 0.125, 0.315), 0.045);
            // A hollow for the finger, ribs on both slopes.
            d = smax(d, -(length(q.xy - float2(0, 0.460)) - 0.375), 0.022);
            float ribs = smoothstep(0.040, 0.060, abs(q.x)) * smoothstep(0.155, 0.135, abs(q.x)) * smoothstep(0.29, 0.26, abs(q.z));
            d += 0.0065 * ribs * (0.5 + 0.5 * cos(q.x * 200.0));
            return float2(d * 0.85, 0);
        }
        if (kind == 1) {
            float knurl = 0.0035 * smoothstep(-0.2, 0.6, sin(atan2(p.z, p.x) * 46.0));
            float top = drum(p - float3(0, 0.130, 0), 0.300 - knurl - 0.02 * saturate(p.y * 4), 0.095, 0.020);
            top = smax(top, -(length(p - float3(0, 1.00, 0)) - 0.792), 0.010);
            float2 best = float2(top * 0.9, 1);
            return join(best, float2(drum(p - float3(0, 0.022, 0), 0.345, 0.022, 0.012), 2));
        }
        if (kind == 2) {
            float l = s.a.y - 0.08 - TUBE;
            return float2(stick(p - float3(0, TUBE + 0.02, 0), float3(-l, 0, 0), float3(l, 0, 0), TUBE), 3);
        }
        if (kind == 4) {
            float l = s.a.y - 0.13;
            float3 q = p - float3(0, NEON + 0.06, 0);
            float2 best = float2(stick(q, float3(-l, 0, 0), float3(l, 0, 0), NEON), 3);
            float3 e = float3(abs(q.x) - l + 0.02, q.y, q.z);
            return join(best, float2(drum(e.yxz, NEON + 0.030, 0.085, 0.022), 5));
        }
        // Marbles: the nearest one, and its neighbours where one hops.
        float cell = s.b.w, r = cell * 0.415;
        float2 grid = float2(s.b.y, s.b.z), at = clamp(floor(float2(world.x, -world.z) / cell + grid * 0.5), 0.0, grid - 1);
        float best = 1e4;
        for (int j = -1; j <= 1; j++) {
            float2 c = float2(at.x, at.y + float(j));
            if (c.y < 0 || c.y > grid.y - 1) continue;
            float2 m = (c - (grid - 1) * 0.5) * cell;
            float up = balls[int(c.y * grid.x + c.x)].y;
            best = min(best, length(world - float3(m.x, r + 0.01 + up, -m.y)) - r);
        }
        return float2(best, 4);
    }

    static float3 slopeOf(float3 p, constant S &s, constant float2 *balls) {
        const float2 e = float2(1, -1) * 0.0014;
        return normalize(e.xyy * body(p + e.xyy, s, balls).x + e.yyx * body(p + e.yyx, s, balls).x
                       + e.yxy * body(p + e.yxy, s, balls).x + e.xxx * body(p + e.xxx, s, balls).x);
    }

    static float shade(float3 p, float3 key, constant S &s, constant float2 *balls) {
        float lit = 1, w = 0.02;
        for (int i = 0; i < 22; i++) {
            float g = body(p + key * w, s, balls).x;
            lit = min(lit, 0.5 + 0.5 * g / (0.30 * w));
            if (lit < 0 || w > 1.2) break;
            w += clamp(g * 0.9, 0.015, 0.14);
        }
        lit = saturate(lit);
        return lit * lit * (3 - 2 * lit);
    }

    /// Fans of light on turned metal.
    static float fans(float3 c, float3 v, float3 key) {
        float3 t = normalize(float3(-c.z, 0, c.x) + 1e-5);
        float3 lamps[3] = { key, normalize(float3(-0.95, 0.42, 0.30)), normalize(float3(0.70, 0.60, 0.55)) };
        float power[3] = { 1.0, 0.42, 0.50 }, sum = 0;
        for (int i = 0; i < 3; i++) {
            float across = dot(normalize(lamps[i] + v), t);
            sum += power[i] * (exp(-across * across / 0.006) + 0.35 * exp(-across * across / 0.05));
        }
        return sum;
    }

    static float4 over(float4 top, float4 under) { return top + under * (1 - top.a); }
    static float4 flat_(float3 c, float a) { return float4(finish(c) * a, a); }

    /// What lies flat on the tile: grooves, marks and light.
    static float4 ground(float3 world, constant S &s, constant float2 *balls, float px) {
        int kind = int(s.a.x + 0.5);
        float3 p = along(world, s);
        float3 ink = s.glass.rgb;
        float level = s.a.z;
        bool dark = s.glass.w > 0.5;
        // Light adds up on a dark tile; on a light one it can only colour it.
        float shine = dark ? 1.0 : 0.55, body_ = dark ? 0.25 : 1.0;
        float4 c = 0;
        if (kind == 0) {
            float l = s.a.y - 0.25, x = capAt(s);
            // The scale: eleven marks, longer at the ends and in the middle.
            float i = clamp(round((p.x + l) / (2 * l) * 10.0), 0.0, 10.0), at = -l + 2 * l * i / 10.0;
            bool major = int(i) % 5 == 0;
            float reach = major ? 0.115 : 0.070;
            float2 q = float2(p.x - at, abs(p.z) - 0.365);
            float mark = rect2(q, float2(0.0095, reach * 0.5), 0.009);
            bool on = i / 10.0 <= level + 0.004 && level > 0.001;
            float cover = 1 - smoothstep(-px * 0.5, px * 0.5, mark);
            c = flat_(on ? hue(i / 10.0, s) * 1.25 : ink, cover * (on ? 1.0 : 0.34));
            if (on) c = over(c, float4(finish(hue(i / 10.0, s)), body_) * 0.20 * shine * exp(-max(mark, 0.0) * 26.0));
            // The slot, with a strip of light up to the cap.
            float2 g = float2(p.x - clamp(p.x, -l - 0.02, l + 0.02), p.z);
            float slot = length(g) - 0.055;
            float in_ = 1 - smoothstep(-px * 0.5, px * 0.5, slot);
            float4 well = flat_(float3(0.004), in_ * 0.92);
            float strip = length(float2(p.x - clamp(p.x, -l, max(x, -l)), p.z)) - 0.022;
            if (level > 0.001) {
                float3 light = hue((p.x + l) / (2 * l), s);
                well = over(flat_(light * 1.6 + 0.12, in_ * (1 - smoothstep(-px * 0.5, px * 0.5, strip))), well);
                well += float4(finish(light), 0) * in_ * 0.42 * exp(-max(strip, 0.0) * 40.0);
                c += float4(finish(light), body_) * 0.13 * exp(-max(slot, 0.0) * 15.0) * (1 - in_);
            }
            // The lip of the slot catches the light below.
            float lip = exp(-pow((slot - 0.008) / 0.010, 2.0)) * smoothstep(-0.02, 0.05, world.z + (s.b.x > 0.5 ? world.x : 0));
            c = over(well, c) + flat_(float3(1), lip * (dark ? 0.22 : 0.65)) * (1 - in_);
        } else if (kind == 1) {
            float r = length(world.xz), ang = atan2(world.x, -world.z), share = (ang + 2.356) / 4.712;
            float i = round(saturate(share) * 24.0) / 24.0, a = i * 4.712 - 2.356;
            float2 at = float2(sin(a), -cos(a)) * 0.432;
            float dot_ = length(world.xz - at) - 0.0165;
            bool on = i <= level + 0.002 && level > 0.001;
            float cover = 1 - smoothstep(-px * 0.5, px * 0.5, dot_);
            c = flat_(on ? hue(i, s) * 1.5 + 0.06 : ink, cover * (on ? 1.0 : 0.26));
            if (on) c += float4(finish(hue(i, s)), body_) * 0.42 * shine * exp(-max(dot_, 0.0) * 34.0) * (1 - cover);
            // Its light falls on the tile around the knob.
            float to = saturate(share);
            if (level > 0.001) c += float4(finish(hue(to, s)), body_) * 0.16 * shine * smoothstep(level + 0.06, level - 0.05, share) * smoothstep(-0.10, 0.03, share) * exp(-abs(r - 0.42) * 13.0);
        } else if (kind == 3) {
            float2 grid = float2(s.b.y, s.b.z);
            float3 sum = 0; float a = 0;
            for (int j = 0; j < int(grid.y); j++) for (int i = 0; i < int(grid.x); i++) {
                float n = float(j) * grid.x + float(i), lit = balls[int(n)].x;
                if (lit < 0.01) continue;
                float2 m = (float2(i, j) - (grid - 1) * 0.5) * s.b.w;
                float far_ = length(world.xz - float2(m.x + s.b.w * 0.10, -m.y + s.b.w * 0.14)) / s.b.w;
                float g = lit * exp(-far_ * far_ * 3.4) * 0.62;
                g *= shine; sum += finish(hue(n / max(grid.x * grid.y - 1, 1.0), s)) * g; a += g * body_;
            }
            c = float4(sum, saturate(a));
        } else {
            float l = kind == 2 ? s.a.y - 0.08 - TUBE : s.a.y - 0.13, end = -s.a.y + 0.10 + 2 * (s.a.y - 0.10) * level;
            float2 q = float2(p.x - clamp(p.x, -l, max(min(end, l), -l)), p.z - (kind == 2 ? 0.10 : 0.0));
            if (level > 0.001) {
                float3 light = hue((p.x + s.a.y) / (2 * s.a.y), s);
                float far_ = length(q);
                float g = kind == 2 ? 0.40 * exp(-far_ * far_ * 9.0) : 0.80 * exp(-far_ * 5.2);
                g *= shine; c = float4(finish(light) * g, g * body_);
            }
        }
        return c;
    }

    static float4 levelSample(float2 point, constant S &s, constant float2 *balls) {
        int kind = int(s.a.x + 0.5);
        float unit = s.lens.z, px = 1.0 / (unit * s.view.z);
        float2 q = (point - s.lens.xy) / unit;
        float3 d = float3(0, -cos(TILT), -sin(TILT));
        float3 flat_at = float3(q.x, 0, q.y / cos(TILT));
        float3 o = flat_at - d * 1.3, key = normalize(s.key.xyz), v = -d;
        float t = 0, reach = 1.3;
        float2 hit = float2(-1, 0);
        for (int i = 0; i < 64; i++) {
            float2 m = body(o + d * t, s, balls);
            if (m.x < 0.0008) { hit = float2(t, m.y); break; }
            t += m.x * 0.95;
            if (t > reach) break;
        }
        // The tile itself: marks, light, and the shadow on it.
        float4 c = ground(flat_at, s, balls, px * 1.6);
        float lit0 = shade(flat_at, key, s, balls);
        float clearance = body(flat_at, s, balls).x;
        float strong = kind == 2 || kind == 4 ? 0.26 : 0.52;
        float dark = 1 - (1 - (1 - lit0) * strong) * (1 - 0.40 * exp(-max(clearance, 0.0) * 22.0));
        c = float4(c.rgb * (1 - dark * 0.55), dark + c.a * (1 - dark));
        float2 rim = saturate(min(point, s.view.xy - point) / min(10.0, unit * 0.18));
        rim = rim * rim * (3 - 2 * rim);
        c *= rim.x * rim.y;
        if (hit.x < 0) return c;

        float3 p = o + d * hit.x, n = slopeOf(p, s, balls), r = reflect(d, n);
        float3 w = along(p, s);
        int part = int(hit.y + 0.5);
        float lit = shade(p + n * 0.006, key, s, balls);
        float ndv = saturate(dot(n, v)), f = pow(1 - ndv, 4.0);
        float level = s.a.z;

        if (part == 0) {
            Skin k = skin(float3(0.72, 0.73, 0.76), 1, 0.24, 0);
            float brush = noise(float3(w.x * 260.0, w.y * 260.0, w.z * 6.0)) - 0.5;
            k.base *= 1 + brush * 0.10;
            float x = w.x - capAt(s);
            float line = (1 - smoothstep(0.012, 0.012 + px * 1.5, abs(x))) * step(0.3, n.y);
            k.base = mix(k.base, float3(0.02), line); k.metal = mix(1.0, 0.0, line);
            k.glow = hue(level, s) * line * (level > 0.001 ? 1.9 : 0.25);
            float ao = mix(0.45, 1.0, smoothstep(0.0, 0.16, p.y));
            return float4(finish(paint(k, n, v, room(r, k.rough) * 1.5, key, 1.9, lit, ao)), 1);
        }
        if (part == 1 || part == 2) {
            Skin k = part == 1 ? skin(float3(0.66, 0.67, 0.70), 1, 0.26, 0) : skin(float3(0.030, 0.030, 0.034), 0.3, 0.30, 0);
            float ao = mix(0.5, 1.0, smoothstep(0.0, 0.14, p.y));
            float3 add = 0;
            if (part == 1 && n.y > 0.75) {
                float rad = length(p.xz);
                float ring = noise(float3(rad * 420.0, 2.0, 0)) - 0.5;
                add = float3(1.0, 0.98, 0.95) * fans(p, v, key) * (0.34 + 0.16 * ring) * smoothstep(0.0, 0.05, rad);
                k.rough = 0.42;
                float a = -2.356 + 4.712 * level;
                float2 to = float2(sin(a), -cos(a)), g = float2(dot(p.xz, float2(-to.y, to.x)), dot(p.xz, to));
                g.y -= clamp(g.y, 0.165, 0.235);
                float mark = 1 - smoothstep(0.017, 0.017 + px * 1.5, length(g));
                float well = 1 - smoothstep(0.024, 0.030, length(g));
                k.base = mix(k.base, float3(0.02), well); k.metal = mix(1.0, 0.0, well); add *= 1 - well;
                k.glow = hue(level, s) * mark * (level > 0.001 ? 1.8 : 0.2);
            }
            return float4(finish(paint(k, n, v, room(r, k.rough) * 1.35, key, 1.7, lit, ao) + add), 1);
        }
        if (part == 5) {
            Skin k = skin(float3(0.74, 0.75, 0.78), 1, 0.16, 0);
            return float4(finish(paint(k, n, v, room(r, 0.16) * 1.5, key, 1.8, lit, mix(0.5, 1.0, smoothstep(0.0, 0.2, p.y)))), 1);
        }

        float3 mirror = max(studio(r, 0.06, normalize(float3(-0.50, 0.66, -0.56))) - 0.45, 0.0);
        float coat = 0.035 + 0.75 * f;
        if (part == 4) {
            float2 grid = float2(s.b.y, s.b.z), at = clamp(floor(float2(p.x, -p.z) / s.b.w + grid * 0.5), 0.0, grid - 1);
            float i = at.y * grid.x + at.x, on = balls[int(i)].x;
            float3 tint_ = hue(i / max(grid.x * grid.y - 1, 1.0), s);
            // Light gathers on the side away from the lamp, as in a real marble.
            float inner = pow(saturate(dot(n, normalize(float3(0.42, 0.35, 0.55)))), 2.2), heart = pow(ndv, 3.0);
            float3 burning = tint_ * (0.24 + 0.95 * inner + 0.60 * heart) + 0.10 * heart * heart;
            float3 smoke = mix(float3(0.50, 0.52, 0.56), float3(0.045, 0.047, 0.055), s.glass.w) * (0.35 + 0.9 * inner) ;
            float a = mix(0.42 + 0.5 * f + 0.25 * inner, 1.0, on);
            float3 col = mix(smoke, burning, on);
            float4 m = float4(finish(col) * a, a);
            float3 gloss = finish(mirror * coat);
            m = float4(m.rgb + gloss * (1 - m.rgb), max(m.a, max(gloss.r, max(gloss.g, gloss.b))));
            return over(m, c);
        }

        // The tubes: glass around something that ends at the level.
        float radius = kind == 2 ? TUBE : NEON;
        float ends = s.a.y - (kind == 2 ? 0.08 : 0.13), z = w.z / radius;
        float stop = -ends + 2 * ends * level;
        float edgeAt = stop + (kind == 2 ? 0.055 * (z * z - 0.35) + s.a.w * 0.30 * z : 0.0);
        float inside = level > 0.001 ? smoothstep(px, -px, w.x - edgeAt) : 0.0;
        float3 light = hue((w.x + ends) / (2 * ends), s);
        float3 col; float a;
        if (kind == 2) {
            float bottom = saturate(dot(n, normalize(float3(0.25, 0.30, 0.80))));
            float3 wet = light * (0.20 + 0.36 * ndv + 0.95 * pow(bottom, 2.0)) + light * f * 0.4;
            // The surface: a bright line where the liquid ends, a few bubbles below it.
            float line = exp(-pow((w.x - edgeAt + 0.012) / 0.014, 2.0));
            wet += (light * 0.8 + 0.30) * line;
            for (int i = 0; i < 9; i++) {
                float h1 = fract(sin(float(i) * 12.9898) * 43758.5453), h2 = fract(sin(float(i) * 78.233) * 12543.123), h3 = fract(sin(float(i) * 37.719) * 9631.77);
                float2 b = float2(-ends + 0.18 + (2 * ends - 0.36) * h1, (h2 - 0.5) * radius * 1.15);
                float size = 0.014 + 0.026 * h3, far_ = length(float2(w.x, w.z) - b) / size;
                if (b.x + size > edgeAt - 0.03) continue;
                wet += (light * 0.7 + 0.25) * (exp(-pow((far_ - 0.85) / 0.22, 2.0)) * 0.55 + exp(-dot((float2(w.x, w.z) - b) / size + float2(0.35, 0.35), (float2(w.x, w.z) - b) / size + float2(0.35, 0.35)) * 9.0) * 0.8);
            }
            float3 empty = mix(float3(0.75), float3(0.55, 0.57, 0.62), s.glass.w);
            col = mix(empty, wet, inside);
            a = mix(0.10 + 0.55 * f + 0.10 * (1 - ndv), 0.96, inside);
        } else {
            float core = exp(-z * z * 5.5), hot = exp(-z * z * 26.0);
            float on = inside * smoothstep(0.0, 0.05, w.x + ends);
            float3 burn = light * (0.55 + 1.7 * core) + hot * 1.1;
            float3 off = mix(float3(0.45), float3(0.10, 0.10, 0.11), s.glass.w) * (0.5 + 0.7 * hot);
            col = mix(off, burn, on);
            a = mix(0.36 + 0.4 * f + 0.25 * hot, 1.0, on);
        }
        float4 m = float4(finish(col) * a, a);
        float3 gloss = finish(mirror * coat * (kind == 2 ? 1.25 : 0.8));
        m = float4(m.rgb + gloss * (1 - m.rgb), max(m.a, max(gloss.r, max(gloss.g, gloss.b))));
        return over(m, c);
    }

    fragment float4 levelFragment(V in [[stage_in]], constant S &s [[buffer(0)]], constant float2 *balls [[buffer(1)]]) {
        int step = s.view.z > 1.5 ? 2 : 1;
        float4 c = 0;
        for (int i = 0; i < 8; i += step) c += levelSample(in.point + spread[i] / s.view.z, s, balls);
        c *= 0.125 * float(step);
        float2 edge = saturate(min(in.point, s.view.xy - in.point) / 3.0);
        return c * edge.x * edge.y;
    }
    """
}
