/// The turntable as a model: a console with a sloping front, a platter, a record with
/// grooves, a tonearm, a knob and three keys. Seen from above and a little from the front.
///
/// The record itself does not turn here. Where its label lies the picture has a window that
/// only holds the light, and the turning picture shows through from behind.
enum StageShader {
    static let common = """

    /// One scene: how it is seen and what is in it.
    struct S {
        float4 view;    // width, height in points; pixels per point; time
        float4 cam;     // what the camera looks at; how far away it is
        float4 lens;    // that point on screen; points per unit; tilt (0: straight from above)
        float4 key;     // direction to the key light; strength
        float4 spot;    // the one spot of colour
        float4 a, b, c, d, e, f, g;
        float4 key0, key1, key2, glass;
    };

    struct Ray { float3 o, d; };

    static float3 upOf(constant S &s) { return float3(0, sin(s.lens.w), -cos(s.lens.w)); }
    static float3 eyeOf(constant S &s) { return float3(0, cos(s.lens.w), sin(s.lens.w)); }

    static Ray rayAt(float2 point, constant S &s) {
        float2 q = (point - s.lens.xy) / s.lens.z;
        float3 eye = eyeOf(s) * s.cam.w;
        Ray r;
        r.o = s.cam.xyz + eye;
        r.d = normalize(float3(q.x, 0, 0) - upOf(s) * q.y - eye);
        return r;
    }

    vertex V stageVertex(uint id [[vertex_id]], constant S &s [[buffer(0)]]) {
        float2 corner = float2(id & 1, id >> 1);
        V out;
        out.point = corner * s.view.xy;
        out.position = float4(corner.x * 2 - 1, 1 - corner.y * 2, 0, 1);
        return out;
    }

    static float slab3(float3 p, float3 half_, float r) {
        float3 q = abs(p) - half_ + r;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }
    static float rect2(float2 p, float2 half_, float r) {
        float2 q = abs(p) - half_ + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }
    /// A standing cylinder with a round edge; `p.y` runs from the middle.
    static float drum(float3 p, float radius, float half_, float r) {
        float2 q = float2(length(p.xz) - radius, abs(p.y) - half_) + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }
    static float stick(float3 p, float3 a, float3 b, float r) {
        float3 pa = p - a, ba = b - a;
        return length(pa - ba * saturate(dot(pa, ba) / dot(ba, ba))) - r;
    }
    static float smin(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * h * k / 6.0;
    }
    static float smax(float a, float b, float k) { return -smin(-a, -b, k); }

    /// Roughness, metal and a clear coat over one colour, in the light of the studio.
    struct Skin { float3 base; float metal, rough, coat; float3 glow; };

    static Skin skin(float3 base, float metal, float rough, float coat) {
        Skin k; k.base = base; k.metal = metal; k.rough = rough; k.coat = coat; k.glow = 0; return k;
    }

    /// What the parts mirror. The softbox stands so that its edge runs across the case.
    static float3 room(float3 d, float rough) {
        float3 c = studio(d, rough, normalize(float3(-0.56, 0.60, -0.57)));
        return c * 0.62 * smoothstep(-0.25, 0.9, dot(d, normalize(float3(-0.45, 0.70, -0.55))) + 0.25);
    }

    static float3 paint(Skin k, float3 n, float3 v, float3 mirror, float3 key, float strength, float lit, float ao) {
        float ndv = saturate(dot(n, v)), f = pow(1 - ndv, 5.0);
        float ndl = saturate(dot(n, key));
        float3 f0 = mix(float3(0.040) * (1 - 0.55 * k.rough), k.base, k.metal);
        float3 h = normalize(key + v);
        float a = max(k.rough * k.rough, 0.004), ndh = saturate(dot(n, h));
        float t = ndh * ndh * (a * a - 1) + 1;
        float shine = min(a * a / (3.14159 * t * t), 60.0);
        float3 sun = float3(1.0, 0.975, 0.94) * strength;
        float3 c = k.base * (1 - k.metal) * (ambient(n) * 0.50 * ao + sun * 0.80 * ndl * lit);
        float3 fr = f0 + (1 - f0) * f * (1 - k.rough * 0.7);
        c += mirror * fr * mix(0.35, 1.0, ao) * mix(0.62, 1.0, lit);
        c += sun * shine * fr * ndl * lit * 0.16;
        return c + k.glow;
    }
    """

    static let deck = common + """

    // Parts: 0 console, 1 platter, 2 record, 3 chrome, 4 dark metal, 5 cartridge, 6 knob, 7 keys, 8 display, 9 rubber
    static float3 armLocal(float3 p, constant S &s) {
        // Along the arm: x from the pivot to the needle, y up, z across.
        float3 q = p - float3(s.e.x, 0.135, s.e.y);
        float c_ = cos(s.a.x), s_ = sin(s.a.x);
        q = float3(c_ * q.x + s_ * q.z, q.y, -s_ * q.x + c_ * q.z);
        // Down to the record, or lifted off it.
        float dip = -0.030 + 0.085 * s.a.y;
        float ca = cos(dip), sa = sin(dip);
        return float3(ca * q.x + sa * q.y, -sa * q.x + ca * q.y, q.z);
    }

    static float2 near2(float2 a, float2 b) { return a.x < b.x ? a : b; }

    static float2 arm(float3 p, constant S &s) {
        float3 q = armLocal(p, s);
        float len = s.e.z, off = s.e.w;
        float2 bend = float2(len * 0.80, 0);
        float2 toHead = float2(cos(off), sin(off));
        float3 head = float3(bend.x + toHead.x * len * 0.20, 0, toHead.y * len * 0.20);
        float bound = stick(q, float3(-0.2, 0, 0), float3(len, 0, 0), 0.0);
        if (bound > 0.34) return float2(bound - 0.24, 3);
        // The tube, one soft bend.
        float tube = stick(q, float3(-0.16, 0, 0), float3(bend.x, 0, 0), 0.0165);
        tube = smin(tube, stick(q, float3(bend.x, 0, 0), float3(bend.x + toHead.x * len * 0.12, 0, toHead.y * len * 0.12), 0.0165), 0.03);
        float2 best = float2(tube, 3);
        // Collar where the head is screwed on.
        float3 h = q - float3(bend.x, 0, 0);
        h = float3(toHead.x * h.x + toHead.y * h.z, h.y, -toHead.y * h.x + toHead.x * h.z);
        float along = len * 0.20;
        best = near2(best, float2(drum((h - float3(along * 0.50, 0, 0)).yxz, 0.024, 0.016, 0.005), 4));
        // The headshell with its finger lift, and the cartridge under it.
        float shell_ = slab3(h - float3(along * 0.88, 0.0, 0), float3(0.070, 0.010, 0.036), 0.008);
        shell_ = min(shell_, stick(h, float3(along * 0.98, 0.002, 0.036), float3(along * 1.02, 0.016, 0.092), 0.0055));
        best = near2(best, float2(shell_, 4));
        best = near2(best, float2(slab3(h - float3(along * 1.04, -0.020, 0), float3(0.076, 0.018, 0.041), 0.010), 5));
        // The weight that balances it.
        float3 w = q - float3(-0.175, 0, 0);
        float weight = drum(w.yxz, 0.058 - 0.0025 * smoothstep(0.3, 0.8, abs(fract(w.x * 38.0) - 0.5) * 2.0), 0.052, 0.012);
        best = near2(best, float2(weight, 4));
        return best;
    }

    static float2 map(float3 p, constant S &s) {
        bool console = s.b.y > 0.5, compact = s.b.w > 0.5;
        float2 best = float2(1e4, 0);
        float tilt = s.lens.w;
        float3 eye = eyeOf(s), up = upOf(s);
        float3 f = float3(p.x, 0, 0);
        if (!compact) {
            // On the sloping front: x across, y down the slope, z out of it.
            float3 r = p - float3(0, 0, s.f.y);
            f = float3(p.x, -dot(r, up), dot(r, eye));
        }
        if (console) {
            float back = s.f.x, front = s.f.y + s.f.z * cos(tilt) + 0.02, high = s.f.w;
            float2 mid = float2(0, (front - back) * 0.5);
            float plan = rect2(p.xz - mid, float2(1.0, (front + back) * 0.5), 0.17);
            float d = smax(plan, max(p.y, -high - p.y), 0.045);
            d = smax(d, f.z, 0.030);
            // The keys sit in wells, the display behind glass.
            if (f.z > -0.09 && f.y > -0.02) {
                float wells = rect2(f.xy - s.key0.xy, s.key0.zw + 0.012, 0.060);
                wells = min(wells, rect2(f.xy - s.key1.xy, s.key1.zw + 0.012, 0.060));
                wells = min(wells, rect2(f.xy - s.key2.xy, s.key2.zw + 0.012, 0.060));
                d = smax(d, -max(wells, -0.055 - f.z), 0.010);
                d = smax(d, -max(rect2(f.xy - s.glass.xy, s.glass.zw, 0.060), -0.014 - f.z), 0.008);
            }
            // A shallow well around the platter.
            float2 c = p.xz - s.d.xy;
            float round_ = abs(length(c) - (s.d.z + 0.055)) - 0.016;
            d = smax(d, -max(round_, -0.02 - p.y), 0.012);
            best = float2(d, 0);
        }
        if (!compact) {
            float3 k = f - float3(s.key0.xy, 0.0);
            float d = slab3(k - float3(0, 0, -0.010 - 0.022 * s.c.x), float3(s.key0.zw, 0.034), 0.024);
            float3 k1 = f - float3(s.key1.xy, 0.0);
            d = min(d, slab3(k1 - float3(0, 0, -0.010 - 0.022 * s.c.y), float3(s.key1.zw, 0.034), 0.024));
            float3 k2 = f - float3(s.key2.xy, 0.0);
            d = min(d, slab3(k2 - float3(0, 0, -0.010 - 0.022 * s.c.z), float3(s.key2.zw, 0.034), 0.024));
            best = near2(best, float2(d, 7));
            best = near2(best, float2(slab3(f - float3(s.glass.xy, -0.018), float3(s.glass.zw - 0.004, 0.008), 0.006), 8));
        }
        // Platter and record.
        float3 c = p - float3(s.d.x, 0, s.d.y);
        float radius = s.d.z;
        float plate = drum(c - float3(0, 0.030, 0), radius + 0.034, 0.036, 0.014);
        best = near2(best, float2(plate, 1));
        float disc = drum(c - float3(0, 0.077, 0), radius, 0.009, 0.007);
        best = near2(best, float2(disc, 2));
        best = near2(best, float2(stick(c, float3(0, 0.05, 0), float3(0, 0.112, 0), 0.0135), 3));
        // The arm's post.
        float3 v = p - float3(s.e.x, 0, s.e.y);
        float post = length(v.xz);
        if (post > 0.30) best = near2(best, float2(post - 0.20, 4));
        else {
            float ped = drum(v - float3(0, 0.014, 0), 0.150, 0.016, 0.008);
            best = near2(best, float2(ped, 4));
            best = near2(best, float2(drum(v - float3(0, 0.035, 0), 0.118, 0.018, 0.008), 3));
            best = near2(best, float2(drum(v - float3(0, 0.09, 0), 0.052, 0.062, 0.010), 4));
            best = near2(best, float2(drum(v - float3(0, 0.158, 0), 0.030, 0.008, 0.005), 3));
        }
        best = near2(best, arm(p, s));
        // The rest the arm lies on, beside the record.
        if (!compact) {
            float3 r = p - float3(s.g.w, 0, s.e.y + s.e.z * 0.60);
            float d = drum(r - float3(0, 0.04, 0), 0.017, 0.045, 0.006);
            float2 u_ = float2(r.x, r.y - 0.112);
            float cradle = abs(length(u_) - 0.030) - 0.0075;
            cradle = max(cradle, u_.y - 0.006);
            d = min(d, max(cradle, abs(r.z) - 0.012));
            best = near2(best, float2(d * 0.9, 4));
            // The knob for the volume.
            float3 n = p - float3(s.g.x, 0, s.g.y);
            float far_ = length(n.xz);
            if (far_ > s.g.z + 0.10) best = near2(best, float2(far_ - s.g.z - 0.03, 6));
            else {
                float ang = atan2(n.z, n.x);
                float knurl = 0.0035 * smoothstep(-0.2, 0.6, sin(ang * 40.0));
                float d2 = drum(n - float3(0, 0.052, 0), s.g.z - knurl, 0.050, 0.012);
                d2 = smax(d2, -(length(n - float3(0, 0.30, 0)) - 0.205), 0.010);
                best = near2(best, float2(d2 * 0.9, 6));
                best = near2(best, float2(drum(n - float3(0, 0.004, 0), s.g.z + 0.012, 0.006, 0.003), 9));
            }
        }
        return best;
    }

    static float3 slope(float3 p, constant S &s) {
        float2 e = float2(0.0012, -0.0012);
        return normalize(e.xyy * map(p + e.xyy, s).x + e.yyx * map(p + e.yyx, s).x
                       + e.yxy * map(p + e.yxy, s).x + e.xxx * map(p + e.xxx, s).x);
    }

    static float shadow(float3 p, float3 key, constant S &s, float wide) {
        float lit = 1, w = 0.012;
        for (int i = 0; i < 30; i++) {
            float3 q = p + key * w;
            float g = map(q, s).x;
            lit = min(lit, 0.5 + 0.5 * g / (wide * w));
            if (lit < 0.0 || q.y > 0.26) break;
            w += clamp(g * 0.9, 0.010, 0.09);
        }
        lit = saturate(lit);
        return lit * lit * (3 - 2 * lit);
    }

    static float occlusion(float3 p, float3 n, constant S &s) {
        float sum = 0, scale = 1;
        for (int i = 1; i <= 5; i++) {
            float r = 0.022 * float(i);
            sum += (r - map(p + n * r, s).x) * scale;
            scale *= 0.78;
        }
        return saturate(1 - 5.0 * sum);
    }

    static float3 spectrum(float w) {
        // Wavelengths in µm to linear colour, roughly.
        float3 x = (float3(w) - float3(0.610, 0.545, 0.450)) / float3(0.050, 0.045, 0.036);
        float3 c = exp(-x * x);
        c.r += 0.25 * exp(-pow((w - 0.430) / 0.020, 2.0));
        return c;
    }

    /// Light on fine grooves running around the middle: two fans that open to the lamps.
    static float3 grooves(float3 p, float3 v, float3 key, constant S &s, float strength) {
        float2 c = p.xz - s.d.xy;
        float r = length(c);
        float3 out_ = normalize(float3(c.x, 0, c.y)), along = float3(-out_.z, 0, out_.x);
        // Quiet bands between the tracks.
        float at = r / s.d.z;
        float track = 1;
        const float gaps[5] = { 0.855, 0.765, 0.665, 0.575, 0.500 };
        for (int i = 0; i < 5; i++) track *= smoothstep(0.003, 0.009, abs(at - gaps[i]));
        track *= smoothstep(0.955, 0.945, at) * smoothstep(0.415, 0.425, at);
        // Loud and quiet passages cut differently deep.
        float cut = 0.72 + 0.28 * noise(float3(r * 260.0, 3.0, 0)) + 0.35 * (noise(float3(r * 46.0, 9.0, 0)) - 0.5);
        float3 sum = 0;
        float3 lamps[3] = { key, normalize(float3(-0.95, 0.42, 0.30)), normalize(float3(0.70, 0.60, 0.55)) };
        float3 colours[3] = { float3(1.0, 0.98, 0.95) * 1.0, float3(0.8, 0.9, 1.0) * 0.42, float3(1.0, 0.9, 0.82) * 0.34 };
        for (int i = 0; i < 3; i++) {
            float3 h = lamps[i] + v;
            float across = dot(normalize(h), along);
            float lean = dot(normalize(h), out_);
            float fan = exp(-across * across / 0.0060) + 0.16 * exp(-across * across / 0.036);
            float reach = exp(-lean * lean / 0.34);
            float3 tone = 1;
            if (s.b.x > 0.5 && s.b.x < 1.5) {
                // Prism: the grooves split the light like a grating.
                float path = saturate((at - 0.40) / 0.56) + 0.22 * dot(h, out_) * (i == 1 ? -1.0 : 1.0);
                tone = spectrum(mix(0.425, 0.640, saturate(path))) * 2.1 + 0.05;
            }
            sum += colours[i] * fan * reach * tone;
        }
        return sum * strength * cut * mix(0.10, 1.0, track);
    }

    static Skin look(int part, float3 p, thread float3 &n, constant S &s) {
        int finish_ = int(s.b.x + 0.5);
        bool light = finish_ == 2;
        if (part == 0) {
            if (light) {
                // Brushed aluminium, the streaks run from left to right.
                float brush = noise(float3(p.x * 5.0, p.y * 260.0, p.z * 260.0)) - 0.5;
                n = normalize(n + float3(0, 0, 1) * brush * 0.045);
                return skin(float3(0.56, 0.57, 0.59) * (1 + brush * 0.12), 1, 0.34, 0);
            }
            float grain = noise(p * 210.0) - 0.5;
            n = normalize(n + 0.030 * float3(grain, noise(p * 230.0 + 5.0) - 0.5, noise(p * 220.0 + 9.0) - 0.5));
            Skin k = skin(float3(0.0060, 0.0060, 0.0070), 0, 0.38, 0);
            // Ticks for the volume, lit up to its level.
            if (s.b.w < 0.5 && n.y > 0.8) {
                float2 c = p.xz - s.g.xy;
                float r = length(c), ang = atan2(c.x, -c.y); // 0 straight back
                float share = (ang + 2.356) / 4.712;
                if (share > -0.03 && share < 1.03) {
                    float i = round(saturate(share) * 12.0) / 12.0;
                    float a = i * 4.712 - 2.356;
                    float2 at = float2(sin(a), -cos(a)) * (s.g.z + 0.042);
                    float dot_ = smoothstep(0.0095, 0.0060, length(c - at));
                    bool on = i <= s.a.z + 0.001 && s.a.z > 0.001;
                    k.base = mix(k.base, on ? s.spot.rgb : float3(0.07), dot_);
                    if (on) k.glow = s.spot.rgb * (dot_ * 1.5 + 0.10 * exp(-pow(length(c - at) / 0.020, 2.0)));
                }
            }
            return k;
        }
        if (part == 1) {
            Skin k = skin(light ? float3(0.78, 0.79, 0.81) : float3(0.40, 0.41, 0.43), 1, 0.20, 0);
            float2 c = p.xz - s.d.xy;
            float ang = atan2(c.y, c.x);
            // Dots for the strobe light: at the right speed they stand still.
            float i = fract(ang * 120.0 / 6.28318) - 0.5;
            float2 at = float2(i * 6.28318 * (s.d.z + 0.034) / 120.0, p.y - 0.034);
            float dot_ = smoothstep(0.0125, 0.0085, length(at * float2(1.0, 0.72)));
            if (n.y < 0.7) k.base = mix(k.base, float3(0.02), dot_), k.metal = mix(1.0, 0.0, dot_);
            return k;
        }
        if (part == 2) return skin(float3(0.0045), 0, 0.10, 0);
        if (part == 3) return skin(light ? float3(0.88, 0.89, 0.91) : float3(0.80, 0.81, 0.84), 1, 0.07, 0);
        if (part == 4) return light ? skin(float3(0.62, 0.63, 0.66), 1, 0.24, 0) : skin(float3(0.055, 0.056, 0.062), 0.6, 0.24, 0);
        if (part == 5) return skin(s.spot.rgb, 0, 0.16, 1);
        if (part == 6) {
            float2 c = p.xz - s.g.xy;
            Skin k = light ? skin(float3(0.80, 0.81, 0.83), 1, 0.20, 0) : skin(float3(0.10, 0.10, 0.11), 0.85, 0.22, 0);
            if (n.y > 0.6) {
                // Turned on a lathe.
                float r = length(c);
                float2 away = c / max(r, 1e-4);
                float ring = noise(float3(r * 700.0, 2.0, 0)) - 0.5;
                n = normalize(n + float3(away.x, 0, away.y) * ring * 0.10);
                float a = -2.356 + 4.712 * saturate(s.a.z);
                float2 to = float2(sin(a), -cos(a));
                float2 q = float2(dot(c, float2(-to.y, to.x)), dot(c, to));
                q.y -= clamp(q.y, s.g.z * 0.42, s.g.z * 0.80);
                float mark = smoothstep(0.0085, 0.0055, length(q));
                k.base = mix(k.base, light ? float3(0.03) : float3(0.95), mark);
                k.metal = mix(k.metal, 0.0, mark);
                if (!light) k.glow = float3(0.55) * mark;
            }
            return k;
        }
        if (part == 7) return light ? skin(float3(0.80, 0.81, 0.83), 0.9, 0.30, 0) : skin(float3(0.020, 0.020, 0.023), 0, 0.34, 0);
        if (part == 8) return skin(float3(0.003, 0.003, 0.004), 0, 0.04, 0);
        return skin(float3(0.012), 0, 0.5, 0);
    }

    static float2 march(float3 o, float3 d, float t, float far_, int steps, constant S &s, thread float &near) {
        near = 1e5;
        for (int i = 0; i < steps; i++) {
            float2 m = map(o + d * t, s);
            if (m.x < 0.0006) return float2(t, m.y);
            near = min(near, m.x);
            t += m.x * 0.94;
            if (t > far_) break;
        }
        return float2(-1, 0);
    }

    static float4 deckSample(float2 point, constant S &s, thread float &edge) {
        Ray ray = rayAt(point, s);
        float3 key = normalize(s.key.xyz);
        // Into the slab the model lives in.
        float top = (0.24 - ray.o.y) / ray.d.y;
        bool console = s.b.y > 0.5;
        float floor_ = console ? -s.f.w : 0.0;
        float bottom = (floor_ - 0.01 - ray.o.y) / ray.d.y;
        float near;
        float2 m = march(ray.o, ray.d, max(top, 0.0), bottom, 110, s, near);
        edge = near;
        if (m.x < 0) {
            // The shadow on the desk.
            float3 g = ray.o + ray.d * ((floor_ + 0.0015 - ray.o.y) / ray.d.y);
            float lit = shadow(g, key, s, 0.42);
            float gap = map(g, s).x;
            float ao = exp(-gap * 15.0) * 0.45;
            lit = mix(lit, 1.0, smoothstep(0.05, 0.24, gap));
            float a = saturate(1 - (1 - ao) * (1 - (1 - lit) * (console ? 0.52 : 0.46)));
            float2 border = saturate(min(point, s.view.xy - point) / 14.0);
            border = border * border * (3 - 2 * border);
            return float4(0, 0, 0, a * border.x * border.y);
        }
        float3 p = ray.o + ray.d * m.x, n = slope(p, s), v = -ray.d;
        int part = int(m.y + 0.5);
        float lit = shadow(p + n * 0.003, key, s, 0.16), ao = occlusion(p, n, s);
        float3 geo = n;
        Skin k = look(part, p, n, s);
        edge = dot(geo, v) < 0.45 ? 0 : 1;

        // What it mirrors: its neighbours close by, the studio behind.
        float3 r = reflect(-v, n);
        float3 mirror = room(r, k.rough);
        if (k.rough < 0.32 && part != 7) {
            float unused;
            float2 again = march(p + geo * 0.004, r, 0.004, 0.9, 40, s, unused);
            if (again.x > 0) {
                float3 q = p + geo * 0.004 + r * again.x, qn = slope(q, s);
                float3 plain = qn;
                Skin other = look(int(again.y + 0.5), q, plain, s);
                float3 seen = other.base * (ambient(qn) * 0.7 + saturate(dot(qn, key)) * s.key.w * 0.8) + other.glow
                    + room(reflect(r, qn), other.rough + 0.1) * mix(float3(0.05), other.base, other.metal);
                mirror = mix(seen, mirror, saturate(again.x * 0.8 + k.rough));
            }
        }
        if (part == 2) {
            float2 c = p.xz - s.d.xy;
            float at = length(c);
            bool label = at < s.d.w, whole = s.b.z > 0.5;
            float strength = s.key.w * mix(0.22, 1.0, lit) * mix(0.5, 1.0, ao);
            float3 shine = grooves(p, v, key, s, strength * (whole ? 0.16 : 0.34));
            float f = pow(1 - saturate(dot(n, v)), 5.0);
            // The lip and the lacquer.
            float3 gloss = mirror * (0.036 + 0.9 * f) * mix(0.4, 1.0, ao);
            if (label || whole) {
                // A window for the turning picture: only the light on it is drawn.
                float level_ = saturate((0.34 * ao + 0.72 * lit * saturate(dot(n, key))) * 1.05);
                float3 sheen = label ? room(r, 0.45) * 0.020 * ao : shine + gloss * 0.8;
                // The label is glued into a shallow bed.
                float rim = smoothstep(s.d.w, s.d.w - 0.012, at);
                if (!whole) level_ *= mix(0.45, 1.0, rim);
                return float4(finish(sheen) * 0.9, 1 - pow(max(level_, 0.0), 1 / 2.2));
            }
            float3 c3 = k.base * ambient(n) + gloss + shine;
            // A little of the turning picture comes through: streaks, so one sees it spin.
            return float4(finish(c3), 0.86);
        }
        if (part == 0 && int(s.b.x + 0.5) == 1) {
            // Prism: the edges of the case split the light.
            float outer = max(smoothstep(0.90, 0.96, abs(p.x)), max(smoothstep(0.05, 0.02, p.z + s.f.x), smoothstep(-0.02, -0.05, p.y + s.f.z * sin(s.lens.w))));
            float turn_ = 1 - saturate(max(geo.y, dot(geo, eyeOf(s))));
            mirror *= mix(float3(1), film(p.x * 0.55 + p.z * 0.35 + turn_ * 0.9) * 2.4, smoothstep(0.004, 0.10, turn_) * outer);
            mirror += film(p.x * 0.55 + p.z * 0.35 + turn_ * 0.9) * smoothstep(0.01, 0.25, turn_) * 1.3 * outer;
        }
        float3 c = paint(k, n, v, mirror, key, s.key.w, lit, ao);
        if (part == 0 && s.b.x < 1.5) {
            // The softbox lies on the matte case as a wide, soft gleam.
            float gleam = exp(-dot(p.xz - float2(-0.95, -1.05), p.xz - float2(-0.95, -1.05)) * 0.42);
            c += float3(0.95, 0.97, 1.0) * gleam * 0.040 * saturate(n.y * 1.2) * mix(0.35, 1.0, lit) * ao;
        }
        return float4(finish(c), 1);
    }

    fragment float4 deckFragment(V in [[stage_in]], constant S &s [[buffer(0)]]) {
        float edge;
        float4 c = 0;
        // `view.w` rays: few while something moves, eight once it is still.
        int rays = int(s.view.w);
        for (int i = 0; i < rays; i++) c += deckSample(in.point + spread[i] / s.view.z, s, edge);
        return c / float(rays);
    }
    """
}
