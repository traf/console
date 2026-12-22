#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal; using namespace raytracing;

// A small path tracer: every glint, shadow and spill of screen light is followed rather than faked.
struct U { float4 pos, right, up, fwd, misc, extra; float4x4 lid, lidInv; };      // misc: seed, samples, screen boost, pixel angle; extra: lights, dim
struct Light { float4 c, u, v, e; };                                            // center, half sides, color + kind (0 studio, 1 seam, 2 screen)
struct Mat { float3 base; float rough, metal, glow; };
constant float K = 30.2 / 1512, Z0 = 1.05, BW = 31.3, BD = 21.6;                 // cm per point, the screen's lower edge, the body
constexpr sampler smp(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));

struct Rng { uint s; float next() { s = s * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28) + 4)) ^ s) * 277803737u; return float((w >> 22) ^ w) * 2.3283064e-10; } float2 two() { float a = next(); return float2(a, next()); } };
static uint mixv(uint a) { a ^= a >> 16; a *= 0x7feb352du; a ^= a >> 15; a *= 0x846ca68bu; return a ^ (a >> 16); }
static float hash2(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
static float vnoise(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f); return mix(mix(hash2(i), hash2(i + float2(1, 0)), f.x), mix(hash2(i + float2(0, 1)), hash2(i + 1), f.x), f.y); }
static float3x3 basis(float3 n) { float3 a = abs(n.y) < 0.99 ? float3(0, 1, 0) : float3(1, 0, 0), t = normalize(cross(a, n)); return float3x3(t, cross(n, t), n); }
static float mis(float a, float b) { return a * a / max(1e-12, a * a + b * b); }

/// What the display shows at a point on the lid, in linear light. Up close it reads the sharper texture.
static float3 screenAt(float2 l, float foot, texture2d<float> full, texture2d<float> close, thread bool &on) {
    float2 q = float2(l.x / K + 756, (l.y - Z0) / K); on = all(q >= 0) && q.x <= 1512 && q.y <= 982; if (!on) return 0;
    float sx = q.x, sy = 982 - q.y;
    if (sx > 872 && sy < 640) { return close.sample(smp, float2(sx - 872, sy) / 640, level(max(0.0, log2(foot / K * 6.4) - 0.6))).rgb; }
    return full.sample(smp, float2(sx / 1512, sy / 982), level(max(0.0, log2(foot / K * 2.709) - 0.6))).rgb;
}
static float3 fres(float3 f0, float c) { return f0 + (1 - f0) * pow(saturate(1 - c), 5); }
/// GGX over a diffuse base. Returns the light carried and the odds of having picked this direction.
static float3 bsdf(Mat m, float3 n, float3 o, float3 i, thread float &pdf) {
    float nl = dot(n, i), nv = dot(n, o); pdf = 0; if (nl <= 0 || nv <= 0) return 0;
    float3 h = normalize(i + o); float nh = saturate(dot(n, h)), vh = saturate(dot(o, h)), a = max(0.002, m.rough * m.rough), a2 = a * a, d = nh * nh * (a2 - 1) + 1, D = a2 / (M_PI_F * d * d);
    float g = 2 * nl * nv / max(1e-5, nl * sqrt(a2 + (1 - a2) * nv * nv) + nv * sqrt(a2 + (1 - a2) * nl * nl)); float3 f = fres(mix(float3(0.04), m.base, m.metal), vh);
    float ps = m.metal > 0.5 ? 1 : 0.5; pdf = ps * D * nh / max(1e-5, 4 * vh) + (1 - ps) * nl / M_PI_F;
    return (D * g * f / max(1e-5, 4 * nl * nv) + (1 - m.metal) * (1 - f) * m.base / M_PI_F) * nl;
}

kernel void trace(texture2d<float, access::read_write> out [[texture(0)]], texture2d<float> full [[texture(1)]], texture2d<float> close [[texture(2)]], texture2d<float> deck [[texture(3)]],
    texture2d<float, access::read_write> lit [[texture(4)]], texture2d<float, access::read_write> tone [[texture(5)]], texture2d<float, access::read_write> face [[texture(6)]],
    constant U &u [[buffer(0)]], constant Light *lights [[buffer(1)]], device const packed_float3 *norm [[buffer(2)]], device const uchar *mats [[buffer(3)]], constant uint *first [[buffer(4)]],
    instance_acceleration_structure scene [[buffer(5)]], uint2 id [[thread_position_in_grid]]) {
    uint2 size = uint2(out.get_width(), out.get_height()); int count = int(u.extra.x); float3 sum = 0, clean = 0, albedo = 0; float4 shape = 0;
    for (int s = 0; s < int(u.misc.y); s++) {
        Rng r{ mixv(id.x + id.y * 7919u + mixv(uint(u.misc.x) * 977u + uint(s) * 131071u)) };
        float2 px = (float2(id) + r.two()) / float2(size) * 2 - 1, lens = r.two(); float lr = sqrt(lens.x) * u.up.w, la = 6.2831853 * lens.y;
        float3 dir = u.fwd.xyz + u.right.xyz * px.x * u.pos.w * u.right.w - u.up.xyz * px.y * u.pos.w, off = (u.right.xyz * cos(la) + u.up.xyz * sin(la)) * lr;
        ray ray; ray.origin = u.pos.xyz + off; ray.direction = normalize(dir * u.fwd.w - off); ray.min_distance = 0.002; ray.max_distance = 1000;
        float3 thr = 1, L = 0; float before = -1, travelled = 0; bool seen = true;
        for (int b = 0; b < 6; b++) {
            intersector<triangle_data, instancing> hitter; hitter.assume_geometry_type(geometry_type::triangle); hitter.force_opacity(forced_opacity::opaque);
            auto hit = hitter.intersect(ray, scene); float far = hit.type == intersection_type::none ? 1e6 : hit.distance; int lamp = -1; float lt = far, lc = 0;
            for (int i = 0; i < count; i++) {
                if (lights[i].e.w > 1.5 || (seen && lights[i].e.w < 0.5)) continue;
                float3 n = normalize(cross(lights[i].u.xyz, lights[i].v.xyz)); float c = -dot(ray.direction, n); if (c <= 1e-4) continue;
                float t = dot(ray.origin - lights[i].c.xyz, n) / c; if (t < 0.002 || t >= lt) continue;
                float3 q = ray.origin + ray.direction * t - lights[i].c.xyz;
                if (abs(dot(q, lights[i].u.xyz)) <= length_squared(lights[i].u.xyz) && abs(dot(q, lights[i].v.xyz)) <= length_squared(lights[i].v.xyz)) { lamp = i; lt = t; lc = c; }
            }
            if (lamp >= 0) {
                float area = 4 * length(lights[lamp].u.xyz) * length(lights[lamp].v.xyz), pl = lt * lt / max(1e-6, lc * area) * max(1e-6, lights[lamp].c.w);
                float3 add = thr * lights[lamp].e.rgb * (seen ? 0.04 : 1) * (before < 0 ? 1 : mis(before, pl)); if (seen) { clean += add; albedo += 1; shape += float4(0, 0, 0, 0); } else L += min(add, 6.0); break;
            }
            if (far > 9e5) { L += thr * 0.0006 * u.extra.y; break; }
            travelled += far; float3 P = ray.origin + ray.direction * far, o = -ray.direction; uint tri = first[hit.instance_id] + hit.primitive_id; float2 w = hit.triangle_barycentric_coord; bool lid = hit.instance_id == 1;
            float3 n = normalize(float3(norm[tri * 3]) * (1 - w.x - w.y) + float3(norm[tri * 3 + 1]) * w.x + float3(norm[tri * 3 + 2]) * w.y), l = P;
            if (lid) { n = normalize((u.lid * float4(n, 0)).xyz); l = (u.lidInv * float4(P, 1)).xyz; } if (dot(n, o) < 0) n = -n; float nv = max(0.02, dot(n, o));
            uint kind = mats[tri]; float foot = travelled * u.misc.w / max(0.2, sqrt(nv));
            if (kind == 3) {
                bool on; float3 e = screenAt(l.xz, seen ? travelled * u.misc.w * 0.8 : 0.1, full, close, on);
                if (on) { float area = 30.2 * 982 * K, pl = far * far / (nv * area) * lights[3].c.w, wt = before < 0 ? 1 : mis(before, pl); float3 add = thr * e * (seen ? 1 : u.misc.z) * wt; if (seen) clean += add; else L += min(add, 6.0); }
                if (seen) { albedo += 1; shape += float4(n, 20 / far); }
                thr *= fres(float3(0.022), nv); if (max3(thr.x, thr.y, thr.z) < 0.003) break;
                float3x3 m = basis(n); float2 j = r.two(); float a = 0.0025 * sqrt(j.x / max(1e-4, 1 - j.x)); float3 h = normalize(m * float3(a * cos(6.2831853 * j.y), a * sin(6.2831853 * j.y), 1));
                ray.origin = P + n * 0.002; ray.direction = reflect(-o, h); before = -1; seen = false; continue;
            }
            Mat m; m.glow = 0;
            if (kind == 0 || kind == 5) {
                m = { float3(0.150, 0.151, 0.156), 0.36, 1, 0 };
                // Bead-blasted metal: a grain too fine to see, only felt in how highlights break up.
                float2 g = (abs(n.y) > 0.6 ? l.xz : l.xy + l.zz) * 90; float fade = saturate(0.012 / foot); n = normalize(n + (float3(vnoise(g), vnoise(g + 31), vnoise(g + 67)) - 0.5) * 0.05 * fade);
                if (kind == 5) { float4 d = deck.sample(smp, float2(l.x / BW + 0.5, l.z / BD + 0.5), level(max(0.0, log2(foot * 130.8) - 0.5))); m.base *= 1 - 0.94 * d.g; m.metal = d.g > 0.5 ? 0 : 1; if (d.b > 0.5) { m.rough = 0.24; m.base *= 0.86; } }
            } else if (kind == 1) {
                float4 d = deck.sample(smp, float2(l.x / BW + 0.5, l.z / BD + 0.5), level(max(0.0, log2(foot * 130.8) - 0.5))); float2 k = l.xz * 60;
                m = { mix(float3(0.011), float3(0.5), n.y > 0.8 ? d.r : 0), 0.46 + 0.08 * vnoise(k), 0, n.y > 0.8 ? d.r * 0.22 * u.extra.z : 0 };
            } else if (kind == 2) { m = { float3(0.006), 0.7, 0, 0 }; }
            else if (kind == 4) { float f = vnoise(l.xz * 0.7) * 0.5 + vnoise(l.xz * 2.9) * 0.3 + vnoise(l.xz * 11.0) * 0.2; m = { float3(0.010, 0.010, 0.011), 0.24 + 0.13 * f, 0, 0 }; }
            else if (kind == 6) { m = { float3(0.003), 0.3, 0, 0 }; } else { m = { float3(0.016), 0.55, 0, 0 }; }
            if (seen) { clean += m.glow; albedo += m.base + 0.02; shape += float4(n, 20 / far); } else L += thr * m.glow; seen = false; float3 at = P + n * 0.003;
            {   // Light straight from a lamp, the screen included.
                int i = 0; float pick = r.next(); while (i < count - 1 && pick > lights[i].c.w) { pick -= lights[i].c.w; i++; } float2 q = r.two() * 2 - 1; float3 to = lights[i].c.xyz + lights[i].u.xyz * q.x + lights[i].v.xyz * q.y - at; float d2 = length_squared(to), d = sqrt(d2); to /= d;
                float c = -dot(to, normalize(cross(lights[i].u.xyz, lights[i].v.xyz)));
                if (c > 0 && dot(n, to) > 0) {
                    struct ray sh; sh.origin = at; sh.direction = to; sh.min_distance = 0.002; sh.max_distance = d - 0.02; intersector<triangle_data, instancing> any; any.accept_any_intersection(true); any.assume_geometry_type(geometry_type::triangle); any.force_opacity(forced_opacity::opaque);
                    if (sh.max_distance > 0.002 && any.intersect(sh, scene).type == intersection_type::none) {
                        float pb, pl = d2 / (c * 4 * length(lights[i].u.xyz) * length(lights[i].v.xyz)) * lights[i].c.w; float3 f = bsdf(m, n, o, to, pb), e = lights[i].e.rgb;
                        if (lights[i].e.w > 1.5) e = full.sample(smp, float2(q.x, -q.y) * 0.5 + 0.5, level(5)).rgb * u.misc.z;
                        float3 add = thr * f * e / pl * mis(pl, pb); L += b > 0 ? min(add, 3.0) : min(add, 12.0);
                    }
                }
            }
            float3x3 T = basis(n); float2 j = r.two(); float3 i; float pdf;
            if (m.metal > 0.5 || r.next() < 0.5) { float a = max(0.002, m.rough * m.rough), c = sqrt((1 - j.x) / (1 + (a * a - 1) * j.x)), sn = sqrt(max(0.0, 1 - c * c)); i = reflect(-o, T * float3(sn * cos(6.2831853 * j.y), sn * sin(6.2831853 * j.y), c)); }
            else { float q = sqrt(j.x); i = T * float3(q * cos(6.2831853 * j.y), q * sin(6.2831853 * j.y), sqrt(1 - j.x)); }
            float3 f = bsdf(m, n, o, i, pdf); if (pdf <= 1e-6) break; thr *= f / pdf; before = pdf;
            if (b > 1) { float k = min(0.95, max3(thr.x, thr.y, thr.z)); if (r.next() > k) break; thr /= k; }
            ray.origin = at; ray.direction = i;
        }
        if (!any(isnan(L)) && !any(isinf(L))) sum += L;
    }
    out.write(out.read(id) + float4(sum, u.misc.y), id); lit.write(lit.read(id) + float4(clean, 0), id); tone.write(tone.read(id) + float4(albedo, 0), id); face.write(face.read(id) + shape, id);
}

/// Averages the samples, and divides out the surface's own color so smoothing can't blur a key legend.
kernel void settle(texture2d<float, access::read> a [[texture(0)]], texture2d<float, access::read_write> tone [[texture(1)]], texture2d<float, access::read_write> face [[texture(2)]], texture2d<float, access::read_write> lit [[texture(3)]], texture2d<float, access::write> o [[texture(4)]], uint2 id [[thread_position_in_grid]]) {
    float4 v = a.read(id); float n = max(1.0, v.a); float3 c = tone.read(id).rgb / n; tone.write(float4(c, 1), id); face.write(face.read(id) / n, id); lit.write(lit.read(id) / n, id); o.write(float4(v.rgb / n / max(c, 0.004), 1), id);
}
/// One pass of a widening blur that stops at edges: a change of direction, depth or brightness.
kernel void smooth(texture2d<float, access::read> a [[texture(0)]], texture2d<float, access::read> face [[texture(1)]], texture2d<float, access::write> o [[texture(2)]], constant int4 &k [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    int2 size = int2(a.get_width(), a.get_height()), p = int2(id); float3 c = a.read(id).rgb; float4 f = face.read(id); const float w[3] = { 0.375, 0.25, 0.0625 }; float3 sum = 0; float all = 0, near = 0, count = 0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) { int2 q = clamp(p + int2(x, y) * max(1, k.x / 2), 0, size - 1); near += dot(a.read(uint2(q)).rgb, float3(0.33)); count++; } near /= count;
    float spread = (1.8 * near + 0.0008) / sqrt(float(k.y));
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        int2 q = p + int2(x, y) * k.x; if (any(q < 0) || any(q >= size)) continue; float3 v = a.read(uint2(q)).rgb; float4 g = face.read(uint2(q));
        float e = exp(-length_squared(g.xyz - f.xyz) * 60 - abs(g.w - f.w) / (0.012 * f.w * float(k.x) + 1e-4) - abs(dot(v, float3(0.33)) - near) / spread) * w[abs(x)] * w[abs(y)]; sum += v * e; all += e;
    }
    o.write(float4(all > 1e-5 ? sum / all : c, 1), id);
}
/// Puts the surface color back, and adds what the lens saw directly.
kernel void combine(texture2d<float, access::read> a [[texture(0)]], texture2d<float, access::read> tone [[texture(1)]], texture2d<float, access::read> lit [[texture(2)]], texture2d<float, access::write> o [[texture(3)]], uint2 id [[thread_position_in_grid]]) { o.write(float4(a.read(id).rgb * max(tone.read(id).rgb, 0.004) + lit.read(id).rgb, 1), id); }
/// The lens and film: a little halation, a soft shoulder, fine grain.
kernel void develop(texture2d<float, access::read> a [[texture(0)]], texture2d<float, access::read> near [[texture(1)]], texture2d<float, access::read> wide [[texture(2)]], texture2d<float, access::write> o [[texture(3)]], constant float4 &k [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
    float3 c = a.read(id).rgb * 0.965 + near.read(id).rgb * 0.02 + wide.read(id).rgb * 0.035; c *= k.x; c = select(c, 0.75 + 0.25 * (1 - exp(-(c - 0.75) / 0.25)), c > 0.75);
    c = select(1.055 * pow(c, 1 / 2.4) - 0.055, c * 12.92, c < 0.0031308); Rng r{ mixv(id.x + id.y * 4099u + uint(k.y) * 7777u) };
    float g = (r.next() + r.next() - 1) * (1.1 + 3.2 * sqrt(saturate(c.g)) * (1 - c.g)) / 255; o.write(float4(saturate(c + g * k.x), 1), id);
}
