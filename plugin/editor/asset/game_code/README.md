# Game code

The scripts of this project, built into one plugin, `game` (`../build/plugin/game.so`). The engine runs it with the
plugins `project.edp` names; the editor builds it again when a file here changes and reloads it while it runs.

| Folder | Language | A script is                                                                      |
|--------|----------|----------------------------------------------------------------------------------|
| `src/` | Edax     | a class with `@GLT::script::behaviour` that implements `GLT::script::script`      |
| `c/`   | C        | a struct and its hook functions, registered with `GLT_SCRIPT_CLASS`              |
| `cpp/` | C++      | a class derived from `glt::script`, described with `GLT_SCRIPT ... GLT_END`      |

New scripts come from the Content browser (`+` › Script). Attach them to entities in the Inspector (Scripts › Add
script); their editable fields show there and are saved with the entity.

`src/scripts.edh` imports every module of `src/` so `plugin.ed` sees their classes; the editor writes it before each
build. Building by hand (`edaxc build` here) after adding a module: add its import there.

Fields:

- editable (`@GLT::script::editable`, `GLT_FLAG_EDITABLE`, `GLT_EDITABLE`): shown in the Inspector, saved with the
  entity.
- persist (`@GLT::script::persist`, `GLT_FLAG_PERSIST`, `GLT_PERSIST`): kept when the code is reloaded.
- every other field starts from the class's defaults again after a reload.

Scripts talk to each other in every language: messages (`ctx.send`, `glt_send`), calls by name (`ctx.call`, `glt_call`),
values on an entity's board (`ctx.set_value`, `glt_set_number`), and typed access between Edax scripts
(`ctx.script<T>(entity)`, `GLT::script::ref<T>`). See the engine's `core/src/script/script.edh`,
`core/include/gluttony/script.h` and `script.hpp`.
