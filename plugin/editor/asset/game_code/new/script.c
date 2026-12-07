#include "gluttony/script.h"

/* {{name}}: attach it to an entity in the Inspector (Scripts > Add script) */
typedef struct {
    float speed;        /* shown in the Inspector, saved with the entity */
    float travelled;    /* kept when the code is built again and reloaded */
} {{name}};

static void {{name}}_init(void* self) {
    {{name}}* s = ({{name}}*)self;
    s->speed = 1.0f;
}

static void {{name}}_update(void* self, glt_context* ctx, float seconds) {
    {{name}}* s = ({{name}}*)self;
    (void)ctx;
    s->travelled += s->speed * seconds;
}

static void {{name}}_contact(void* self, glt_context* ctx, const glt_contact* contact) {
    (void)self;
    (void)ctx;
    (void)contact;
}

static const glt_field {{name}}_fields[] = {
    GLT_FIELD_RANGE({{name}}, speed, GLT_F32, GLT_FLAG_EDITABLE, 0.0f, 10.0f),
    GLT_FIELD({{name}}, travelled, GLT_F32, GLT_FLAG_PERSIST),
};
GLT_SCRIPT_CLASS({{name}}, {{name}}_fields, .init = {{name}}_init, .update = {{name}}_update, .contact = {{name}}_contact);
