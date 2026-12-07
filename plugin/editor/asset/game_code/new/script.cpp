#include "gluttony/script.hpp"

// {{name}}: attach it to an entity in the Inspector (Scripts > Add script)
struct {{name}} : glt::script {
    float speed = 1.0f;         // shown in the Inspector, saved with the entity
    float travelled = 0.0f;     // kept when the code is built again and reloaded

    void on_update(glt::context& ctx, float seconds) override {
        (void)ctx;
        travelled += speed * seconds;
    }

    void on_contact(glt::context& ctx, const glt::contact& c) override {
        (void)ctx;
        (void)c;
    }
};

GLT_SCRIPT({{name}})
    GLT_EDITABLE_RANGE(speed, 0.0f, 10.0f)
    GLT_PERSIST(travelled)
GLT_END
