#include <meshoptimizer.h>
#define CLUSTERLOD_IMPLEMENTATION
#include <clusterlod.h>
#include "mesh_optimizer_api.h"

namespace {

    struct forward {
        void* context;
        glt_clod_output output;
    };

    int forward_group(void* context, clodGroup group, const clodCluster* clusters, size_t cluster_count) {
        forward* f = static_cast<forward*>(context);
        return f->output(f->context, &group, clusters, cluster_count);
    }
}

extern "C" void glt_clod_build(const clodConfig* config, const clodMesh* mesh, void* context, glt_clod_output output) {
    forward f{ context, output };
    clodBuild(*config, *mesh, &f, &forward_group);
}
