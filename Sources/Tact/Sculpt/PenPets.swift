/// The pets themselves: small, round, with large heads, like figures of soft clay.
extension StageShader {
    static let pets = """

    // MARK: Pets

    struct A {
        float4 at;      // x, height, z, heading (0 looks at you)
        float4 pose;    // kind, step, stride, sitting
        float4 head;    // turn, nod, eyes shut, asleep
        float4 more;    // tail, size, squash, opacity
        float4 fur, belly, accent, eye;
        float4 box;     // where on screen it can be, in points
    };

    // Parts: 0 body, 1 head, 2 nose or beak, 3 eye, 4 collar and other accents, 5 inner ear, 6 light, 7 dark, 8 belly colour
    static float2 petBody(float3 p, constant A &a) {
        int kind = int(a.pose.x + 0.5);
        float sit = a.pose.w, sleep = a.head.w, step_ = a.pose.y, go = a.pose.z;
        float2 best = float2(1e4, 0);
        float breath = 0.010 * sin(a.more.x * 0.55);

        if (kind == 3) {
            // Chick: a ball on two thin legs.
            float bob = 0.018 * go * abs(sin(step_));
            float low = mix(0.0, 0.085, max(sleep, sit));
            float3 b = p - float3(0, 0.245 + bob - low, 0);
            b = lean3(b, 0.13 * go * sin(step_));
            float d = egg(b, float3(0.175 + breath, 0.165, 0.185));
            float3 h = b - float3(0, mix(0.200, 0.150, sleep), mix(0.055, 0.085, sleep));
            h = yaw3(h, a.head.x); h = nod3(h, a.head.y - 0.30 * sleep);
            d = smin(d, length(h) - 0.128, 0.05);
            d = smin(d, stick(b, float3(0, 0.02, -0.13), float3(0, 0.085, -0.215), 0.030), 0.05);
            // A tuft.
            d = smin(d, stick(h, float3(0, 0.11, 0.0), float3(0.015, 0.165, -0.020), 0.012), 0.02);
            best = float2(d, 0);
            float flap = 0.35 * go + 0.10 * sin(a.more.x) * go;
            float3 w = float3(abs(b.x), b.y, b.z) - float3(0.165, 0.005, -0.015);
            w = lean3(w, -0.25 - flap);
            best = pick(best, float2(egg(w, float3(0.030, 0.078, 0.098)), 1));
            float3 k = h - float3(0, -0.020, 0.128);
            best = pick(best, float2((egg(k, float3(0.036, 0.022, 0.046))), 4));
            float3 e = float3(abs(h.x), h.y, h.z) - float3(0.062, 0.022, 0.104);
            e.y *= mix(1.0, 5.0, a.head.z);
            best = pick(best, float2((length(e) - 0.0195) * mix(1.0, 0.25, a.head.z), 3));
            if (sleep < 0.5 && sit < 0.5) {
                for (int i = 0; i < 2; i++) {
                    float side = i == 0 ? -1.0 : 1.0, ph = step_ + (i == 0 ? 0.0 : 3.14159);
                    float3 foot = float3(side * 0.065, 0.012 + 0.045 * go * max(cos(ph), 0.0), 0.015 + 0.070 * go * sin(ph));
                    float leg = stick(p, float3(side * 0.060, 0.13, 0), foot, 0.0125);
                    leg = smin(leg, stick(p, foot, foot + float3(side * 0.020, 0, 0.050), 0.012), 0.015);
                    leg = smin(leg, stick(p, foot, foot + float3(-side * 0.022, 0, 0.046), 0.012), 0.015);
                    best = pick(best, float2(leg, 4));
                }
            }
            return best;
        }
        if (kind == 4) {
            // Claude: a soft block with short legs, and a light on its head.
            float bob = 0.020 * go * abs(sin(step_)) + 0.006 * sin(a.more.x * 0.5);
            float low = mix(0.0, 0.10, max(sleep, sit * 0.7));
            float3 b = p - float3(0, 0.300 + bob - low, 0);
            b = lean3(b, 0.06 * go * sin(step_));
            float3 h = yaw3(b, a.head.x * 0.45);
            h = nod3(h, a.head.y * 0.5);
            float d = slab3(h, float3(0.225, 0.158, 0.150), 0.062);
            best = float2(d, 0);
            // Arms.
            float3 w = float3(abs(h.x), h.y, h.z) - float3(0.245, -0.015 + 0.02 * go * sin(step_) * sign(h.x), 0.0);
            best = pick(best, float2(slab3(w, float3(0.044, 0.044, 0.050), 0.024), 0));
            float3 e = float3(abs(h.x), h.y, h.z) - float3(0.092, 0.022, 0.146);
            float tall = mix(0.046, 0.007, max(a.head.z, sleep));
            best = pick(best, float2(slab3(e, float3(0.021, tall, 0.012), 0.006), 7));
            best = pick(best, float2(stick(h, float3(0, 0.15, 0), float3(0, 0.215, 0), 0.0085), 7));
            best = pick(best, float2(length(h - float3(0, 0.236, 0)) - 0.024, 6));
            for (int i = 0; i < 2; i++) {
                float ph = step_ + (i == 0 ? 0.0 : 3.14159);
                float3 q = float3(abs(p.x), p.y, p.z);
                float x = i == 0 ? 0.072 : 0.160;
                float swing = go * sin(ph * (p.x > 0 ? 1.0 : 1.0) + (p.x > 0 ? 3.14159 : 0.0));
                float3 leg = q - float3(x, 0.085 + 0.030 * max(swing, 0.0), 0.035 * swing);
                best = pick(best, float2(slab3(leg, float3(0.030, 0.092, 0.034), 0.014), 0));
            }
            return best;
        }

        // Dog, cat, bunny: four legs, a round body, a head as large as the body.
        bool dog = kind == 1, cat = kind == 0, bunny = kind == 2;
        float hopping = bunny ? go : 0.0;
        float bob = bunny ? 0.10 * go * max(sin(step_), 0.0) : 0.014 * go * abs(sin(step_));
        float hip = mix(mix(0.205, 0.135, sit), 0.105, sleep) + bob;
        float chest = mix(mix(0.215, 0.255, sit), 0.105, sleep) + bob * (bunny ? 1.15 : 1.0);
        float3 rear = float3(0, hip, mix(-0.125, -0.085, sit)), fore = float3(0, chest, mix(0.095, 0.050, sit));
        float girth = bunny ? 0.132 : cat ? 0.112 : 0.122;
        float3 bp = p;
        float d;
        {
            float3 pa = bp - rear, ba = fore - rear;
            float h = saturate(dot(pa, ba) / dot(ba, ba));
            // Pear-shaped when it sits.
            float r = mix(girth * (1.0 + 0.16 * sit + (bunny ? 0.14 : 0.0)), girth * 0.96, h) + breath * (1 - go);
            d = length(pa - ba * h) - r;
        }
        // Legs.
        if (sleep < 0.95) {
            float wide = bunny ? 0.070 : 0.074;
            for (int i = 0; i < 2; i++) {
                bool front = i == 0;
                float sideSign = p.x > 0 ? 1.0 : -1.0;
                float ph = step_ + (front ? 0.0 : 3.14159) + (sideSign > 0 ? 0.0 : 3.14159);
                if (bunny) ph = step_ + (front ? 0.6 : 0.0);
                float swing = go * sin(ph), up = go * max(cos(ph), 0.0);
                float3 q = float3(abs(p.x), p.y, p.z);
                float3 hipAt = float3(wide, (front ? chest : hip) - 0.03, front ? fore.z + 0.025 : rear.z - 0.005);
                float3 foot = float3(wide + 0.006, 0.034 + 0.050 * up + (bunny ? bob * 0.8 : 0.0), hipAt.z + 0.085 * swing + (front ? 0.012 : 0.0));
                if (!front) { foot.z += 0.12 * sit; foot.x += 0.040 * sit; hipAt.z += 0.03 * sit; hipAt.x += 0.02 * sit; }
                foot.y = mix(foot.y, 0.045, sleep); foot.z = mix(foot.z, hipAt.z + 0.05, sleep);
                float leg = stick(q, hipAt, foot, 0.040);
                leg = smin(leg, egg(q - foot - float3(0, -0.004, 0.016), float3(0.045, 0.034, 0.055)), 0.03);
                d = smin(d, leg, 0.045);
            }
        }
        best = float2(d, 0);
        // Tail.
        float wag = a.more.x;
        if (dog) {
            float w = sin(wag) * 0.55;
            float3 base = rear + float3(0, 0.055, -0.105);
            float3 tip = base + float3(w * 0.13, mix(0.150, 0.02, sleep), -0.075 - 0.05 * sleep);
            best.x = smin(best.x, stick(p, base, tip, 0.030), 0.045);
        } else if (cat) {
            float w = sin(wag * 0.5) * 0.5;
            float3 t0 = rear + float3(0, 0.03, -0.10);
            float3 t1 = mix(t0 + float3(0.03 * w, 0.06, -0.12), float3(0.16, 0.040, -0.17), max(sit * 0.8, sleep));
            float3 t2 = mix(t1 + float3(0.06 * w, 0.17, -0.03), float3(0.22, 0.040, 0.03), max(sit * 0.8, sleep));
            float3 t3 = mix(t2 + float3(0.09 * w, 0.07, 0.05), float3(0.13, 0.042, 0.17), max(sit * 0.8, sleep));
            float t = min(stick(p, t0, t1, 0.025), min(stick(p, t1, t2, 0.024), stick(p, t2, t3, 0.022)));
            best.x = smin(best.x, t, 0.035);
        } else {
            best = pick(best, float2(length(p - rear - float3(0, 0.03, -0.150)) - 0.058, 8));
        }
        // Collar.
        float3 neck = mix(fore + float3(0, 0.10, 0.035), float3(0, 0.12, 0.15), sleep);
        if (dog) {
            float3 q = nod3(p - neck, 0.45);
            best = pick(best, float2(length(float2(length(q.xz) - 0.098, q.y)) - 0.019, 4));
            best = pick(best, float2(length(q - float3(0, -0.030, 0.112)) - 0.022, 9));
        }
        // Head.
        float3 at = mix(fore + float3(0, bunny ? 0.200 : 0.205, 0.075), float3(0.0, 0.150, 0.215), sleep);
        at.y += 0.008 * go * sin(step_ * 2.0 + 0.8);
        float3 h = p - at;
        h = yaw3(h, a.head.x + 0.5 * sleep);
        h = nod3(h, a.head.y + 0.10 * sleep);
        h = lean3(h, 0.22 * sleep);
        float skull = egg(h, bunny ? float3(0.150, 0.142, 0.148) : float3(0.172, 0.152, 0.152));
        float3 q = float3(abs(h.x), h.y, h.z);
        if (dog) {
            skull = smin(skull, egg(h - float3(0, -0.048, 0.125), float3(0.078, 0.058, 0.082)), 0.05);
            // Hanging ears.
            float3 e = q - float3(0.158, 0.020, -0.005);
            e = lean3(e, 0.28 + 0.12 * go * sin(step_ * 2.0));
            float ear = egg(e - float3(0, -0.045, 0), float3(0.034, 0.105, 0.066));
            best = pick(best, float2(ear, 10));
            best = pick(best, float2(egg(h - float3(0, -0.012, 0.202), float3(0.030, 0.022, 0.020)), 2));
        } else if (cat) {
            skull = smin(skull, egg(q - float3(0.028, -0.050, 0.128), float3(0.042, 0.034, 0.038)), 0.03);
            // Pointed ears: cones with a round tip, hollow in front.
            float3 e = q - float3(0.098, 0.118, -0.005);
            e = lean3(e, 0.20);
            float cone = max(length(float2(e.x, e.z * 1.5)) - 0.070 * saturate(1 - (e.y + 0.03) / 0.165), max(-0.03 - e.y, e.y - 0.125));
            skull = smin(skull, cone * 0.75 - 0.010, 0.02);
            best = pick(best, float2(egg(e - float3(0, 0.022, 0.028), float3(0.026, 0.050, 0.016)), 5));
            best = pick(best, float2(egg(h - float3(0, -0.026, 0.158), float3(0.017, 0.012, 0.012)), 2));
        } else {
            skull = smin(skull, egg(q - float3(0.034, -0.052, 0.108), float3(0.050, 0.040, 0.044)), 0.03);
            // Long ears, laid back in sleep and in a leap.
            float3 e = q - float3(0.062, 0.115, -0.020);
            e = nod3(e, 0.18 + 0.75 * sleep + 0.45 * hopping * max(sin(step_), 0.0));
            e = lean3(e, -0.16);
            float ear = egg(e - float3(0, 0.125, 0), float3(0.043, 0.150, 0.026));
            skull = smin(skull, ear, 0.025);
            best = pick(best, float2(egg(e - float3(0, 0.125, 0.017), float3(0.025, 0.112, 0.014)), 5));
            best = pick(best, float2(egg(h - float3(0, -0.024, 0.150), float3(0.016, 0.012, 0.012)), 2));
        }
        if (best.y == 0) { float joined = smin(best.x, skull, 0.03); best = float2(joined, skull < best.x ? 1.0 : 0.0); }
        else best = pick(best, float2(skull, 1));
        // Eyes, shut to a line when it blinks or sleeps.
        float shut = max(a.head.z, sleep);
        float3 eyeAt = dog ? float3(0.070, 0.024, 0.133) : cat ? float3(0.074, 0.012, 0.128) : float3(0.082, 0.014, 0.116);
        float size = cat ? 0.030 : 0.026;
        float3 e = q - eyeAt;
        float ball = egg(e, float3(size, mix(size * 1.12, 0.005, shut), size * 0.8));
        best = pick(best, float2(ball, 3));
        return best;
    }

    static float2 thing(float3 world_, constant A &a) {
        int kind = int(a.pose.x + 0.5);
        float k = a.more.y;
        float3 p = (world_ - a.at.xyz) / k;
        if (kind < 10) {
            // Squashed when it lands, stretched when it leaps.
            float q = a.more.z;
            p.y /= 1 - q; p.xz /= 1 + q * 0.5;
            p = yaw3(p, a.at.w);
            float2 d = petBody(p, a);
            return float2(d.x * k * (1 - abs(q)) * 0.9, d.y);
        }
        if (kind == 10) return float2((length(p) - 1) * k, 0);
        if (kind == 11) {
            // A heart.
            p = yaw3(p, a.at.w);
            float3 q = float3(abs(p.x), p.y, p.z);
            float d = smin(length(q - float3(0.36, 0.30, 0)) - 0.42, stick(q, float3(0.30, 0.18, 0), float3(0, -0.62, 0), 0.13), 0.30);
            d = max(d, abs(p.z) - 0.30) ;
            return float2(d * k * 0.8, 0);
        }
        // A letter z.
        p = yaw3(p, a.at.w);
        float d = stick(p, float3(-0.5, 0.6, 0), float3(0.5, 0.6, 0), 0.15);
        d = min(d, stick(p, float3(0.5, 0.6, 0), float3(-0.5, -0.6, 0), 0.15));
        d = min(d, stick(p, float3(-0.5, -0.6, 0), float3(0.5, -0.6, 0), 0.15));
        return float2(d * k, 0);
    }

    /// `shade`: how much sun the world leaves for its feet and for its head.
    struct P { float4 position [[position]]; float2 point; float2 shade [[flat]]; };

    vertex P petVertex(uint id [[vertex_id]], constant S &s [[buffer(0)]], constant A &a [[buffer(1)]]) {
        float2 corner = float2(id & 1, id >> 1);
        P out;
        float3 key = normalize(s.key.xyz);
        bool plain = a.pose.x > 10.5;
        out.shade = plain ? float2(1) : float2(worldShade(a.at.xyz + float3(0, 0.08, 0), key, s, 30), worldShade(a.at.xyz + float3(0, 0.55 * a.more.y, 0), key, s, 30));
        out.point = a.box.xy + corner * a.box.zw;
        float2 ndc = out.point / s.view.xy * 2 - 1;
        out.position = float4(ndc.x, -ndc.y, 0, 1);
        return out;
    }

    static float3 coat(int part, float3 local, float3 head, thread float &fuzz, thread float &gloss, thread float3 &glow, constant A &a) {
        int kind = int(a.pose.x + 0.5);
        float3 c = a.fur.rgb;
        fuzz = 1.0; gloss = 0; glow = 0;
        if (kind == 10) {
            // A ball in two colours, turning as it rolls.
            float3 r = lean3(nod3(local, a.head.y), a.head.x);
            float seg = fract(atan2(r.x, r.y) / 6.28318 * 3.0);
            c = abs(r.z) > 0.86 ? float3(0.96, 0.94, 0.90) : seg < 0.5 ? a.fur.rgb : float3(0.96, 0.94, 0.90);
            gloss = 0.7; fuzz = 0.2;
            return c;
        }
        if (kind > 10) { gloss = 0.5; glow = a.fur.rgb * 0.30; return c; }
        if (part == 2) { gloss = 0.8; fuzz = 0.1; return a.eye.w > 0.5 ? a.belly.rgb * float3(0.0) + float3(0.02) : float3(0.80, 0.30, 0.34); }
        if (part == 4) { gloss = 0.3; fuzz = 0.2; return a.accent.rgb; }
        if (part == 5) return float3(0.86, 0.42, 0.44);
        if (part == 6) { glow = a.accent.rgb * (1.1 + 0.6 * sin(a.more.x * 0.8)); return a.accent.rgb; }
        if (part == 7) { gloss = 0.6; fuzz = 0; return float3(0.018, 0.012, 0.010); }
        if (part == 8) return a.belly.rgb;
        if (part == 9) { gloss = 0.9; return float3(0.95, 0.66, 0.16); }
        if (part == 10) return a.fur.rgb * 0.62;
        if (kind == 4) { fuzz = 0.35; gloss = 0.10; return c; }
        if (kind == 3) return mix(c, a.belly.rgb, smoothstep(-0.02, -0.16, local.y - 0.26) * 0.7);
        if (part == 1) {
            // A light muzzle, for the dog a blaze up to the forehead as well.
            float muzzle = smoothstep(0.115, 0.080, length((head - float3(0, -0.062, 0.135)) * float3(1.0, 1.05, 0.9)));
            if (kind == 1) muzzle = max(muzzle, smoothstep(0.034, 0.020, abs(head.x) - 0.02 * saturate(head.y * 6.0)) * smoothstep(0.02, 0.08, head.z));
            c = mix(c, a.belly.rgb, muzzle);
            // Cheeks.
            float cheek = smoothstep(0.045, 0.012, length(float2(abs(head.x) - 0.112, head.y + 0.034))) * step(0.05, head.z);
            c = mix(c, float3(0.92, 0.36, 0.34), cheek * (a.fur.w > 0.5 ? 0.0 : 0.30));
        } else {
            float under = smoothstep(0.02, 0.14, local.z) * smoothstep(0.085, 0.045, abs(local.x)) * smoothstep(0.36, 0.28, local.y);
            float paws = smoothstep(0.062, 0.046, local.y);
            c = mix(c, a.belly.rgb, max(under, paws * (kind == 2 ? 0.0 : 0.85)));
        }
        return c;
    }

    static float3 headSpace(float3 p, constant A &a) {
        int kind = int(a.pose.x + 0.5);
        float sit = a.pose.w, sleep = a.head.w, step_ = a.pose.y, go = a.pose.z;
        bool bunny = kind == 2;
        float bob = bunny ? 0.10 * go * max(sin(step_), 0.0) * 1.15 : 0.014 * go * abs(sin(step_));
        float3 fore = float3(0, mix(mix(0.215, 0.255, sit), 0.105, sleep) + bob, mix(0.095, 0.050, sit));
        float3 at = mix(fore + float3(0, bunny ? 0.200 : 0.205, 0.075), float3(0.0, 0.150, 0.215), sleep);
        at.y += 0.008 * go * sin(step_ * 2.0 + 0.8);
        float3 h = yaw3(p - at, a.head.x + 0.5 * sleep);
        return lean3(nod3(h, a.head.y + 0.10 * sleep), 0.22 * sleep);
    }

    static float4 petSample(float2 point, constant S &s, constant A &a, float2 behind, float2 shade, thread float &rim) {
        int kind = int(a.pose.x + 0.5);
        Ray ray = rayAt(point, s);
        Air air_ = air(s);
        float k = a.more.y;
        // The ball around it.
        float3 mid = a.at.xyz + float3(0, kind < 10 ? 0.36 * k : 0.0, 0);
        float reach = kind < 10 ? 0.52 * k : 1.35 * k;
        float3 m = ray.o - mid;
        float b = dot(m, ray.d), c = dot(m, m) - reach * reach, disc = b * b - c;
        rim = 1;
        if (disc > 0) {
            float t = -b - sqrt(disc), end = min(-b + sqrt(disc), behind.x + 0.03);
            float near = 1e5;
            float2 d = 0;
            bool hit = false;
            for (int i = 0; i < 70; i++) {
                if (t > end) break;
                d = thing(ray.o + ray.d * t, a);
                near = min(near, d.x);
                if (d.x < 0.0007) { hit = true; break; }
                t += d.x * 0.92;
            }
            rim = near;
            if (hit) {
                float3 p = ray.o + ray.d * t, v = -ray.d;
                float2 e = float2(0.0020, -0.0020);
                float3 n = normalize(e.xyy * thing(p + e.xyy, a).x + e.yyx * thing(p + e.yyx, a).x
                                   + e.yxy * thing(p + e.yxy, a).x + e.xxx * thing(p + e.xxx, a).x);
                float lit = 1, w = 0.014;
                for (int i = 0; i < 16; i++) {
                    float g = thing(p + n * 0.006 + air_.key * w, a).x;
                    lit = min(lit, 0.5 + 0.5 * g / (0.16 * w));
                    if (lit < 0.0 || w > 0.6) break;
                    w += clamp(g, 0.016, 0.08);
                }
                lit = saturate(lit); lit = lit * lit * (3 - 2 * lit);
                if (kind <= 10) lit *= mix(shade.x, shade.y, saturate((p.y - a.at.y) / (0.6 * k)));
                float ao = 0;
                for (int i = 1; i <= 3; i++) { float r = 0.03 * float(i); ao += r - thing(p + n * r, a).x; }
                ao = saturate(1 - 2.4 * ao);
                // The lawn takes light from below.
                if (kind <= 10) ao *= mix(0.45, 1.0, smoothstep(0.0, 0.16, p.y - a.at.y + 0.02 + (kind == 10 ? k : 0.0)));
                float3 local = (p - a.at.xyz) / k;
                if (kind < 10) { local.y /= 1 - a.more.z; local.xz /= 1 + a.more.z * 0.5; }
                local = kind == 10 ? local : yaw3(local, a.at.w);
                int part = int(d.y + 0.5);
                float fuzz, gloss; float3 glow;
                float3 head = kind < 3 ? headSpace(local, a) : local;
                float3 col = coat(part, local, head, fuzz, gloss, glow, a);
                rim = dot(n, v) < 0.35 ? 0 : 1;
                float3 out_;
                if (part == 3 && kind < 10) {
                    // Eyes: dark and wet with a bright point; the cat's have a colour and a slit.
                    float3 iris = a.eye.rgb;
                    float shut = max(a.head.z, a.head.w);
                    if (kind == 0) {
                        float3 q = float3(abs(head.x), head.y, head.z) - float3(0.074, 0.012, 0.128);
                        iris = mix(iris, float3(0.01), smoothstep(0.0125, 0.0085, length(float2(q.x * 1.25, q.y * 0.62))));
                    }
                    if (shut > 0.6) iris = float3(0.02);
                    out_ = matte(iris, p, n, v, lit, max(ao, 0.7), 0, 0.8, air_);
                    float3 spark = normalize(float3(-0.42, 0.62, 0.70));
                    out_ += (1 - shut) * smoothstep(0.90, 0.955, dot(n, spark)) * float3(1.0) * mix(1.6, 0.9, s.a.x);
                } else out_ = matte(col, p, n, v, lit, ao, fuzz, gloss, air_) + glow;
                return float4(finishPen(out_), 1) * a.more.w;
            }
        }
        if (kind > 10 || behind.x > 1e3) return float4(0);
        // Its shadow on what lies behind.
        float3 g = ray.o + ray.d * behind.x;
        float3 to = mid - g;
        float along = dot(to, air_.key);
        float off = length(to - air_.key * along);
        float lit = 1;
        if (off < reach && along > -reach * 0.6) {
            float w = max(along - reach, 0.012);
            for (int i = 0; i < 26; i++) {
                float h = thing(g + air_.key * w, a).x;
                lit = min(lit, 0.5 + 0.5 * h / (0.10 * w + 0.006));
                if (lit < 0.0 || w > along + reach) break;
                w += clamp(h, 0.014, 0.10);
            }
            lit = saturate(lit); lit = lit * lit * (3 - 2 * lit);
        }
        // And the dimness under its belly.
        float2 flat = g.xz - a.at.xz;
        float foot = kind == 10 ? k * 1.0 : 0.21 * k;
        float under = exp(-max(length(flat) - foot * 0.5, 0.0) / (foot * 0.55)) * exp(-max(a.at.y - (kind == 10 ? k : 0.0), 0.0) * 6.0) * exp(-abs(g.y) * 14.0);
        // Where the scene's own shadow lies already it cannot get darker.
        float open_ = behind.y;
        float dark = 1 - (1 - (1 - lit) * open_ * mix(0.50, 0.34, s.a.x)) * (1 - 0.42 * under);
        return float4(0, 0, 0.012 * dark, dark * a.more.w);
    }

    fragment float4 petFragment(P in [[stage_in]], constant S &s [[buffer(0)]], constant A &a [[buffer(1)]],
                                texture2d<float> depth [[texture(0)]]) {
        float2 behind = depth.read(uint2(in.position.xy)).xy;
        float rim;
        float4 c = petSample(in.point, s, a, behind, in.shade, rim);
        float pixel = 1.0 / (s.lens.z * s.view.z);
        if (rim > pixel * 1.7) return c;
        float unused;
        c = 0;
        for (int i = 0; i < 8; i++) c += petSample(in.point + spread[i] / s.view.z, s, a, behind, in.shade, unused);
        return c * 0.125;
    }

    /// A firefly: a point of light with a halo, added to what is there.
    fragment float4 glowFragment(P in [[stage_in]], constant A &a [[buffer(1)]]) {
        float2 q = (in.point - a.box.xy) / a.box.zw * 2 - 1;
        float r = length(q);
        float c = (exp(-r * r * 26.0) * 1.1 + exp(-r * r * 4.5) * 0.30) * smoothstep(1.0, 0.7, r) * a.more.w;
        return float4(a.fur.rgb * c, 0);
    }
    """
}
