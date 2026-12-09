// A two-color gradient that rotates around the border, matching Hyprland's
// `borderangle` loop: the entire ring is painted by the accent-primary to
// accent-secondary blend, and its direction completes one turn every ten
// seconds instead of orbiting two separate highlights.
vec4 border(vec2 uv) {
    vec4 native = umbriel_sample(uv);
    float ring = native.a;
    if (ring <= 0.0) {
        return native;
    }

    // Rotate the gradient's direction. umbriel_time is seconds times the
    // preset's speed, so 2*PI/10 gives a ten-second revolution at speed 1.
    float angle = umbriel_time * 0.628318530718;
    vec2 direction = vec2(cos(angle), sin(angle));

    // Treat the client hole as the gradient box. Projecting the box corners
    // onto the current direction keeps the blend spanning 0..1 across the
    // ring at any aspect ratio.
    vec2 size = umbriel_border_hole.zw * umbriel_size;
    vec2 p = (uv - umbriel_border_hole.xy) * umbriel_size - size * 0.5;
    float halfExtent = 0.5 * (abs(direction.x) * size.x + abs(direction.y) * size.y);
    float t = clamp(dot(p, direction) / (2.0 * max(halfExtent, 0.0001)) + 0.5, 0.0, 1.0);

    // Umbriel's first two palette stops are accent_primary and accent_secondary,
    // the pair used by the Hyprland active border.
    vec3 primary = umbriel_palette_at(0.0).rgb;
    vec3 secondary = umbriel_palette_at(0.25).rgb;
    vec3 color = mix(primary, secondary, t);

    // Preserve the native ring's rounded contour and antialiasing; the client
    // hole is cut out by the compositor.
    return vec4(color * ring, ring);
}
