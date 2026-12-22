/// The pets' pen as a small world on a block of earth: a lawn of single blades, a cottage,
/// a tree, a fence. It is drawn once and kept, together with how far away everything is. The
/// pets are drawn into it for every frame, each only where it stands, so they pass behind
/// the tree and throw their shadow on whatever is there.
extension StageShader {
    static let pen = common + """

    // S for the pen: a: night, dusk, time, blades per unit; b: half width, half depth, thickness, lamp
    // c: cottage x, z, size, -; d: tree x, z, size, -; e: bed x, z, bowls x, z; f: pad x, z, on, -; g: lantern x, z, height, -

    struct Air { float3 key, sun, top, low, lamp; float glow; };

    static Air air(constant S &s) {
        float night = s.a.x, dusk = s.a.y;
        Air a;
        a.key = normalize(s.key.xyz);
        a.sun = mix(mix(float3(1.00, 0.95, 0.86) * 1.55, float3(1.0, 0.58, 0.32) * 1.35, dusk), float3(0.30, 0.42, 0.85) * 0.62, night);
        a.top = mix(mix(float3(0.52, 0.64, 0.86), float3(0.52, 0.46, 0.66), dusk), float3(0.075, 0.105, 0.26), night);
        a.low = mix(mix(float3(0.34, 0.36, 0.24), float3(0.36, 0.26, 0.24), dusk), float3(0.03, 0.045, 0.10), night);
        a.lamp = float3(s.g.x, s.g.z, s.g.y);
        a.glow = max(night, dusk * 0.6);
        return a;
    }

    static float3 finishPen(float3 c) {
        c = max(c, 0.0);
        c = c * (1.0 + c * 0.16) / (1.0 + c * 0.55);
        return pow(saturate(c), 1.0 / 2.2);
    }

    /// Soft matter: clay, plush, leaves. `fuzz` is the light that catches in its edge.
    static float3 matte(float3 base, float3 p, float3 n, float3 v, float lit, float ao, float fuzz, float gloss, Air a) {
        float ndl = dot(n, a.key);
        float wrap = saturate((ndl + 0.28) / 1.28);
        float3 light = a.sun * wrap * mix(0.12, 1.0, lit);
        light += mix(a.low, a.top, n.y * 0.5 + 0.5) * ao;
        // The lantern, warm and close.
        float3 to = a.lamp - p;
        float far2 = dot(to, to);
        light += float3(1.0, 0.50, 0.16) * a.glow * 0.85 * saturate(dot(n, normalize(to)) * 0.6 + 0.4) / (0.10 + far2) * mix(0.5, 1.0, ao);
        float rim = pow(1 - saturate(dot(n, v)), 3.0);
        float3 c = base * light + (base * 0.6 + 0.06) * rim * fuzz * (a.top * 0.9 + a.sun * 0.35 * lit) * ao;
        if (gloss > 0) {
            float3 h = normalize(a.key + v);
            float shine = pow(saturate(dot(n, h)), mix(20.0, 240.0, gloss));
            c += a.sun * shine * lit * gloss * 0.85;
            c += (a.top * 0.5) * (0.04 + 0.5 * pow(1 - saturate(dot(n, v)), 5.0)) * gloss * saturate(reflect(-v, n).y + 0.3);
        }
        return c;
    }

    static float egg(float3 p, float3 r) {
        float k0 = length(p / r), k1 = length(p / (r * r));
        return k0 * (k0 - 1.0) / max(k1, 1e-4);
    }

    static float3 yaw3(float3 p, float a) { float c = cos(a), s = sin(a); return float3(c * p.x - s * p.z, p.y, s * p.x + c * p.z); }
    static float3 nod3(float3 p, float a) { float c = cos(a), s = sin(a); return float3(p.x, c * p.y - s * p.z, s * p.y + c * p.z); }
    static float3 lean3(float3 p, float a) { float c = cos(a), s = sin(a); return float3(c * p.x - s * p.y, s * p.x + c * p.y, p.z); }

    static float2 pick(float2 a, float2 b) { return a.x < b.x ? a : b; }

    // MARK: World

    static float ground(float2 p) { return 0.018 * (noise(float3(p * 1.7, 2.0)) - 0.5); }

    // Parts: 0 earth, 1 lawn (under the blades), 2 fence, 3 wall, 4 roof, 5 dark inside, 6 trunk, 7 leaves, 8 fruit,
    // 9 bed, 10 cushion, 11 bowl, 12 water, 13 food, 14 stone, 15 petals, 16 flower's eye, 17 stalk, 18 iron, 19 lamp, 20 pad, 21 pad light, 22 door frame
    static float2 world(float3 p, constant S &s) {
        float2 half_ = s.b.xy;
        float plan = rect2(p.xz, half_, 0.24);
        float thick = s.b.z;
        // The block: turf on top, earth below, a little eaten away.
        float lawn = smax(plan, max(p.y - ground(p.xz), -0.055 - p.y), 0.05);
        float crumble = 0.030 * (noise(p * 9.0) - 0.4) + 0.012 * noise(p * 27.0);
        float earth = smax(plan + 0.035 + crumble + 0.025 * saturate(-p.y / thick), max(p.y + 0.02, -thick - p.y), 0.05);
        float2 best = pick(float2(lawn, 1), float2(earth * 0.8, 0));
        if (p.y < -0.06) return best;

        // Fence behind and at the sides: posts with round heads, two rails.
        {
            float2 f = half_ - 0.105;
            float back = -f.y;
            float3 q = p;
            float d = 1e4;
            float gap = 0.30;
            float span = f.x * 2.0, n = round(span / gap); gap = span / n;
            float x = clamp(round((q.x + f.x) / gap), 0.0, n) * gap - f.x;
            float3 a = q - float3(x, 0.13, back);
            d = min(d, slab3(a, float3(0.026, 0.165, 0.020), 0.012));
            float rails = min(slab3(q - float3(0, 0.105, back + 0.024), float3(f.x, 0.020, 0.009), 0.007),
                              slab3(q - float3(0, 0.215, back + 0.024), float3(f.x, 0.020, 0.009), 0.007));
            d = min(d, rails);
            float side = q.x < 0 ? -f.x : f.x;
            float deep = f.y * 1.45, m = round(deep / 0.30), g2 = deep / m;
            float z = clamp(round((q.z - back) / g2), 0.0, m) * g2 + back;
            d = min(d, slab3(q - float3(side, 0.13, z), float3(0.020, 0.165, 0.026), 0.012));
            float inward = side < 0 ? 0.024 : -0.024;
            float mid = back + deep * 0.5;
            d = min(d, slab3(q - float3(side + inward, 0.105, mid), float3(0.009, 0.020, deep * 0.5), 0.007));
            d = min(d, slab3(q - float3(side + inward, 0.215, mid), float3(0.009, 0.020, deep * 0.5), 0.007));
            best = pick(best, float2(d, 2));
        }
        // Cottage.
        if (s.c.z > 0) {
            float3 q = (p - float3(s.c.x, 0, s.c.y)) / s.c.z;
            q = yaw3(q, 0.30);
            float far_ = slab3(q - float3(0, 0.4, 0), float3(0.46, 0.5, 0.40), 0.0);
            if (far_ > 0.12) best = pick(best, float2((far_ + 0.04) * s.c.z, 4));
            else {
                float wall = slab3(q - float3(0, 0.20, 0), float3(0.31, 0.24, 0.26), 0.02);
                // Gable: cut by the two sides of the roof.
                float2 r = float2(abs(q.x), q.y - 0.72);
                float slope_ = dot(r, normalize(float2(0.80, 0.86)));
                float gable = max(max(abs(q.x) - 0.31, abs(q.z) - 0.25), max(slope_ + 0.01, 0.2 - q.y));
                wall = min(wall, gable * 0.9);
                // Round door.
                float door = max(length(float2(q.x, max(q.y - 0.20, 0.0))) - 0.145, -(q.z - 0.02));
                float inside = smax(wall, -door, 0.012);
                best = pick(best, float2(inside * s.c.z, 3));
                float frame = max(abs(length(float2(q.x, max(q.y - 0.20, 0.0))) - 0.158) - 0.020, abs(q.z - 0.262) - 0.018);
                best = pick(best, float2(frame * 0.9 * s.c.z, 22));
                // Roof with rows of shingles.
                float2 along = float2(dot(r, normalize(float2(0.86, -0.80))), slope_);
                float row = fract(along.x * 9.0);
                float roof = max(abs(along.y - 0.030 - 0.018 * (1 - row)) - 0.026, abs(along.x - 0.235) - 0.285);
                roof = max(roof, abs(q.z) - 0.345);
                best = pick(best, float2(roof * 0.75 * s.c.z, 4));
                float chimney = slab3(q - float3(0.18, 0.66, -0.12), float3(0.050, 0.13, 0.050), 0.012);
                chimney = max(chimney, -slab3(q - float3(0.18, 0.80, -0.12), float3(0.026, 0.06, 0.026), 0.004));
                best = pick(best, float2(chimney * s.c.z, 14));
            }
        }
        // Tree.
        if (s.d.z > 0) {
            float3 q = (p - float3(s.d.x, 0, s.d.y)) / s.d.z;
            float far_ = length(q - float3(0, 0.55, 0)) - 0.62;
            if (far_ > 0.12) best = pick(best, float2((far_ + 0.05) * s.d.z, 7));
            else {
                float bend = 0.05 * sin(q.y * 4.0);
                float trunk = stick(q, float3(0, -0.02, 0), float3(0.03, 0.42, 0), 0.058 - 0.02 * saturate(q.y) + 0.035 * exp(-q.y * 14.0));
                trunk = smin(trunk, stick(q, float3(0.02, 0.28, 0), float3(0.16, 0.46, 0.04), 0.026), 0.05);
                best = pick(best, float2((trunk + 0.004 * noise(q * float3(40, 7, 40))) * 0.85 * s.d.z, 6));
                q.x += bend * 0.3;
                float crown = length(q - float3(0.00, 0.70, 0.00)) - 0.265;
                crown = smin(crown, length(q - float3(-0.22, 0.60, 0.05)) - 0.185, 0.07);
                crown = smin(crown, length(q - float3(0.22, 0.58, 0.02)) - 0.200, 0.07);
                crown = smin(crown, length(q - float3(0.04, 0.56, 0.19)) - 0.170, 0.07);
                crown = smin(crown, length(q - float3(0.08, 0.88, -0.02)) - 0.160, 0.07);
                // Leaves: small round scales all over.
                float3 g = q * 15.0;
                float leaf = 0.0;
                for (int k = 0; k < 2; k++) {
                    float3 cell = floor(g), w = fract(g) - 0.5;
                    float3 j = float3(hash(cell), hash(cell + 7.7), hash(cell + 3.1)) - 0.5;
                    leaf = max(leaf, 1.0 - length(w - j * 0.4) * 1.9);
                    g = g * 1.23 + 3.7;
                }
                crown -= 0.040 * saturate(leaf);
                best = pick(best, float2(crown * 0.62 * s.d.z, 7));
                const float3 fruit[5] = { float3(-0.20, 0.55, 0.245), float3(0.10, 0.70, 0.285), float3(0.27, 0.52, 0.215), float3(-0.09, 0.82, 0.225), float3(0.02, 0.47, 0.345) };
                for (int k = 0; k < 5; k++) best = pick(best, float2((length(q - fruit[k]) - 0.040) * s.d.z, 8));
            }
        }
        // Bed: a ring of wicker with a cushion.
        if (s.e.x < 90) {
            float3 q = p - float3(s.e.x, 0.055, s.e.y);
            float r = length(q.xz);
            float2 t = float2(r - 0.235, q.y);
            float weave = 0.006 * sin(atan2(q.z, q.x) * 34.0) * sin(atan2(t.y, t.x) * 5.0);
            best = pick(best, float2((length(t * float2(1.0, 0.9)) - 0.062 + weave) * 0.8, 9));
            best = pick(best, float2(egg(q - float3(0, -0.012, 0), float3(0.215, 0.055, 0.215)), 10));
        }
        // Bowls.
        if (s.e.z < 90) {
            for (int k = 0; k < 2; k++) {
                float3 q = p - float3(s.e.z + (k == 0 ? -0.135 : 0.135), 0.0, s.e.w + (k == 0 ? 0.0 : 0.045));
                float r = length(q.xz);
                float cup = max(abs(length(float2(r, q.y - 0.125)) - 0.118) - 0.011, q.y - 0.088);
                cup = smin(cup, max(r - 0.095, abs(q.y - 0.018) - 0.018), 0.02);
                best = pick(best, float2(cup * 0.9, k == 0 ? 11 : 23));
                if (k == 0) best = pick(best, float2(max(r - 0.100, abs(q.y - 0.050) - 0.012), 12));
                else {
                    float heap = egg(q - float3(0, 0.045, 0), float3(0.092, 0.050, 0.092));
                    heap -= 0.014 * noise(q * 70.0);
                    best = pick(best, float2(heap * 0.7, 13));
                }
            }
        }
        // Stones that lead from the door.
        if (s.c.z > 0) {
            for (int k = 0; k < 3; k++) {
                float t = float(k);
                float2 at = s.c.xy + float2(0.26 + 0.10 * t, 0.44 + 0.21 * t) * float2(1, 1) * min(s.c.z, 1.0) + float2(0.06 * sin(t * 2.4), 0);
                float3 q = p - float3(at.x, 0.012, at.y);
                best = pick(best, float2(egg(q, float3(0.095 - 0.012 * t, 0.030, 0.075)), 14));
            }
        }
        // Flowers, one here and there; never where the paths are.
        {
            float2 cell = floor(p.xz / 0.34);
            float r1 = hash(float3(cell, 1.0)), r2 = hash(float3(cell, 5.0)), r3 = hash(float3(cell, 9.0));
            float2 at = (cell + 0.5 + (float2(r2, r3) - 0.5) * 0.45) * 0.34;
            float edge_ = rect2(at, half_, 0.24);
            float mid = length(at / half_);
            bool free = r1 < mix(0.12, 0.72, smoothstep(0.55, 1.0, mid)) && edge_ < -0.09;
            if (s.c.z > 0 && length(at - s.c.xy) < 0.55 * s.c.z) free = false;
            if (length(at - s.d.xy) < 0.16) free = false;
            if (s.e.x < 90 && length(at - s.e.xy) < 0.34) free = false;
            if (s.e.z < 90 && length(at - s.e.zw) < 0.32) free = false;
            if (s.f.z > 0 && length(at - s.f.xy) < 0.36) free = false;
            float near_ = length(p.xz - at);
            if (!free) near_ = 0.2;
            if (near_ > 0.10) best = pick(best, float2(max(near_ - 0.07, 0.03), 17));
            else {
                float high = 0.085 + 0.055 * r2;
                float3 q = p - float3(at.x, high, at.y);
                best = pick(best, float2(stick(p, float3(at.x, 0, at.y), float3(at.x, high, at.y), 0.0065), 17));
                q = nod3(q, 0.35 * (r3 - 0.2));
                float ang = atan2(q.z, q.x), part = 6.28318 / 5.0;
                float turn_ = ang - part * round(ang / part);
                float3 w = float3(length(q.xz) * cos(turn_), q.y, length(q.xz) * sin(turn_));
                best = pick(best, float2(egg(w - float3(0.030, 0.004, 0), float3(0.026, 0.009, 0.017)), 15));
                best = pick(best, float2(egg(q - float3(0, 0.008, 0), float3(0.015, 0.011, 0.015)), 16));
            }
        }
        // Lantern.
        {
            float3 q = p - float3(s.g.x, 0, s.g.y);
            float r = length(q.xz);
            if (r > 0.16) best = pick(best, float2(r - 0.10, 18));
            else {
                float h = s.g.z;
                float d = stick(q, float3(0, 0, 0), float3(0, h - 0.05, 0), 0.011);
                d = min(d, drum(q - float3(0, 0.01, 0), 0.030, 0.012, 0.005));
                d = min(d, drum(q - float3(0, h - 0.050, 0), 0.036, 0.007, 0.003));
                float hat = max(length(q.xz) + (q.y - h - 0.085) * 0.95, h + 0.044 - q.y) * 0.7;
                d = min(d, hat);
                best = pick(best, float2(d, 18));
                best = pick(best, float2(egg(q - float3(0, h, 0), float3(0.032, 0.042, 0.032)), 19));
            }
        }
        // The bot's place to charge.
        if (s.f.z > 0) {
            float3 q = p - float3(s.f.x, 0, s.f.y);
            best = pick(best, float2(drum(q - float3(0, 0.020, 0), 0.215, 0.026, 0.012), 20));
            float r = length(q.xz);
            best = pick(best, float2(max(abs(r - 0.165) - 0.011, abs(q.y - 0.046) - 0.004), 21));
        }
        return best;
    }

    static float3 worldNormal(float3 p, constant S &s) {
        float2 e = float2(0.0022, -0.0022);
        return normalize(e.xyy * world(p + e.xyy, s).x + e.yyx * world(p + e.yyx, s).x
                       + e.yxy * world(p + e.yxy, s).x + e.xxx * world(p + e.xxx, s).x);
    }

    static float worldShade(float3 p, float3 key, constant S &s, int steps) {
        float lit = 1, w = 0.02;
        for (int i = 0; i < steps; i++) {
            float3 q = p + key * w;
            float g = world(q, s).x;
            lit = min(lit, 0.5 + 0.5 * g / (0.075 * w + 0.004));
            if (lit < 0.0 || q.y > 1.15) break;
            w += clamp(g, 0.018, 0.10);
        }
        lit = saturate(lit);
        return lit * lit * (3 - 2 * lit);
    }

    static float worldAO(float3 p, float3 n, constant S &s) {
        float sum = 0, scale = 1;
        for (int i = 1; i <= 5; i++) {
            float r = 0.035 * float(i);
            sum += (r - world(p + n * r, s).x) * scale;
            scale *= 0.75;
        }
        return saturate(1 - 2.6 * sum);
    }

    static float2 seek(Ray ray, constant S &s, float from, float to, int steps) {
        float t = from;
        for (int i = 0; i < steps; i++) {
            float2 m = world(ray.o + ray.d * t, s);
            if (m.x < 0.0008) return float2(t, m.y);
            t += m.x * 0.9;
            if (t > to) break;
        }
        return float2(-1, 0);
    }

    static float3 lawnColour(float2 at, float up) {
        float patch_ = noise(float3(at * 2.3, 4.0));
        float3 root = float3(0.040, 0.130, 0.016), tip = mix(float3(0.185, 0.420, 0.055), float3(0.330, 0.500, 0.075), patch_);
        return mix(root, tip, up);
    }

    static float4 worldSample(float2 point, constant S &s) {
        Ray ray = rayAt(point, s);
        Air a = air(s);
        float top = (1.15 - ray.o.y) / ray.d.y, bottom = (-s.b.z - 0.02 - ray.o.y) / ray.d.y;
        float2 m = seek(ray, s, top, bottom, 150);
        float3 v = -ray.d;

        // The blades of the lawn stand up to `tall`.
        float tall = 0.052;
        float tIn = (tall + 0.012 - ray.o.y) / ray.d.y, tOut = (-0.012 - ray.o.y) / ray.d.y;
        if (m.x > 0) tOut = min(tOut, m.x);
        if (tOut > tIn) {
            float cell = 1.0 / s.a.w;
            for (int i = 0; i < 40; i++) {
                float t = mix(tIn, tOut, (float(i) + 0.5) / 40.0);
                float3 p = ray.o + ray.d * t;
                float inside = rect2(p.xz, s.b.xy - 0.012, 0.23);
                if (inside > 0.0) continue;
                float2 c = floor(p.xz / cell);
                float r1 = hash(float3(c, 2.0)), r2 = hash(float3(c, 6.0)), r3 = hash(float3(c, 11.0));
                float base = ground(p.xz);
                float high = tall * (0.45 + 0.55 * r1) * (0.65 + 0.35 * noise(float3(c * 0.12, 8.0)));
                float up = (p.y - base) / high;
                if (up < 0.0 || up > 1.0) continue;
                float2 root = (c + 0.5 + (float2(r2, r3) - 0.5) * 0.5) * cell;
                float2 tip = (float2(r3, r1) - 0.5) * cell * 1.1 * up * up;
                if (length(p.xz - root - tip) > cell * 0.42 * (1.05 - up)) continue;
                float3 q = float3(p.x, base + 0.02, p.z);
                float gap = world(q, s).x;
                // Trodden down where something stands.
                if (m.x > 0 && m.y != 1 && world(float3(p.x, 0.05, p.z), s).x < 0.0) continue;
                float lit = worldShade(float3(p.x, p.y + 0.01, p.z), a.key, s, 26);
                float ao = worldAO(q, float3(0, 1, 0), s);
                float3 n = normalize(float3((r2 - 0.5) * 0.9, 1.0, (r3 - 0.5) * 0.9 + 0.25));
                float3 base_ = lawnColour(root, up) * (0.82 + 0.36 * r2);
                float3 c3 = matte(base_, p, n, v, lit, ao * (0.45 + 0.55 * up), 0.5, 0.0, a);
                // Light through the tips.
                c3 += base_ * a.sun * lit * up * 0.22;
                (void)gap;
                return float4(finishPen(c3), 1);
            }
        }
        if (m.x < 0) {
            // The shadow of the block on the desk.
            float3 g = ray.o + ray.d * ((-s.b.z - ray.o.y) / ray.d.y);
            float gap = rect2(g.xz - float2(0.05, 0.05), s.b.xy - 0.06, 0.24);
            float shade_ = 0.50 * exp(-max(gap, 0.0) * 11.0) + 0.22 * exp(-max(gap, 0.0) * 40.0);
            float2 border = saturate(min(point, s.view.xy - point) / 13.0);
            border = border * border * (3 - 2 * border);
            return float4(0, 0, 0, shade_ * border.x * border.y);
        }
        float3 p = ray.o + ray.d * m.x, n = worldNormal(p, s);
        int part = int(m.y + 0.5);
        float lit = worldShade(p + n * 0.004, a.key, s, 34), ao = worldAO(p, n, s);
        float3 base = float3(0.5), glow = 0;
        float fuzz = 0.5, gloss = 0;
        if (part == 0) {
            float layer = smoothstep(0.35, 0.65, noise(float3(p.x * 2.0, p.y * 16.0, p.z * 2.0)));
            base = mix(float3(0.155, 0.080, 0.040), float3(0.250, 0.140, 0.072), layer);
            float pebble = smoothstep(0.80, 0.86, noise(p * 13.0 + 3.0));
            base = mix(base, float3(0.42, 0.38, 0.33), pebble);
        } else if (part == 1) {
            base = p.y < -0.004 || n.y < 0.6 ? mix(float3(0.06, 0.17, 0.02), float3(0.17, 0.36, 0.05), saturate(n.y + 0.3)) : lawnColour(p.xz, 0.12);
        } else if (part == 2) {
            float grain = noise(p * float3(90, 14, 90));
            base = mix(float3(0.70, 0.64, 0.54), float3(0.86, 0.82, 0.73), grain);
        } else if (part == 3) {
            float3 q = yaw3((p - float3(s.c.x, 0, s.c.y)) / s.c.z, 0.30);
            base = float3(0.86, 0.76, 0.58);
            // Boards, and a warm room behind the door.
            base *= 1 - 0.22 * smoothstep(0.42, 0.48, abs(fract(q.y * 9.0) - 0.5));
            if (q.z < 0.22 && length(float2(q.x, max(q.y - 0.20, 0.0))) < 0.17) {
                base = float3(0.10, 0.055, 0.03);
                glow = float3(1.0, 0.46, 0.12) * a.glow * 0.62;
                ao = 0.5;
            }
        } else if (part == 4) {
            float3 q = yaw3((p - float3(s.c.x, 0, s.c.y)) / s.c.z, 0.30);
            float2 r = float2(abs(q.x), q.y - 0.72);
            float along = dot(r, normalize(float2(0.86, -0.80))) * 9.0;
            float tile = floor(q.z * 11.0 + 0.5 * fmod(floor(along), 2.0));
            float tone = hash(float3(tile, floor(along), q.x > 0 ? 1.0 : 0.0));
            base = mix(float3(0.62, 0.155, 0.075), float3(0.80, 0.26, 0.12), tone);
            float seam = abs(fract(q.z * 11.0 + 0.5 * fmod(floor(along), 2.0)) - 0.5);
            base *= 1 - 0.35 * smoothstep(0.42, 0.49, seam);
            gloss = 0.12;
        } else if (part == 6) base = mix(float3(0.17, 0.095, 0.05), float3(0.30, 0.18, 0.10), noise(p * float3(60, 9, 60)));
        else if (part == 7) {
            float3 q = (p - float3(s.d.x, 0, s.d.y)) / s.d.z;
            float up = saturate((q.y - 0.4) / 0.6);
            base = mix(float3(0.045, 0.185, 0.030), float3(0.205, 0.420, 0.055), up * 0.7 + 0.45 * noise(q * 11.0) - 0.05);
            fuzz = 0.8;
        } else if (part == 8) { base = float3(0.78, 0.06, 0.04); gloss = 0.7; }
        else if (part == 9) base = mix(float3(0.42, 0.24, 0.11), float3(0.60, 0.38, 0.19), noise(p * 60.0));
        else if (part == 10) { base = float3(0.80, 0.27, 0.24); fuzz = 1.0; }
        else if (part == 11) { base = float3(0.16, 0.42, 0.78); gloss = 0.8; }
        else if (part == 23) { base = float3(0.92, 0.50, 0.12); gloss = 0.8; }
        else if (part == 12) { base = float3(0.20, 0.50, 0.66); gloss = 1.0; n = normalize(n + 0.05 * float3(noise(p * 40.0) - 0.5, 0, noise(p * 40.0 + 9.0) - 0.5)); }
        else if (part == 13) base = mix(float3(0.24, 0.11, 0.045), float3(0.42, 0.21, 0.09), noise(p * 90.0));
        else if (part == 14) base = mix(float3(0.40, 0.39, 0.38), float3(0.58, 0.56, 0.53), noise(p * 24.0));
        else if (part == 15) {
            float k = hash(float3(floor(p.xz / 0.34), 13.0));
            base = k < 0.34 ? float3(0.95, 0.93, 0.90) : k < 0.62 ? float3(0.95, 0.40, 0.52) : k < 0.82 ? float3(0.98, 0.72, 0.14) : float3(0.52, 0.42, 0.92);
            fuzz = 0.9; ao = max(ao, 0.7);
        } else if (part == 16) { base = float3(0.98, 0.62, 0.08); ao = max(ao, 0.7); }
        else if (part == 17) base = float3(0.10, 0.27, 0.04);
        else if (part == 18) { base = float3(0.030, 0.032, 0.036); gloss = 0.5; }
        else if (part == 19) { base = float3(0.95, 0.86, 0.66); glow = float3(1.0, 0.62, 0.24) * a.glow * 2.6; gloss = 0.5; }
        else if (part == 20) { base = float3(0.060, 0.064, 0.074); gloss = 0.4; }
        else if (part == 21) { base = float3(0.9, 0.45, 0.28); glow = float3(1.0, 0.33, 0.14) * (0.55 + 0.6 * a.glow); }
        else if (part == 22) base = float3(0.92, 0.88, 0.80);
        float3 c = matte(base, p, n, v, lit, ao, fuzz, gloss, a) + glow;
        return float4(finishPen(c), 1);
    }

    fragment float4 worldFragment(V in [[stage_in]], constant S &s [[buffer(0)]]) {
        float4 c = 0;
        // Sixteen rays, eight on a Retina display.
        int n = int(s.a.z);
        for (int i = 0; i < n; i++) {
            // A regular net, turned: each in a row and a column of its own.
            float2 at = float2((float(i) + 0.5) / float(n), fract(float(i) * 0.61803 + 0.31)) - 0.5;
            c += worldSample(in.point + at * 1.25 / s.view.z, s);
        }
        return c / float(n);
    }

    /// How far away the world is, and whether the sun reaches it, blades left out: what stands on the lawn sinks into it a little.
    fragment float4 depthFragment(V in [[stage_in]], constant S &s [[buffer(0)]]) {
        Ray ray = rayAt(in.point, s);
        float top = (1.15 - ray.o.y) / ray.d.y, bottom = (-s.b.z - 0.02 - ray.o.y) / ray.d.y;
        float2 m = seek(ray, s, top, bottom, 150);
        if (m.x < 0) return float4(1e4, 1, 0, 0);
        float3 p = ray.o + ray.d * m.x;
        return float4(m.x, worldShade(p + float3(0, 0.02, 0), normalize(s.key.xyz), s, 34), 0, 0);
    }

    fragment float4 backFragment(V in [[stage_in]], constant S &s [[buffer(0)]], texture2d<float> back [[texture(0)]]) {
        return back.read(uint2(in.position.xy));
    }

    """ + pets
}
