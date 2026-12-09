#include <metal_stdlib>
using namespace metal;

// Keep these layouts in sync with MapFrame.swift.
struct MapCell {
    ushort2 texel;
    ushort buildingOrigin;
    uchar terrain;
    uchar route;
    uchar4 tint;
    uchar4 overview; // overview RGB and coverage client flags
};

struct MapUniforms {
    float4 viewport;
    float4 selected;
    float4 preview;
    uint4 ghost; // atlas origin, enabled, reserved
    float4 coverageArea; // top-left, side length, client flags
    float cellSize;
    uint grid;
    uint overview;
    uint worldSide;
};

static_assert(sizeof(MapCell) == 16);
static_assert(sizeof(MapUniforms) == 96);

struct MapVertex {
    float4 position [[position]];
    float2 uv;
};

// One triangle covers the drawable. UV (0,0) is the top left, as in the flipped AppKit view.
vertex MapVertex mapVertex(uint index [[vertex_id]]) {
    float2 uv = float2((index << 1) & 2, index & 2);
    return { float4(uv * float2(2, -2) + float2(-1, 1), 0, 1), uv };
}

static float edgeDistance(float2 point, float2 size) {
    float2 inset = min(point, size - point);
    return min(inset.x, inset.y);
}

static float3 highlight(float3 rgb, float2 point, float4 bounds, float3 color, float scale) {
    if (bounds.z == 0) return rgb;
    float edge = edgeDistance(point - bounds.xy, float2(bounds.z)) * scale;
    if (edge < 0) return rgb;
    return edge < 2 ? color : mix(rgb, color, 0.26f);
}

static float4 artwork(texture2d<float> atlas, uint2 origin, float2 offset, float footprint) {
    float2 local = offset * 16;
    if (footprint <= 1) return atlas.read(origin + uint2(local));

    constexpr sampler atlasSampler(address::clamp_to_edge, filter::linear, mip_filter::linear);
    float2 size = float2(atlas.get_width(), atlas.get_height());
    float lod = min(log2(footprint), float(atlas.get_num_mip_levels() - 1));
    return atlas.sample(atlasSampler, (float2(origin) + local) / size, level(lod));
}

static float3 terrainTint(float3 rgb, float weight) {
    return mix(rgb, float3(0.32f, 0.46f, 0.36f), 0.48f * weight);
}

fragment float4 mapFragment(MapVertex in [[stage_in]],
                            constant MapUniforms &frame [[buffer(0)]],
                            device const MapCell *cells [[buffer(1)]],
                            texture2d<float> atlas [[texture(0)]]) {
    float2 point = frame.overview ? in.uv * frame.worldSide : frame.viewport.xy + in.uv * frame.viewport.zw;
    // Use the drawable's pixel footprint in the continuous world, even at cell boundaries.
    float2 worldPerPixel = abs(float2(dfdx(in.uv.x), dfdy(in.uv.y))) * frame.viewport.zw;
    float footprint = 16 * max(worldPerPixel.x, worldPerPixel.y);
    if (any(point < 0) || any(point >= float(frame.worldSide))) return float4(0.13f, 0.13f, 0.13f, 1);
    uint2 tile = uint2(point);
    MapCell cell = cells[tile.y * frame.worldSide + tile.x];
    float3 tint = float3(cell.tint.rgb) / 255;
    if (frame.overview) {
        float edge = abs(edgeDistance(point - frame.viewport.xy, frame.viewport.zw));
        if (edge < 0.8f) return float4(float3(edge < 0.4f ? 1 : 0), 1);
        return float4(cell.tint.a ? tint : float3(cell.overview.rgb) / 255, 1);
    }

    float2 local = fract(point);
    float4 sprite = artwork(atlas, uint2(cell.texel), local, footprint);
    float3 rgb = terrainTint(sprite.rgb, cell.terrain ? 1.0f : 1.0f - sprite.a);
    if (any(tile == 0) || any(tile == frame.worldSide - 1)) rgb *= 0.43f;
    if (cell.tint.a) rgb = mix(rgb, tint, 0.57f);
    if (frame.grid) {
        float edge = edgeDistance(local, float2(1)) * frame.cellSize;
        rgb *= 1 - 0.17f * (1 - smoothstep(0.0f, 0.6f, edge));
    }

    if (frame.coverageArea.z > 0) {
        float2 low = frame.coverageArea.xy;
        float2 high = low + frame.coverageArea.z;
        float edge = edgeDistance(point - low, float2(frame.coverageArea.z));
        float3 red = float3(1.0f, 0.19f, 0.16f);
        if (edge >= 0) rgb = mix(rgb, red, edge * frame.cellSize < 1.5f ? 0.48f : 0.18f);
        if (cell.buildingOrigin && (uint(cell.overview.a) & uint(frame.coverageArea.w))) {
            uint index = uint(cell.buildingOrigin) - 1;
            float2 client = float2(index % frame.worldSide, index / frame.worldSide);
            // Coverage is measured from building origins. Tint the entire client footprint.
            if (any(client != frame.selected.xy) && all(client >= low) && all(client < high)) {
                rgb = mix(rgb, red, 0.36f);
            }
        }
    }

    rgb = highlight(rgb, point, frame.selected, float3(1), frame.cellSize);
    float4 preview = cell.route ? float4(float2(tile), 1, cell.route == 1 ? 1 : -1) : frame.preview;
    float3 color = preview.w > 0 ? float3(0, 1, 1) : float3(1, 0, 0);
    if (frame.ghost.z) {
        float2 offset = point - preview.xy;
        if (all(offset >= 0) && all(offset < preview.z)) {
            float4 ghost = artwork(atlas, frame.ghost.xy, offset, footprint);
            rgb = mix(rgb, terrainTint(ghost.rgb, 1.0f - ghost.a), 0.62f);
            if (preview.w < 0) rgb = mix(rgb, color, 0.26f);
            if (edgeDistance(offset, float2(preview.z)) * frame.cellSize < 2) rgb = color;
        }
        return float4(rgb, 1);
    }
    return float4(highlight(rgb, point, preview, color, frame.cellSize), 1);
}
