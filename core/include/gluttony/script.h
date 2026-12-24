/*
 * Gluttony scripting for C (C++ scripts use script.hpp, which builds on this).
 *
 * A script is a struct of its fields plus functions for the hooks it needs. GLT_SCRIPT_CLASS registers it when the
 * game code is loaded; the engine makes one zeroed instance per entity that attaches the script by name, calls `init`,
 * then the hooks while the session simulates.
 *
 *     typedef struct { float speed; float travelled; } drifter;
 *
 *     static void drifter_update(void* self, glt_context* ctx, float seconds) {
 *         drifter* d = (drifter*)self;
 *         float at[3];
 *         glt_position(ctx, glt_self(ctx), at);
 *         glt_set_position(ctx, glt_self(ctx), at[0] + d->speed * seconds, at[1], at[2]);
 *         d->travelled += d->speed * seconds;
 *     }
 *
 *     static const glt_field drifter_fields[] = {
 *         GLT_FIELD(drifter, speed, GLT_F32, GLT_FLAG_EDITABLE),
 *         GLT_FIELD(drifter, travelled, GLT_F32, GLT_FLAG_PERSIST),
 *     };
 *     GLT_SCRIPT_CLASS(drifter, drifter_fields, .update = drifter_update);
 *
 * Fields marked GLT_FLAG_EDITABLE show in the editor's Inspector and are saved with the entity; GLT_FLAG_PERSIST fields keep their
 * values when the game code is built again and reloaded. Messages are plain structs copied as bytes and known by name
 * in every language (an Edax @GLT::script::message_type struct with the same fields reads them).
 */
#ifndef GLUTTONY_SCRIPT_H
#define GLUTTONY_SCRIPT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* An entity of the session (index and generation); `index == UINT32_MAX` is none */
typedef struct glt_entity {
    uint32_t index;
    uint32_t generation;
} glt_entity;

/* What a hook gets: valid during the hook only */
typedef struct glt_context glt_context;
typedef struct glt_message glt_message;
typedef struct glt_contact glt_contact;
typedef struct glt_call_request glt_call_request;

/* Field types */
enum {
    GLT_F32 = 0,
    GLT_F64 = 1,
    GLT_I32 = 2,
    GLT_U32 = 3,
    GLT_BOOL = 4,       /* one byte: 0 or 1 */
    GLT_VEC2 = 5,       /* float[2] */
    GLT_VEC3 = 6,       /* float[3] */
    GLT_VEC4 = 7,       /* float[4] */
    GLT_TEXT = 8,       /* char[N], NUL terminated: the field's size is its room */
    GLT_ENTITY = 9,     /* glt_entity */
};

/* Field flags */
#define GLT_FLAG_EDITABLE 1u
#define GLT_FLAG_PERSIST 2u

/* A field the engine reads and writes: shown in the Inspector (GLT_FLAG_EDITABLE), kept across reloads (GLT_FLAG_PERSIST) */
typedef struct glt_field {
    const char* name;
    uint32_t type;
    uint32_t flags;
    uint32_t offset;
    uint32_t size;
    float min;          /* min == max: no range */
    float max;
    float step;         /* 0: the Inspector's default */
    uint32_t unused;
} glt_field;

#define GLT_FIELD(type_, member_, field_type_, flags_) \
    { #member_, (field_type_), (flags_), (uint32_t)offsetof(type_, member_), (uint32_t)sizeof(((type_*)0)->member_), 0.0f, 0.0f, 0.0f, 0u }

#define GLT_FIELD_RANGE(type_, member_, field_type_, flags_, min_, max_) \
    { #member_, (field_type_), (flags_), (uint32_t)offsetof(type_, member_), (uint32_t)sizeof(((type_*)0)->member_), (min_), (max_), 0.0f, 0u }

/* A script class: the name entities attach it by, the size of an instance, its fields and its hooks (any may be NULL) */
typedef struct glt_script_class {
    const char* name;
    uint32_t size;
    uint32_t field_count;
    const glt_field* fields;
    const char* language;                                                       /* NULL: "C" */
    void (*init)(void* self);                                                   /* after zeroing */
    void (*start)(void* self, glt_context* ctx);                                /* glt_reloaded(ctx): after a reload */
    void (*update)(void* self, glt_context* ctx, float seconds);
    void (*contact)(void* self, glt_context* ctx, const glt_contact* contact);
    void (*message)(void* self, glt_context* ctx, const glt_message* message);
    void (*stop)(void* self, glt_context* ctx);
    int (*call)(void* self, glt_context* ctx, const char* method, glt_call_request* call);   /* 1: it has the method */
    void (*destroy)(void* self);                                                /* before the memory is freed */
} glt_script_class;

/* Registers a class when the library is loaded (script_runtime.c collects them for the game plugin) */
void glt_register_class(const glt_script_class* script_class);
const glt_script_class* const* glt_script_classes(uint32_t* count);

#define GLT_SCRIPT_CLASS(type_, fields_, ...) \
    static const glt_script_class type_##_glt_class = { \
        .name = #type_, .size = (uint32_t)sizeof(type_), .field_count = (uint32_t)(sizeof(fields_) / sizeof((fields_)[0])), \
        .fields = (fields_), __VA_ARGS__ }; \
    __attribute__((constructor)) static void type_##_glt_register(void) { glt_register_class(&type_##_glt_class); }

/* A class without editable or persistent fields */
#define GLT_SCRIPT_CLASS_NO_FIELDS(type_, ...) \
    static const glt_script_class type_##_glt_class = { .name = #type_, .size = (uint32_t)sizeof(type_), __VA_ARGS__ }; \
    __attribute__((constructor)) static void type_##_glt_register(void) { glt_register_class(&type_##_glt_class); }

/* ---- the running script ---- */
glt_entity glt_self(glt_context* ctx);
float glt_seconds(glt_context* ctx);                                             /* this pass's simulated seconds */
double glt_elapsed(glt_context* ctx);                                            /* since the session started */
int glt_reloaded(glt_context* ctx);
void glt_sleep(glt_context* ctx);                                                /* no updates until woken */
void glt_sleep_for(glt_context* ctx, float seconds);
void glt_wake(glt_context* ctx, glt_entity entity);                              /* the scripts of `entity` */
void glt_disable_self(glt_context* ctx);

/* ---- entities ---- */
int glt_alive(glt_context* ctx, glt_entity entity);
glt_entity glt_find(glt_context* ctx, const char* name);                         /* by its name; none: index UINT32_MAX */
void glt_destroy(glt_context* ctx, glt_entity entity);                           /* at the end of the pass */
void glt_position(glt_context* ctx, glt_entity entity, float out[3]);
void glt_set_position(glt_context* ctx, glt_entity entity, float x, float y, float z);
void glt_rotation(glt_context* ctx, glt_entity entity, float out[4]);            /* quaternion x, y, z, w */
void glt_set_rotation(glt_context* ctx, glt_entity entity, float x, float y, float z, float w);

/* ---- the world's wind (GLT::wind) ---- */
void glt_wind(glt_context* ctx, glt_entity entity, float out[3]);                /* at the entity, m/s, gusts included; 0: no wind */
void glt_set_wind(glt_context* ctx, float direction, float speed);               /* blows to degrees from +x towards +z, m/s */
void glt_release_wind(glt_context* ctx);                                         /* the world's own settings count again */

/* ---- messages: plain structs known by name, delivered at the start of the next pass ---- */
void glt_send(glt_context* ctx, glt_entity to, const char* name, const void* data, uint32_t size);   /* to none: everyone */
int glt_message_is(const glt_message* message, const char* name);
uint32_t glt_message_data(const glt_message* message, void* out, uint32_t room);  /* copies; returns its size */
glt_entity glt_message_from(const glt_message* message);

/* ---- contacts ---- */
glt_entity glt_contact_other(const glt_contact* contact);
int glt_contact_began(const glt_contact* contact);                               /* 0: they stopped touching */
int glt_contact_sensor(const glt_contact* contact);
void glt_contact_normal(const glt_contact* contact, float out[3]);              /* from self towards the other */

/* ---- calls by name into another script (any language); 1 when it has the script and the method ---- */
int glt_call(glt_context* ctx, glt_entity entity, const char* script, const char* method, const void* args,
    uint32_t args_size, void* reply, uint32_t reply_room);
uint32_t glt_call_args(const glt_call_request* call, void* out, uint32_t room);          /* in the called method */
void glt_call_reply(glt_call_request* call, const void* data, uint32_t size);

/* ---- the per-entity board of values every language shares ---- */
void glt_set_number(glt_context* ctx, glt_entity entity, const char* name, double value);
double glt_number(glt_context* ctx, glt_entity entity, const char* name, double fallback);

/* ---- the engine's log: level 0 info, 1 warning, 2 error ---- */
void glt_log(glt_context* ctx, int level, const char* text);

static inline glt_entity glt_none(void) { glt_entity e = { UINT32_MAX, 0u }; return e; }
static inline int glt_is_none(glt_entity e) { return e.index == UINT32_MAX; }

#ifdef __cplusplus
}
#endif

#endif
