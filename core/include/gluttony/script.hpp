// Gluttony scripting for C++: a script is a class derived from glt::script that overrides the hooks it needs, and
// GLT_SCRIPT ... GLT_END describes its fields and registers it when the game code is loaded. Any C++17 compiler.
//
//     struct door : glt::script {
//         float open_speed = 1.5f;
//         float opened = 0.0f;
//         glt::entity key;
//
//         void on_update(glt::context& ctx, float seconds) override {
//             opened = std::min(1.0f, opened + open_speed * seconds);
//         }
//
//         void on_message(glt::context& ctx, const glt::message& m) override {
//             if (auto hit = m.as<damage>()) { ... }
//         }
//     };
//
//     GLT_SCRIPT(door)
//         GLT_EDITABLE(open_speed)
//         GLT_EDITABLE(key)
//         GLT_PERSIST(opened)
//     GLT_END
//
// Messages are plain structs named once with GLT_MESSAGE(damage, "damage"): the same name as the Edax struct's
// @GLT::script::message_type (or its plain name), with the same fields in the same order.
#pragma once

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <new>
#include <optional>
#include <type_traits>

#include "script.h"

namespace glt {

    // An entity of the session
    struct entity {

        glt_entity id = glt_none();

        bool is_none() const { return glt_is_none(id); }
        bool operator==(const entity& other) const { return id.index == other.id.index && id.generation == other.id.generation; }
        bool operator!=(const entity& other) const { return !(*this == other); }
    };

    static_assert(sizeof(entity) == sizeof(glt_entity), "glt::entity is a glt_entity");


    struct vec2 { float x = 0, y = 0; };
    struct vec3 { float x = 0, y = 0, z = 0; };
    struct vec4 { float x = 0, y = 0, z = 0, w = 0; };
    struct quat { float x = 0, y = 0, z = 0, w = 1; };


    // The name a message type is known by in every language: GLT_MESSAGE(T, "name")
    template<typename T>
    struct message_name;


    // A message to the script (valid during on_message)
    class message {
    public:

        explicit message(const glt_message* m) : raw(m) {}

        bool is(const char* name) const { return glt_message_is(raw, name) != 0; }

        entity from() const { return entity{ glt_message_from(raw) }; }

        // The message as a T when it is one (its name and size fit)
        template<typename T>
        std::optional<T> as() const {
            static_assert(std::is_trivially_copyable<T>::value, "a message is plain data");
            if (!is(message_name<T>::value)) { return std::nullopt; }
            T out{};
            if (glt_message_data(raw, &out, sizeof(T)) != sizeof(T)) { return std::nullopt; }
            return out;
        }

    private:
        const glt_message* raw;
    };


    // A contact of the entity with another (valid during on_contact)
    class contact {
    public:

        explicit contact(const glt_contact* c) : raw(c) {}

        entity other() const { return entity{ glt_contact_other(raw) }; }
        bool began() const { return glt_contact_began(raw) != 0; }
        bool sensor() const { return glt_contact_sensor(raw) != 0; }
        vec3 normal() const { float n[3]; glt_contact_normal(raw, n); return vec3{ n[0], n[1], n[2] }; }

    private:
        const glt_contact* raw;
    };


    // A call by name into this script (valid during on_call)
    class call {
    public:

        explicit call(glt_call_request* c) : raw(c) {}

        template<typename T>
        std::optional<T> args() const {
            T out{};
            if (glt_call_args(raw, &out, sizeof(T)) != sizeof(T)) { return std::nullopt; }
            return out;
        }

        template<typename T>
        void reply(const T& value) { glt_call_reply(raw, &value, sizeof(T)); }

    private:
        glt_call_request* raw;
    };


    // What a hook gets: the entity, time, and what it can do with entities and other scripts (valid during the hook)
    class context {
    public:

        explicit context(glt_context* c) : raw(c) {}

        entity self() const { return entity{ glt_self(raw) }; }
        float seconds() const { return glt_seconds(raw); }
        double elapsed() const { return glt_elapsed(raw); }
        bool reloaded() const { return glt_reloaded(raw) != 0; }

        void sleep() { glt_sleep(raw); }
        void sleep_for(float seconds) { glt_sleep_for(raw, seconds); }
        void wake(entity e) { glt_wake(raw, e.id); }
        void disable_self() { glt_disable_self(raw); }

        bool alive(entity e) { return glt_alive(raw, e.id) != 0; }
        entity find(const char* name) { return entity{ glt_find(raw, name) }; }
        void destroy(entity e) { glt_destroy(raw, e.id); }
        vec3 position(entity e) { float p[3]; glt_position(raw, e.id, p); return vec3{ p[0], p[1], p[2] }; }
        void set_position(entity e, vec3 p) { glt_set_position(raw, e.id, p.x, p.y, p.z); }
        quat rotation(entity e) { float q[4]; glt_rotation(raw, e.id, q); return quat{ q[0], q[1], q[2], q[3] }; }
        void set_rotation(entity e, quat q) { glt_set_rotation(raw, e.id, q.x, q.y, q.z, q.w); }

        // The world's wind at `e` (m/s, gusts included; 0 without a wind); one set in place of the world's settings
        // (blowing to `direction` degrees from +x towards +z), and the settings' own again
        vec3 wind(entity e) { float w[3]; glt_wind(raw, e.id, w); return vec3{ w[0], w[1], w[2] }; }
        void set_wind(float direction, float speed) { glt_set_wind(raw, direction, speed); }
        void release_wind() { glt_release_wind(raw); }

        // Sends `value` to the scripts of `to` (none: every script), delivered at the start of the next pass
        template<typename T>
        void send(entity to, const T& value) {
            static_assert(std::is_trivially_copyable<T>::value, "a message is plain data");
            glt_send(raw, to.id, message_name<T>::value, &value, sizeof(T));
        }

        template<typename T>
        void broadcast(const T& value) { send(entity{}, value); }

        // Calls `method` of the script `script` of `e` with `args`; the reply as an R when there is one
        template<typename R, typename A>
        std::optional<R> call(entity e, const char* script, const char* method, const A& args) {
            R out{};
            if (glt_call(raw, e.id, script, method, &args, sizeof(A), &out, sizeof(R)) == 0) { return std::nullopt; }
            return out;
        }

        void set_number(entity e, const char* name, double value) { glt_set_number(raw, e.id, name, value); }
        double number(entity e, const char* name, double fallback = 0.0) { return glt_number(raw, e.id, name, fallback); }

        void log(const char* text) { glt_log(raw, 0, text); }
        void warn(const char* text) { glt_log(raw, 1, text); }
        void error(const char* text) { glt_log(raw, 2, text); }

    private:
        glt_context* raw;
    };


    // What a script derives from: every hook does nothing until it is overridden
    class script {
    public:

        virtual ~script() = default;

        virtual void on_start(context&) {}
        virtual void on_update(context&, float) {}
        virtual void on_contact(context&, const contact&) {}
        virtual void on_message(context&, const message&) {}
        virtual void on_stop(context&) {}

        // A call by name from another script: true when the method is this script's
        virtual bool on_call(context&, const char*, call&) { return false; }
    };


    // The field type of a member
    template<typename V>
    constexpr uint32_t field_type() {
        if constexpr (std::is_same<V, float>::value) { return GLT_F32; }
        else if constexpr (std::is_same<V, double>::value) { return GLT_F64; }
        else if constexpr (std::is_same<V, int32_t>::value) { return GLT_I32; }
        else if constexpr (std::is_same<V, uint32_t>::value) { return GLT_U32; }
        else if constexpr (std::is_same<V, bool>::value) { return GLT_BOOL; }
        else if constexpr (std::is_same<V, vec2>::value) { return GLT_VEC2; }
        else if constexpr (std::is_same<V, vec3>::value) { return GLT_VEC3; }
        else if constexpr (std::is_same<V, vec4>::value) { return GLT_VEC4; }
        else if constexpr (std::is_same<V, entity>::value || std::is_same<V, glt_entity>::value) { return GLT_ENTITY; }
        else if constexpr (std::is_array<V>::value && std::is_same<typename std::remove_extent<V>::type, char>::value) { return GLT_TEXT; }
        else { static_assert(sizeof(V) == 0, "a script field is float, double, int32_t, uint32_t, bool, glt::vec2/3/4, glt::entity or char[N]"); return 0; }
    }


    // The description GLT_SCRIPT fills
    template<typename T>
    struct describe;


    // The C class of T (GLT_SCRIPT's registration)
    template<typename T>
    struct registrar {

        static void init(void* self) { new (self) T(); }
        static void destroy(void* self) { static_cast<T*>(self)->~T(); }
        static void start(void* self, glt_context* c) { context ctx(c); static_cast<T*>(self)->on_start(ctx); }
        static void update(void* self, glt_context* c, float seconds) { context ctx(c); static_cast<T*>(self)->on_update(ctx, seconds); }
        static void touched(void* self, glt_context* c, const glt_contact* k) { context ctx(c); contact about(k); static_cast<T*>(self)->on_contact(ctx, about); }
        static void heard(void* self, glt_context* c, const glt_message* m) { context ctx(c); message about(m); static_cast<T*>(self)->on_message(ctx, about); }
        static void stop(void* self, glt_context* c) { context ctx(c); static_cast<T*>(self)->on_stop(ctx); }
        static int called(void* self, glt_context* c, const char* method, glt_call_request* k) {
            context ctx(c);
            call made(k);
            return static_cast<T*>(self)->on_call(ctx, method, made) ? 1 : 0;
        }

        registrar() {
            static glt_script_class made = {};
            made.name = describe<T>::name;
            made.size = static_cast<uint32_t>(sizeof(T));
            made.field_count = static_cast<uint32_t>(sizeof(describe<T>::fields) / sizeof(glt_field)) - 1;
            made.fields = describe<T>::fields;
            made.language = "C++";
            made.init = &init;
            made.start = &start;
            made.update = &update;
            made.contact = &touched;
            made.message = &heard;
            made.stop = &stop;
            made.call = &called;
            made.destroy = &destroy;
            glt_register_class(&made);
        }
    };

}

#define GLT_MESSAGE(type_, name_) template<> struct glt::message_name<type_> { static constexpr const char* value = name_; };

// The member offsets of a polymorphic class: offsetof works with GCC and Clang (the warning is about portability)
#if defined(__GNUC__)
#define GLT_OFFSET_BEGIN _Pragma("GCC diagnostic push") _Pragma("GCC diagnostic ignored \"-Winvalid-offsetof\"")
#define GLT_OFFSET_END _Pragma("GCC diagnostic pop")
#else
#define GLT_OFFSET_BEGIN
#define GLT_OFFSET_END
#endif

#define GLT_SCRIPT(type_) \
    GLT_OFFSET_BEGIN \
    template<> struct glt::describe<type_> { \
        using T = type_; \
        static constexpr const char* name = #type_; \
        static inline const glt_field fields[] = {

#define GLT_SCRIPT_FIELD(member_, flags_, min_, max_) \
            { #member_, glt::field_type<decltype(T::member_)>(), (flags_), (uint32_t)offsetof(T, member_), \
              (uint32_t)sizeof(T::member_), (min_), (max_), 0.0f, 0u },

#define GLT_EDITABLE(member_) GLT_SCRIPT_FIELD(member_, GLT_FLAG_EDITABLE, 0.0f, 0.0f)
#define GLT_EDITABLE_RANGE(member_, min_, max_) GLT_SCRIPT_FIELD(member_, GLT_FLAG_EDITABLE, (min_), (max_))
#define GLT_PERSIST(member_) GLT_SCRIPT_FIELD(member_, GLT_FLAG_PERSIST, 0.0f, 0.0f)
#define GLT_EDITABLE_PERSIST(member_) GLT_SCRIPT_FIELD(member_, GLT_FLAG_EDITABLE | GLT_FLAG_PERSIST, 0.0f, 0.0f)

#define GLT_END \
            { nullptr, 0u, 0u, 0u, 0u, 0.0f, 0.0f, 0.0f, 0u } \
        }; \
        static inline const glt::registrar<T> registered{}; \
    }; \
    GLT_OFFSET_END
