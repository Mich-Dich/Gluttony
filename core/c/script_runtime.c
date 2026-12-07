/* Collects the script classes of the game code's C and C++ files as the library is loaded (GLT_SCRIPT_CLASS and
 * GLT_SCRIPT register themselves here); the game plugin hands them to the engine when it is activated */
#include "gluttony/script.h"

#define GLT_MOST_CLASSES 1024

static const glt_script_class* glt_classes[GLT_MOST_CLASSES];
static uint32_t glt_class_count = 0;

void glt_register_class(const glt_script_class* script_class) {
    if (glt_class_count < GLT_MOST_CLASSES) {
        glt_classes[glt_class_count] = script_class;
        glt_class_count += 1;
    }
}

const glt_script_class* const* glt_script_classes(uint32_t* count) {
    *count = glt_class_count;
    return glt_classes;
}
