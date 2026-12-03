/* The plugin's C entry points to clusterlod.h (build.ed: import_c_headers). clodBuild's own callback takes the group by
   value, which an Edax function pointer can't; this one takes it by pointer. */
#ifndef GLT_MESH_OPTIMIZER_API_H
#define GLT_MESH_OPTIMIZER_API_H

#include <stddef.h>
#include <clusterlod.h>

typedef int (*glt_clod_output)(void* context, const clodGroup* group, const clodCluster* clusters,
    size_t cluster_count);

#ifdef __cplusplus
extern "C"
{
#endif

/* clodBuild with `output` called for every group, in sequence, on the calling thread */
void glt_clod_build(const clodConfig* config, const clodMesh* mesh, void* context, glt_clod_output output);

#ifdef __cplusplus
}
#endif

#endif
