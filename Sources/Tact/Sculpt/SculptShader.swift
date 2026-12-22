/// The light and the materials of Tact's 3D models, in Metal's language.
///
/// Two kinds of bodies are drawn by casting a ray per pixel:
/// - **relief**: a figure (digits, an app's icon) blown up like a balloon. Its height over
///   the plane comes from a texture (`SculptField`).
/// - **form**: free shapes given by a distance function (drop, knot, orrery, weather).
///
/// Both stand in the same studio, so everything on the desktop shares one light.
enum SculptShader {
    static let source = common + bodies

    /// The studio and the materials, shared with the scenes (`SculptStage`).
    static let common = """
    #include <metal_stdlib>
    using namespace metal;

    struct U {
        float4 view;    // width, height in points; pixels per point; time
        float4 inst;    // centre x, y in points; points per unit; height factor
        float4 r0, r1, r2; // rows of the rotation (object to view)
        float4 light;   // direction to the key light; strength
        float4 tintA;   // linear colour; w: how much the picture counts
        float4 tintB;   // linear colour; w: gradient angle
        float4 mat;     // material, roughness, film, opacity
        float4 field;   // half extents in units; tallest height; margin
        float4 wall;    // wallpaper: uv = xy + point * zw (z <= 0: none)
        float4 span;    // the rectangle a gradient runs over, in points
        float4 extra;   // form, beat, value a, value b
    };

    struct V { float4 position [[position]]; float2 point; };

    /// Eight rays across a little more than one pixel.
    constant float2 spread[8] = { float2(0.08, -0.25), float2(-0.08, 0.25), float2(0.42, 0.08), float2(-0.25, -0.42),
                                  float2(-0.42, 0.42), float2(-0.58, -0.08), float2(0.25, 0.58), float2(0.58, -0.58) };

    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);

    // MARK: Studio

    static float box(float3 d, float3 to, float2 size, float soft) {
        float along = dot(d, to);
        if (along <= 0.02) return 0;
        float3 side = normalize(cross(float3(0.02, 1, 0.01), to));
        float3 up = cross(to, side);
        float2 q = abs(float2(dot(d, side), dot(d, up)) / along) - size;
        return (1 - smoothstep(-soft, soft, q.x)) * (1 - smoothstep(-soft, soft, q.y));
    }

    /// What a mirror would see: a dim room, a big softbox up at the key light, a long strip
    /// on the other side, a low rim. Roughness washes the edges of the lamps out.
    static float3 studio(float3 d, float rough, float3 key) {
        float soft = 0.05 + rough * 1.1;
        float up = d.y * 0.5 + 0.5;
        float3 room = mix(float3(0.10, 0.10, 0.115), float3(0.52, 0.54, 0.60), smoothstep(0.1, 1.0, up));
        // The horizon: a dark band that gives metal its contrast.
        float band = exp(-pow((d.y + 0.08) / (0.16 + rough * 0.5), 2.0));
        room *= 1 - 0.62 * band * (1 - rough * 0.7);
        room += float3(0.20, 0.17, 0.15) * smoothstep(-0.15, -0.9, d.y);
        float dim = 1 / (1 + rough * 2.2);
        float3 lamp = float3(1.0, 0.985, 0.96) * 5.2 * box(d, key, float2(0.55, 0.38), soft) * dim;
        float3 left = normalize(float3(-0.95, 0.12, 0.35));
        lamp += float3(0.80, 0.90, 1.0) * 2.3 * box(d, left, float2(0.16, 1.5), soft) * dim;
        float3 rim = normalize(float3(0.75, -0.42, -0.35));
        lamp += float3(1.0, 0.86, 0.80) * 2.0 * box(d, rim, float2(0.5, 0.35), soft) * dim;
        return room + lamp;
    }

    static float3 ambient(float3 n) {
        return mix(float3(0.24, 0.225, 0.23), float3(0.80, 0.82, 0.88), n.y * 0.5 + 0.5);
    }

    /// Interference in a thin skin: the colour turns with the angle and the thickness.
    static float3 film(float phase) {
        return 0.5 + 0.5 * cos(6.28318 * (phase + float3(0.0, 0.33, 0.67)));
    }

    /// The colours of mother-of-pearl, all close to white: rose, champagne, ice, lilac.
    static float3 lustre(float x) {
        const float3 c[4] = { float3(1.03, 0.86, 0.90), float3(1.03, 0.98, 0.92), float3(0.84, 0.97, 1.02), float3(0.92, 0.87, 1.06) };
        x = fract(x) * 4;
        int i = int(x);
        float f = x - float(i);
        return mix(c[i & 3], c[(i + 1) & 3], f * f * (3 - 2 * f));
    }

    static float hash(float3 p) {
        p = fract(p * 0.3183099 + float3(0.1, 0.17, 0.13));
        p *= 17.0;
        return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
    }

    static float noise(float3 x) {
        float3 i = floor(x), f = fract(x);
        f = f * f * (3 - 2 * f);
        return mix(mix(mix(hash(i), hash(i + float3(1,0,0)), f.x), mix(hash(i + float3(0,1,0)), hash(i + float3(1,1,0)), f.x), f.y),
                   mix(mix(hash(i + float3(0,0,1)), hash(i + float3(1,0,1)), f.x), mix(hash(i + float3(0,1,1)), hash(i + float3(1,1,1)), f.x), f.y), f.z);
    }

    /// Layers of nacre: noise folded over itself, so the skin has the flow of a shell.
    static float shell(float3 p) {
        float3 q = p + 0.9 * float3(noise(p * 1.3 + 4.1), noise(p * 1.3 + 9.7), noise(p * 1.3 + 1.3));
        return noise(q * 1.5) * 0.65 + noise(q * 3.4 + 7.0) * 0.35;
    }

    struct Hit {
        float3 n;       // normal, towards the viewer
        float3 v;       // to the viewer
        float3 p;       // on the body, in units: the skin's pattern sticks to it
        float3 base;    // linear colour
        float thick;    // way through the body, in units
        float ao;
        float shade;    // 1: the key light reaches it
        float2 point;   // on screen, in points
    };

    // Materials: 0 nacre, 1 porcelain, 2 metal, 3 glass, 4 jelly, 5 clay
    static float4 shadeBody(Hit h, thread const U &u, texture2d<float> wall) {
        int kind = int(u.mat.x + 0.5);
        float rough = u.mat.y;
        float3 key = normalize(u.light.xyz);
        float ndv = saturate(dot(h.n, h.v));
        float3 r = reflect(-h.v, h.n);
        float f = pow(1 - ndv, 5.0);
        float ndl = dot(h.n, key);
        float direct = saturate(ndl) * h.shade;
        float3 sun = float3(1.0, 0.975, 0.94) * u.light.w;
        float3 sky = ambient(h.n) * h.ao;
        float gloss = mix(0.55, 1.0, h.shade) * mix(0.45, 1.0, h.ao);
        float3 c;
        float a = 1;

        if (kind == 0) {
            float skin = shell(h.p * 1.15);
            float phase = 1.05 * ndv + 0.85 * skin + 0.10 * h.p.y;
            float3 play = film(phase);
            float lum = dot(h.base, float3(0.3, 0.6, 0.1));
            float dark = smoothstep(0.30, 0.03, lum);
            // The dark shell is polished harder.
            rough = mix(rough, rough * 0.45, dark);
            // On pearl the play of colour is a breath; dark shell glows in it like a
            // peacock's feather, strongest where the skin turns away.
            float3 pale = h.base * mix(float3(1), lustre(phase * 1.25), u.mat.z);
            float3 deep = mix(float3(0.005, 0.10, 0.15), float3(0.05, 0.035, 0.20), smoothstep(0.2, 0.7, skin));
            deep = mix(deep, float3(0.00, 0.20, 0.17), smoothstep(0.55, 0.85, skin) * 0.8);
            float3 glow = mix(float3(0.02, 0.30, 0.34), float3(0.42, 0.06, 0.30), smoothstep(0.15, 0.75, 1 - ndv));
            float3 body = mix(pale, h.base * 0.35 + (deep * 0.42 + glow * pow(1 - ndv, 1.5)) * u.mat.z, dark);
            float wrap = saturate((ndl + 0.35) / 1.35);
            c = body * (sky * mix(0.47, 0.34, dark) + sun * 0.49 * wrap * wrap * mix(0.5, 1.0, h.shade));
            float3 mirror = studio(r, rough, key) * gloss;
            float3 coat = mix(float3(1), 0.55 + 0.9 * play, u.mat.z);
            c += mirror * coat * (mix(0.050, 0.030, dark) + 0.70 * f + mix(0.10, 0.07, dark) * u.mat.z * (1 - ndv));
            // A second, sharp reflection: the lacquer over the nacre.
            c += studio(r, 0.05, key) * gloss * (0.022 + 0.25 * f);
        } else if (kind == 1) {
            float wrap = saturate((ndl + 0.2) / 1.2);
            c = h.base * (sky * 0.62 + sun * 0.72 * wrap * mix(0.4, 1.0, h.shade));
            c += studio(r, rough, key) * gloss * (0.05 + 0.80 * f);
        } else if (kind == 2) {
            float3 mirror = studio(r, rough, key);
            float3 metal = mix(h.base, float3(1), f);
            c = mirror * metal * gloss * 1.08 + h.base * direct * 0.10;
        } else if (kind == 3) {
            // The wallpaper through the body, bent by its curve and split a little into colours.
            float bend = h.thick * u.inst.z * 0.62;
            float2 push = -h.n.xy * bend;
            float3 back = float3(0.16, 0.18, 0.22);
            if (u.wall.z > 0) {
                float lod = rough * 7.0;
                float2 at = h.point + push;
                back.r = wall.sample(smooth, u.wall.xy + (h.point + push * 0.94) * u.wall.zw, level(lod)).r;
                back.g = wall.sample(smooth, u.wall.xy + at * u.wall.zw, level(lod)).g;
                back.b = wall.sample(smooth, u.wall.xy + (h.point + push * 1.06) * u.wall.zw, level(lod)).b;
                back = pow(back, 2.2);
            }
            float edge = pow(1 - ndv, 2.2);
            float3 tint = mix(float3(1), h.base, 0.30);
            c = back * tint * (1.10 - 0.55 * edge) + tint * (0.012 + 0.03 * saturate(h.n.y));
            // Light caught inside collects on the far side of the key light.
            float caustic = pow(saturate(dot(h.n, normalize(float3(-key.x, -key.y, 0.35)))), 5.0);
            c += (sun * tint * 0.20 + back * 0.9) * caustic;
            c += studio(r, rough * 0.4, key) * (0.022 + 0.85 * f);
            c += film(ndv * 1.4 + 0.2) * edge * 0.10 * u.mat.z;
        } else if (kind == 4) {
            float3 through = exp(-(1.02 - h.base) * h.thick * 5.0);
            float inner = pow(saturate(dot(h.n, normalize(float3(-key.x, -key.y, 0.45)))), 2.0);
            float wrap = saturate((ndl + 0.6) / 1.6);
            c = h.base * through * (0.18 + 0.50 * sky + sun * 0.40 * wrap) + h.base * inner * 0.85;
            c += studio(r, rough * 0.5, key) * gloss * (0.075 + 0.85 * f);
        } else {
            float wrap = saturate((ndl + 0.35) / 1.35);
            float grain = noise(h.p * 46.0) * 0.6 + noise(h.p * 91.0) * 0.4;
            c = h.base * (sky * 0.50 + sun * 0.68 * wrap * mix(0.45, 1.0, h.shade)) * (0.92 + 0.16 * grain);
            c += h.base * pow(1 - ndv, 3.0) * 0.28 * ambient(h.n);
        }
        return float4(c, a);
    }

    static float3 finish(float3 c) {
        // A soft shoulder, so lamps bloom into white instead of clipping.
        c = max(c, 0.0);
        c = c * (1.0 + c * 0.22) / (1.0 + c * 0.42);
        return pow(saturate(c), 1.0 / 2.2);
    }

    static float3 tint(constant U &u, float2 point) {
        float2 size = max(u.span.zw - u.span.xy, 1.0);
        float2 k = (point - u.span.xy) / size - 0.5;
        float along = saturate(dot(k, float2(cos(u.tintB.w), sin(u.tintB.w))) + 0.5);
        along = along * along * (3 - 2 * along);
        return mix(u.tintA.rgb, u.tintB.rgb, along);
    }

    """

    private static let bodies = """

    // MARK: Relief

    vertex V reliefVertex(uint id [[vertex_id]], constant U &u [[buffer(0)]]) {
        float2 corner = float2(id & 1, id >> 1) * 2 - 1;
        // Room for the tilt and the shadow.
        float2 half_ = u.field.xy + u.field.w;
        V out;
        out.point = u.inst.xy + corner * half_ * u.inst.z;
        float2 ndc = out.point / u.view.xy * 2 - 1;
        out.position = float4(ndc.x, -ndc.y, 0, 1);
        return out;
    }

    static float2 fieldUV(float2 p, constant U &u) {
        return float2(p.x, -p.y) / (u.field.xy * 2) + 0.5;
    }

    /// Smooth (B-spline) lookup, so the curve of the body has no facets.
    static float4 bicubic(texture2d<float> t, float2 uv) {
        float2 size = float2(t.get_width(), t.get_height());
        float2 st = uv * size - 0.5;
        float2 i = floor(st), f = st - i;
        float2 w0 = (1 - f) * (1 - f) * (1 - f) / 6, w1 = (4 - 6 * f * f + 3 * f * f * f) / 6;
        float2 w2 = (1 + 3 * f + 3 * f * f - 3 * f * f * f) / 6, w3 = f * f * f / 6;
        float2 g0 = w0 + w1, g1 = w2 + w3;
        float2 h0 = (i - 0.5 + w1 / g0 + 0.0) / size, h1 = (i + 1.5 + w3 / g1) / size;
        return g0.y * (g0.x * t.sample(smooth, float2(h0.x, h0.y), level(0)) + g1.x * t.sample(smooth, float2(h1.x, h0.y), level(0)))
             + g1.y * (g0.x * t.sample(smooth, float2(h0.x, h1.y), level(0)) + g1.x * t.sample(smooth, float2(h1.x, h1.y), level(0)));
    }

    static float2 look(texture2d<float> t, float2 p, constant U &u) {
        // x: height, y: signed distance to the outline
        float2 s = t.sample(smooth, fieldUV(p, u), level(0)).xy;
        return float2(sqrt(max(s.x, 0.0) * 2) * u.inst.w, s.y);
    }

    static float4 reliefSample(float2 point, constant U &u, texture2d<float> field, texture2d<float> art,
                               texture2d<float> wall, thread float &near) {
        near = 1e5;
        float2 q = (point - u.inst.xy) / u.inst.z;
        q.y = -q.y;
        // A gentle perspective around the middle of the picture.
        float2 off = (point - u.view.xy * 0.5) / max(u.view.x, u.view.y);
        float3 dirV = normalize(float3(off.x, -off.y, -2.6));
        float3x3 R = float3x3(u.r0.xyz, u.r1.xyz, u.r2.xyz); // columns are the rows: this is the inverse
        float3 dir = R * dirV;
        float top = u.field.z * u.inst.w + 0.01;
        float3 o = R * float3(q, 0);
        // Into the slab the body lives in.
        if (abs(dir.z) < 1e-4) return float4(0);
        float t0 = (top - o.z) / dir.z, t1 = (-top - o.z) / dir.z;
        if (t0 > t1) { float k = t0; t0 = t1; t1 = k; }
        float t = t0, last = t0;
        bool hit = false;
        for (int i = 0; i < 72; i++) {
            float3 p = o + dir * t;
            float2 s = look(field, p.xy, u);
            float gap = abs(p.z) - s.x;
            if (s.x > 0.0005 && gap < 0.0008) { hit = true; break; }
            near = min(near, s.y > 0 ? length(float2(s.y, p.z)) : gap);
            last = t;
            float step_ = s.y > 0.004 ? length(float2(s.y, p.z)) * 0.85 : max(gap * 0.42, 0.0025);
            t += max(step_, 0.0025);
            if (t > t1) break;
        }
        if (!hit) return float4(0);
        for (int i = 0; i < 7; i++) {
            float mid = (last + t) * 0.5;
            float3 p = o + dir * mid;
            if (abs(p.z) < look(field, p.xy, u).x) t = mid; else last = mid;
        }
        float3 p = o + dir * t;
        float2 e = 1.0 / (u.field.xy * 2) / 1.0;
        float2 texel = 1.35 / float2(field.get_width(), field.get_height());
        float2 uv = fieldUV(p.xy, u);
        float4 c0 = bicubic(field, uv);
        float gx = (bicubic(field, uv + float2(texel.x, 0)).x - bicubic(field, uv - float2(texel.x, 0)).x) * e.x / (2 * texel.x);
        float gy = -(bicubic(field, uv + float2(0, texel.y)).x - bicubic(field, uv - float2(0, texel.y)).x) * e.y / (2 * texel.y);
        // h = k sqrt(2u): the normal stays finite at the outline, where the body turns away.
        float k = u.inst.w;
        float side = p.z >= 0 ? 1.0 : -1.0;
        float3 n = normalize(float3(-gx * k, -gy * k, side * sqrt(max(c0.x, 0.0) * 2) + 1e-4));
        float3x3 toView = transpose(R);

        Hit h;
        h.n = normalize(toView * n);
        h.v = -dirV;
        if (dot(h.n, h.v) < 0) h.n = normalize(h.n - h.v * dot(h.n, h.v) * 1.02);
        h.p = p;
        h.thick = 2 * abs(p.z);
        h.ao = 1;
        h.shade = 1;
        h.point = point;
        h.base = tint(u, point);
        if (u.tintA.w > 0) {
            float4 s = art.sample(smooth, uv, level(0));
            float3 painted = pow(saturate(s.rgb / max(s.a, 0.001)), 2.2);
            h.base = mix(h.base, painted, u.tintA.w * smoothstep(0.0, 0.5, s.a));
            // Where the relief meets the tile, less light gets in.
            float here = sqrt(max(c0.x, 0.0) * 2) * k;
            h.ao = saturate(1.0 - 3.2 * max(c0.z * k - here, 0.0) / max(u.field.z * k, 0.05));
            h.ao = mix(1.0, h.ao, smoothstep(0.0, 0.12, -c0.y));
            float3 key = normalize(R * normalize(u.light.xyz));
            float lit = 1;
            for (int i = 1; i <= 14; i++) {
                float3 s_ = p + key * (0.018 * float(i) + 0.008);
                if (s_.z > top) break;
                float over = look(field, s_.xy, u).x - s_.z;
                lit = min(lit, 1.0 - saturate(over * 26.0 / float(i)));
            }
            h.shade = lit;
        }
        // Near the silhouette of a tube the distance to it grows with the square of the angle.
        float turn_ = dot(h.n, h.v);
        near = min(max(-c0.y, 0.0), turn_ * turn_ * top * 0.4);
        U own = u;
        float4 c = shadeBody(h, own, wall);
        float a = u.mat.w * c.a;
        return float4(finish(c.rgb) * a, a);
    }

    fragment float4 reliefFragment(V in [[stage_in]], constant U &u [[buffer(0)]],
                                   texture2d<float> field [[texture(0)]], texture2d<float> art [[texture(1)]],
                                   texture2d<float> wall [[texture(2)]]) {
        float near;
        float4 c = reliefSample(in.point, u, field, art, wall, near);
        // Only the rim gets more rays: that is where the steps would show.
        float pixel = 1.0 / (u.inst.z * u.view.z);
        if (near > pixel * 1.6) return c;
        float unused;
        c = 0;
        for (int i = 0; i < 8; i++) c += reliefSample(in.point + spread[i] / u.view.z, u, field, art, wall, unused);
        return c * 0.125;
    }

    /// The soft shadow a relief throws on the wallpaper.
    fragment float4 shadowFragment(V in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> field [[texture(0)]]) {
        float2 q = (in.point - u.inst.xy) / u.inst.z;
        q.y = -q.y;
        float3 key = normalize(u.light.xyz);
        q += key.xy * 0.075;
        // A body turned aside throws a narrower shadow, down to its own thickness.
        float2 facing = float2(u.r0.x, u.r1.y);
        q /= select(float2(1.0), float2(-1.0), facing < 0.0) * max(abs(facing), 0.24);
        float d = field.sample(smooth, fieldUV(q, u), level(0)).y;
        float2 out_ = max(abs(q) - u.field.xy, 0.0);
        d = max(d, 0.0) + length(out_);
        float a = exp(-d * d * 260.0) * 0.30 + exp(-d * 16.0) * 0.12;
        float2 edge = saturate((u.field.xy + u.field.w - abs(q)) / 0.12);
        float2 border = saturate(min(in.point, u.view.xy - in.point) / (0.05 * min(u.view.x, u.view.y)));
        return float4(0, 0, 0, a * edge.x * edge.y * border.x * border.y * u.extra.w * u.mat.w);
    }

    // MARK: Forms

    static float blend(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * h * k / 6.0;
    }

    static float ring(float3 p, float R_, float r) { return length(float2(length(p.xy) - R_, p.z)) - r; }

    static float3 turnX(float3 p, float a) { float c = cos(a), s = sin(a); return float3(p.x, c * p.y - s * p.z, s * p.y + c * p.z); }
    static float3 turnY(float3 p, float a) { float c = cos(a), s = sin(a); return float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z); }
    static float3 turnZ(float3 p, float a) { float c = cos(a), s = sin(a); return float3(c * p.x - s * p.y, s * p.x + c * p.y, p.z); }

    static float cloud(float3 p) {
        float d = length(p - float3(-0.40, -0.10, 0.0)) - 0.27;
        d = blend(d, length(p - float3(-0.08, 0.10, 0.02)) - 0.37, 0.14);
        d = blend(d, length(p - float3(0.31, -0.03, 0.0)) - 0.30, 0.14);
        d = blend(d, length(p - float3(0.08, -0.14, 0.14)) - 0.25, 0.14);
        float3 q = p - float3(-0.03, -0.24, 0.0);
        q.x -= clamp(q.x, -0.40, 0.42);
        d = blend(d, length(q) - 0.145, 0.12);
        return d;
    }

    static float bolt(float3 p) {
        // The outline of a bolt, thickened and rounded.
        const float2 v[6] = { float2(0.05, 0.25), float2(-0.13, -0.03), float2(-0.01, -0.03), float2(-0.06, -0.26), float2(0.13, 0.05), float2(0.01, 0.05) };
        float2 q = p.xy;
        float d = dot(q - v[0], q - v[0]), s = 1;
        for (int i = 0, j = 5; i < 6; j = i, i++) {
            float2 e = v[j] - v[i], w = q - v[i];
            float2 b = w - e * saturate(dot(w, e) / dot(e, e));
            d = min(d, dot(b, b));
            bool3 k = bool3(q.y >= v[i].y, q.y < v[j].y, e.x * w.y > e.y * w.x);
            if (all(k) || all(!k)) s = -s;
        }
        float flat = s * sqrt(d);
        float2 w = float2(flat, abs(p.z) - 0.03);
        return min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - 0.035;
    }

    /// Distance and part number: parts can have their own colour.
    static float2 form(float3 p, constant U &u) {
        int kind = int(u.extra.x + 0.5);
        float t = u.view.w, beat = u.extra.y;
        if (kind == 0) {
            // Drop: three bodies of one liquid, circling and never quite parting.
            float d = length(p) - (0.58 + 0.05 * beat);
            for (int i = 0; i < 4; i++) {
                float a = t * (0.42 + 0.07 * float(i)) + float(i) * 1.7;
                float3 c = float3(cos(a), sin(a * 1.31 + float(i)), sin(a * 0.9)) * float3(0.52, 0.48, 0.36) * (1.0 + 0.25 * beat);
                d = blend(d, length(p - c) - (0.30 - 0.035 * float(i)), 0.34);
            }
            d += 0.012 * beat * sin(p.x * 13.0 + t * 5.0) * sin(p.y * 11.0 - t * 4.0);
            return float2(d, 0);
        }
        if (kind == 1) {
            // Knot: a tube wound three times around, twice through.
            float3 q = turnX(p, 0.35);
            float ang = atan2(q.y, q.x), d = 1e5;
            for (int i = 0; i < 2; i++) {
                // Slides along the curve to the nearest point, so the tube stays round.
                float a = ang + 6.28318 * float(i);
                float3 c;
                for (int k = 0; k < 4; k++) {
                    float w = 0.55 + 0.23 * cos(1.5 * a), dw = -0.345 * sin(1.5 * a);
                    c = float3(w * cos(a), w * sin(a), 0.25 * sin(1.5 * a));
                    float3 e = float3(dw * cos(a) - w * sin(a), dw * sin(a) + w * cos(a), 0.375 * cos(1.5 * a));
                    a += clamp(dot(q - c, e) / dot(e, e), -0.4, 0.4);
                }
                d = min(d, length(q - c));
            }
            return float2((d - (0.150 + 0.018 * beat)) * 0.8, 0);
        }
        if (kind == 2) {
            // Orrery: three rings for hours, minutes and seconds, a bead riding on each.
            float day = u.extra.z; // seconds since midnight
            float3 a = turnY(turnX(p, 1.12), 0.10), b = turnY(turnX(p, 1.12), 0.52), c = turnY(turnX(p, 1.12), -0.44);
            float2 best = float2(length(p) - 0.24, 0);
            float h = -day / 43200.0 * 6.28318 + 1.5708, m = -fmod(day, 3600.0) / 3600.0 * 6.28318 + 1.5708;
            float s = -fmod(day, 60.0) / 60.0 * 6.28318 + 1.5708;
            float d = ring(a, 0.42, 0.030); if (d < best.x) best = float2(d, 1);
            d = ring(b, 0.64, 0.027); if (d < best.x) best = float2(d, 1);
            d = ring(c, 0.85, 0.024); if (d < best.x) best = float2(d, 1);
            d = length(a - float3(cos(h), sin(h), 0) * 0.42) - 0.105; if (d < best.x) best = float2(d, 2);
            d = length(b - float3(cos(m), sin(m), 0) * 0.64) - 0.090; if (d < best.x) best = float2(d, 3);
            d = length(c - float3(cos(s), sin(s), 0) * 0.85) - 0.068; if (d < best.x) best = float2(d, 4);
            return best;
        }
        // Weather. 10 sun, 11 sun and cloud, 12 cloud, 13 rain, 14 snow, 15 storm, 16 moon, 17 moon and cloud, 18 fog
        float2 best = float2(1e5, 0);
        bool sun = kind == 10 || kind == 11, moon = kind == 16 || kind == 17;
        bool alone = kind == 10 || kind == 16;
        if (sun) {
            float3 q = alone ? p : (p - float3(0.36, 0.30, -0.34)) / 0.66;
            float k = alone ? 1.0 : 0.66;
            float d = length(q) - 0.43;
            float3 w = turnZ(q, t * 0.16);
            float ang = atan2(w.y, w.x), part = 6.28318 / 8.0;
            ang = fmod(ang + 6.28318 + part * 0.5, part) - part * 0.5;
            float3 s = float3(length(w.xy) * cos(ang), length(w.xy) * sin(ang), w.z);
            s.x -= clamp(s.x, 0.68, 0.78);
            d = min(d, length(s) - 0.098);
            best = float2(d * k, 1);
        }
        if (moon) {
            float3 q = alone ? p : (p - float3(0.34, 0.30, -0.34)) / 0.66;
            float k = alone ? 1.0 : 0.66;
            float d = length(q) - 0.60;
            float cut = length(q.xy - float2(0.30, 0.20)) - 0.47;
            float hh = max(0.10 - abs(d + cut), 0.0) / 0.10;
            d = max(d, -cut) + hh * hh * hh * 0.10 / 6.0;
            best = float2(d * k * 0.9, 2);
        }
        if (kind >= 11 && kind != 16) {
            float lift = kind == 12 ? 0.0 : kind == 11 || kind == 17 ? -0.12 : 0.16;
            float3 q = p - float3(0, lift + 0.018 * sin(t * 0.9), 0);
            float d = cloud(q);
            if (d < best.x) best = float2(d, 0);
        }
        if (kind == 13 || kind == 15) {
            for (int i = 0; i < 5; i++) {
                float x = -0.42 + 0.21 * float(i);
                float fall = fract(t * 0.75 + float(i) * 0.37);
                float3 q = p - float3(x + 0.05, -0.27 - 0.62 * fall, 0.06 * sin(float(i) * 2.0));
                float size = 0.052 * smoothstep(0.0, 0.12, fall) * smoothstep(1.0, 0.85, fall);
                q.y *= q.y > 0 ? 0.52 : 1.0;
                float d = (length(q) - size) * 0.6;
                if (size > 0.004 && d < best.x) best = float2(d, 3);
            }
        }
        if (kind == 15) {
            float d = bolt(p - float3(0.0, -0.36, 0.22));
            if (d < best.x) best = float2(d, 1);
        }
        if (kind == 14) {
            for (int i = 0; i < 6; i++) {
                float fall = fract(t * 0.28 + float(i) * 0.41);
                float3 c = float3(-0.42 + 0.17 * float(i) + 0.05 * sin(t + float(i) * 2.0), -0.24 - 0.62 * fall, 0.10 * sin(float(i) * 2.4));
                float size = 0.060 * smoothstep(0.0, 0.12, fall) * smoothstep(1.0, 0.88, fall);
                float d = length(p - c) - size;
                if (size > 0.004 && d < best.x) best = float2(d, 4);
            }
        }
        if (kind == 18) {
            for (int i = 0; i < 3; i++) {
                float3 q = p - float3(0.10 * sin(t * 0.5 + float(i) * 1.8), -0.30 - 0.17 * float(i), 0.1);
                q.x -= clamp(q.x, -0.42 + 0.08 * float(i), 0.42 - 0.08 * float(i));
                float d = length(q) - 0.052;
                if (d < best.x) best = float2(d, 0);
            }
        }
        return best;
    }

    vertex V formVertex(uint id [[vertex_id]], constant U &u [[buffer(0)]]) {
        float2 corner = float2(id & 1, id >> 1) * 2 - 1;
        V out;
        out.point = (corner * 0.5 + 0.5) * u.view.xy;
        out.position = float4(corner.x, -corner.y, 0, 1);
        return out;
    }

    static float4 formSample(float2 point, constant U &u, texture2d<float> wall, thread float &rim) {
        rim = 1e5;
        float2 q = (point - u.inst.xy) / u.inst.z;
        q.y = -q.y;
        float3x3 R = float3x3(u.r0.xyz, u.r1.xyz, u.r2.xyz);
        float3 oV = float3(0, 0, 5.2);
        float3 dV = normalize(float3(q, 0) - oV);
        float3 o = R * oV, d = R * dV;
        float t = 3.6;
        float2 s = float2(1);
        float near = 1e5;
        bool hit = false;
        for (int i = 0; i < 110; i++) {
            s = form(o + d * t, u);
            if (s.x < 0.0012) { hit = true; break; }
            near = min(near, s.x / t);
            t += s.x * 0.92;
            if (t > 6.9) break;
        }
        float3 key = normalize(u.light.xyz);
        if (!hit) { rim = near * t; return float4(0); }
        float3 p = o + d * t;
        float2 e = float2(0.0022, -0.0022);
        float3 n = normalize(e.xyy * form(p + e.xyy, u).x + e.yyx * form(p + e.yyx, u).x
                           + e.yxy * form(p + e.yxy, u).x + e.xxx * form(p + e.xxx, u).x);
        float3 keyO = R * key;
        float ao = 0, scale = 1;
        for (int i = 1; i <= 5; i++) {
            float r = 0.05 * float(i);
            ao += (r - form(p + n * r, u).x) * scale;
            scale *= 0.72;
        }
        float lit = 1, w = 0.03;
        for (int i = 0; i < 22; i++) {
            float g = form(p + n * 0.012 + keyO * w, u).x;
            lit = min(lit, 0.5 + 0.5 * g / (0.11 * w));
            if (lit < 0.0) break;
            w += clamp(g, 0.02, 0.12);
            if (w > 1.7) break;
        }
        lit = saturate(lit);
        Hit h;
        h.n = normalize(transpose(R) * n);
        h.v = -dV;
        h.p = p;
        h.ao = saturate(1 - 1.7 * ao);
        h.shade = lit * lit * (3 - 2 * lit);
        // How far the light travels inside, for glass and jelly.
        float inside = 0.02;
        if (u.mat.x > 2.5 && u.mat.x < 4.5) {
            float3 bent = normalize(refract(d, n, 0.72));
            for (int i = 0; i < 26; i++) {
                float g = -form(p + bent * inside, u).x;
                if (g < 0.002 && i > 1) break;
                inside += max(g, 0.012);
                if (inside > 1.8) break;
            }
        }
        h.thick = inside;
        h.point = point;
        float2 size = u.view.xy;
        float2 k = point / size - 0.5;
        float along = saturate(dot(k, float2(cos(u.tintB.w), sin(u.tintB.w))) * 1.3 + 0.5);
        h.base = mix(u.tintA.rgb, u.tintB.rgb, along * along * (3 - 2 * along));

        rim = dot(h.n, h.v) < 0.38 ? 0 : 1;
        U own = u;
        int kind = int(u.extra.x + 0.5), part = int(s.y + 0.5);
        if (kind == 2) {
            if (part == 0) { h.base = u.tintA.rgb; }
            if (part == 1) { own.mat.x = 2; own.mat.y = 0.16; h.base = float3(0.86, 0.87, 0.90); }
            if (part == 2) { own.mat.x = 1; h.base = u.tintB.rgb; }
            if (part == 3) { own.mat.x = 1; h.base = mix(u.tintA.rgb, u.tintB.rgb, 0.5); }
            if (part == 4) { own.mat.x = 1; h.base = float3(0.93, 0.92, 0.95); }
        }
        if (kind >= 10) {
            own.mat.x = 5; own.mat.y = 0.4;
            if (part == 0) { own.mat.x = 0; own.mat.y = 0.45; h.base = u.tintA.rgb; }
            if (part == 1) { own.mat.x = 4; own.mat.y = 0.22; h.base = float3(1.0, 0.56, 0.05); h.thick = 0.16; }
            if (part == 2) { own.mat.x = 0; own.mat.y = 0.35; h.base = float3(0.92, 0.84, 0.62); }
            if (part == 3) { own.mat.x = 4; own.mat.y = 0.08; h.base = float3(0.12, 0.48, 1.0); h.thick = 0.14; }
            if (part == 4) { own.mat.x = 1; own.mat.y = 0.5; h.base = float3(0.93, 0.95, 1.0); }
        }
        float4 c = shadeBody(h, own, wall);
        float a = u.mat.w;
        return float4(finish(c.rgb) * a, a);
    }

    fragment float4 formFragment(V in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> wall [[texture(2)]]) {
        float rim;
        float4 c = formSample(in.point, u, wall, rim);
        float pixel = 1.0 / (u.inst.z * u.view.z);
        if (rim > pixel * 2.0) return c;
        float unused;
        c = 0;
        for (int i = 0; i < 8; i++) c += formSample(in.point + spread[i] / u.view.z, u, wall, unused);
        return c * 0.125;
    }

    // MARK: Slab

    /// A flat body with a round shoulder: the Dock, a card. Seen straight on.
    fragment float4 slabFragment(V in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> wall [[texture(2)]]) {
        float2 half_ = u.view.xy * 0.5;
        float2 q = in.point - half_;
        float radius = u.extra.x, bevel = u.extra.y;
        // A squircle-like corner, close to Apple's continuous curve.
        float2 k = abs(q) - (half_ - radius);
        float2 m = max(k, 0.0);
        float bend = pow(pow(m.x, 2.35) + pow(m.y, 2.35), 1.0 / 2.35);
        float d = bend + min(max(k.x, k.y), 0.0) - radius;
        float cover = saturate(0.5 - d * u.view.z);
        if (cover <= 0) return float4(0);
        float2 g;
        if (k.x > 0 && k.y > 0) g = normalize(pow(m, 1.35) + 1e-5) * sign(q);
        else g = k.x > k.y ? float2(sign(q.x), 0) : float2(0, sign(q.y));
        // A quarter round at the rim that eases into the flat.
        float x = saturate(-d / bevel);
        float slope = (1 - x) * (1 - x);
        slope = slope * 1.25;
        Hit h;
        h.n = normalize(float3(g.x * slope, -g.y * slope, 1.0 - 0.55 * slope));
        float2 off = q / max(u.view.x, u.view.y);
        h.v = normalize(float3(-off.x * 0.9, off.y * 0.9, 1.6));
        h.p = float3(q / u.extra.z * float2(0.55, 0.75), 0.35 * slope) * float3(1, -1, 1) + u.extra.w;
        h.base = tint(u, in.point);
        h.thick = 0.4; h.shade = 1; h.point = in.point;
        h.ao = 1;
        U own = u;
        float4 c = shadeBody(h, own, wall);
        float a = cover * mix(u.mat.w, 1.0, slope * 0.8);
        return float4(finish(c.rgb) * a, a);
    }
    """
}
