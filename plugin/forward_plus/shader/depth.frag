// The depth prepass writes only depth; a masked material leaves holes where its opacity is under the cutoff.

void main() {
#ifdef MATERIAL_BLEND_MASKED
    vec3 n;
    surface_output o = evaluate_surface(n);
    if (o.opacity < this_instance().alpha_cutoff) {
        discard;
    }
#endif
}
