/// The equalizer as a model: a row of coloured glass columns that glow with the music,
/// standing on a polished floor. The floor itself is not drawn, only what it mirrors, so
/// the row stands on whatever surface the widget has.
///
/// a: columns, step, half width, tallest height. b: turn of the row, half depth, beat, floor.
/// key0–2: the colours from the foot to the top.
extension StageShader {
    static let meter = common + """

    static float3 turned(float3 p, float a) {
        float c = cos(a), s = sin(a);
        return float3(c * p.x - s * p.z, p.y, s * p.x + c * p.z);
    }

    /// Distance to the columns near `p` (in the row's own space); y: which one, z: 1 for a cap.
    static float3 row(float3 p, constant S &s, constant float2 *bars) {
        float n = s.a.x, at = p.x / s.a.y + (n - 1) * 0.5;
        float3 best = float3(1e4, 0, 0);
        int middle = int(clamp(floor(at + 0.5), 0.0, n - 1));
        for (int i = max(middle - 1, 0); i <= min(middle + 1, int(n) - 1); i++) {
            float x = (float(i) - (n - 1) * 0.5) * s.a.y, high = bars[i].x * 0.5;
            float d = slab3(p - float3(x, high, 0), float3(s.a.z, high, s.b.y), min(s.a.z * 0.52, high * 0.98));
            if (d < best.x) best = float3(d, i, 0);
            float cap = slab3(p - float3(x, bars[i].y + s.a.z * 0.55, 0), float3(s.a.z * 0.84, s.a.z * 0.17, s.b.y * 0.84), s.a.z * 0.16);
            if (cap < best.x) best = float3(cap, i, 1);
        }
        return best;
    }

    static float3 slopeRow(float3 p, constant S &s, constant float2 *bars) {
        const float2 e = float2(1, -1) * 0.0012;
        return normalize(e.xyy * row(p + e.xyy, s, bars).x + e.yyx * row(p + e.yyx, s, bars).x
                       + e.yxy * row(p + e.yxy, s, bars).x + e.xxx * row(p + e.xxx, s, bars).x);
    }

    /// The part of a ray inside the box around the row.
    static float2 inside(float3 o, float3 d, constant S &s) {
        float3 half_ = float3(s.a.x * s.a.y * 0.5, s.a.w * 0.5 + 0.03, s.b.y + 0.004), c = float3(0, s.a.w * 0.5 + 0.02, 0);
        float3 a = (c - half_ - o) / d, b = (c + half_ - o) / d;
        float3 lo = min(a, b), hi = max(a, b);
        return float2(max(max(lo.x, max(lo.y, lo.z)), 0.0), min(hi.x, min(hi.y, hi.z)));
    }

    static float3 cast(float3 o, float3 d, int steps, constant S &s, constant float2 *bars) {
        float2 span = inside(o, d, s);
        if (span.y <= span.x) return float3(-1, 0, 0);
        float t = span.x;
        for (int i = 0; i < steps; i++) {
            float3 hit = row(o + d * t, s, bars);
            if (hit.x < 0.0008) return float3(t, hit.yz);
            // Never past the next column without a look at it.
            t += min(hit.x, s.a.y * 0.5);
            if (t > span.y) break;
        }
        return float3(-1, 0, 0);
    }

    static float3 hue(float k, constant S &s) {
        k = saturate(k);
        return k < 0.55 ? mix(s.key0.rgb, s.key1.rgb, smoothstep(0.0, 1.0, k / 0.55)) : mix(s.key1.rgb, s.key2.rgb, smoothstep(0.0, 1.0, (k - 0.55) / 0.45));
    }

    /// Coloured glass with a light inside: it burns brightest under the top.
    static float3 glow(float3 p, float3 n, float3 v, float3 hit, constant S &s, constant float2 *bars) {
        float high = bars[int(hit.y)].x, k = p.y / s.a.w;
        float3 c = hue(k, s);
        float3 key = normalize(s.key.xyz);
        float lift = saturate(high / s.a.w * 1.5);
        if (hit.z > 0.5) return hue(1.0, s) * (0.75 + 0.55 * saturate(dot(n, key))) + 0.10;
        float top = exp(-(high - p.y) / (s.a.w * 0.20));
        // The front looks at you, the side lies in the shade, the top catches the lamp.
        float side = saturate(-n.x), up = saturate(n.y);
        float3 inner = c * (0.20 + 0.30 * k + (0.50 + 0.5 * s.b.z) * top * lift) * mix(1.0, 0.30, side);
        float3 body = c * (0.06 + 0.62 * saturate(dot(n, key)));
        // Light gathers along the edges, as it does in cast glass.
        float edge = 1 - smoothstep(0.0, 0.10, abs(max(abs(n.x), max(abs(n.y), abs(n.z))) - 1.0));
        float3 c2 = inner + body + mix(c, float3(1), 0.35) * (1 - edge) * 0.34;
        return mix(c2, hue(k + 0.25, s) * 1.05 + 0.16, up * up * (0.45 + 0.4 * lift));
    }

    static float3 facade(float3 p, float3 n, float3 v, float3 hit, constant S &s, constant float2 *bars) {
        float3 c = glow(p, n, v, hit, s, bars);
        float fresnel = 0.05 + 0.45 * pow(1 - saturate(dot(n, v)), 4.0);
        float3 seen = studio(reflect(-v, n), 0.10, normalize(float3(0.50, 0.58, 0.64)));
        // Its foot stands in its own shade.
        float foot = mix(0.55, 1.0, smoothstep(0.0, 0.10, p.y));
        return c * foot + seen * fresnel;
    }

    static float4 meterSample(float2 point, constant S &s, constant float2 *bars) {
        Ray ray = rayAt(point, s);
        float3 o = turned(ray.o, s.b.x), d = turned(ray.d, s.b.x);
        float3 hit = cast(o, d, 72, s, bars);
        if (hit.x > 0) {
            float3 p = o + d * hit.x, n = slopeRow(p, s, bars);
            return float4(finish(facade(p, n, -d, hit, s, bars)), 1);
        }
        // The floor: the columns upside down, blurred away with their height, and their light.
        float t = -o.y / d.y;
        if (t <= 0) return 0;
        float3 g = o + d * t;
        float3 r = float3(d.x, -d.y, d.z);
        float3 seen = cast(g + float3(0, 0.001, 0), r, 48, s, bars);
        float4 c = 0;
        float ends = s.a.x * s.a.y * 0.5, over = max(abs(g.x) - ends, 0.0);
        float gap = length(float2(over, max(abs(g.z) - s.b.y, 0.0)));
        float at = clamp(g.x / s.a.y + (s.a.x - 1) * 0.5, 0.0, s.a.x - 1);
        int left = int(at);
        float high = mix(bars[left].x, bars[min(left + 1, int(s.a.x) - 1)].x, fract(at)) / s.a.w;
        // Light on the floor, and the shade right at the feet.
        float pool = exp(-gap * 7.5) * (0.10 + 0.55 * high);
        float3 spill = hue(high * 0.8, s);
        c = float4(finish(spill) * pool * 0.62, pool * 0.62);
        if (seen.x > 0) {
            float3 p = g + r * seen.x, n = slopeRow(p, s, bars);
            float a = 0.52 * exp(-p.y / (s.a.w * 0.30));
            float3 m = finish(glow(p, n, -r, seen, s, bars));
            c = float4(m * a, a) + c * (1 - a);
        }
        return c;
    }

    fragment float4 meterFragment(V in [[stage_in]], constant S &s [[buffer(0)]], constant float2 *bars [[buffer(1)]]) {
        // Eight rays where pixels are large, four on a Retina display.
        int step = s.view.z > 1.5 ? 2 : 1;
        float4 c = 0;
        for (int i = 0; i < 8; i += step) c += meterSample(in.point + spread[i] / s.view.z, s, bars);
        c *= 0.125 * float(step);
        float2 edge = saturate(min(in.point, s.view.xy - in.point) / 10.0);
        return c * smoothstep(0.0, 1.0, edge.x) * smoothstep(0.0, 1.0, edge.y);
    }
    """
}
