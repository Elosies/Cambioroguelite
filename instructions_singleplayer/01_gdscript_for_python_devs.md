# Chapter 1 — GDScript for Python Developers

GDScript was designed to feel like Python. This chapter gives you a translation table and
then explains the few Godot ideas that have **no Python equivalent**: nodes, scenes, signals and autoloads.

> The original course goes deeper into the Godot editor itself in
> [`../instructions/01_godot_and_gdscript_basics.md`](../instructions/01_godot_and_gdscript_basics.md).
> Read sections 1.1–1.3 there if you have never opened Godot.

## 1.1 Side by side

| Python | GDScript | Notes |
|---|---|---|
| `x = 5` | `var x = 5` | Every new variable needs `var`. |
| `x: int = 5` | `var x: int = 5` | Same type-hint idea… |
| — | `var x := 5` | …or `:=`, which infers the type from the value and locks it. |
| `MAX = 5` | `const MAX := 5` | Real constants. Reassigning one is an error. |
| `def f(a: int) -> str:` | `func f(a: int) -> String:` | |
| `None` | `null` | |
| `True / False` | `true / false` | |
| `and / or / not` | `and / or / not` | `&&` and `\|\|` also work. |
| `len(a)` | `a.size()` | Also `s.length()` for strings. |
| `x in a` | `x in a` or `a.has(x)` | |
| `a.append(x)` | `a.append(x)` | |
| `a.pop()` | `a.pop_back()` | |
| `a[-1]` | `a.back()` or `a[-1]` | |
| `a[1:3]` | `a.slice(1, 3)` | |
| `list(a)` (copy) | `a.duplicate()` | Use `duplicate(true)` for a deep copy. |
| `d.get(k, default)` | `d.get(k, default)` | |
| `d["k"]` | `d["k"]` or `d.k` | Dot access works on dictionaries. |
| `del d[k]` | `d.erase(k)` | |
| `[x*2 for x in a]` | `a.map(func(x): return x * 2)` | No list comprehensions. |
| `[x for x in a if x]` | `a.filter(func(x): return x != null)` | |
| `any(...)` | `a.any(func(o): return ...)` | |
| `for i in range(4):` | `for i in 4:` or `for i in range(4):` | |
| `f"{a} and {b}"` | `"%s and %d" % [a, b]` | `%`-formatting, like old Python. |
| `lambda: print(1)` | `func(): print(1)` | Lambdas can have several lines. |
| `functools.partial(f, a)` | `f.bind(a)` | It **appends** the bound args. |
| `match x:` (3.10) | `match x:` | Uses `_:` as the default case. |
| `class Foo(Base):` | the file itself + `extends Base` | **One script file = one class.** |
| `self.x` | `x` (or `self.x`) | `self.` is optional. |
| `__init__` | `_init()` | |
| `@staticmethod` | `static func` | |
| `import run_data` | nothing! | `class_name RunData` makes `RunData` global. |
| `random.Random(seed)` | `RandomNumberGenerator.new()` then `.seed = …` | |
| `json.dumps / pickle` | `var_to_str(x)` / `str_to_var(s)` | Chapter 7 |
| `assert` | `assert(...)` (debug builds only) | |

### Indentation

Blocks are indented with **tabs**. Mixing tabs and spaces is an error, just as in Python 3.

### Gotchas this project hit

```gdscript
var v := some_dict.x        # ERROR: can't infer the type from a Variant
var v: int = some_dict.x    # OK: say the type yourself

if a or b and c:            # warning: and/or precedence; add parentheses
if (a or b) and c:          # OK

const G := CambioGame       # not allowed
const G := preload("res://scripts/core/cambio_game.gd")   # OK, a short alias
```

Integer division works like `//` in Python when both sides are `int`: `7 / 2 == 3`.

## 1.2 One file = one class

In Python you might write:

```python
# cambio_ai.py
class CambioAI:
    def __init__(self, seat, skill):
        self.seat = seat
        self.skill = skill
```

The GDScript version is the whole file `scripts/run/cambio_ai.gd`:

```gdscript
extends RefCounted          # base class
class_name CambioAI         # global name: CambioAI.new(...) works everywhere

var seat := 0
var skill := 0.5

func _init(p_seat: int, p_skill: float) -> void:
	seat = p_seat
	skill = p_skill
```

You create one with `CambioAI.new(1, 0.6)` (Python: `CambioAI(1, 0.6)`).

## 1.3 Three kinds of objects

| Base class | Python analogy | Freed when | Used here for |
|---|---|---|---|
| `RefCounted` | a normal Python object | nothing references it any more | `CambioGame`, `CambioAI`, `RunData` |
| `Node` | an object that lives in a **tree** and gets callbacks every frame | you call `queue_free()` or its parent dies | `Run`, the screens, 3D things |
| `Resource` | a data file (`.tres`) | ref-counted | not used much |

**Rule of thumb for this game:** put pure logic in `RefCounted` classes. That logic can be tested
without opening a window. Only things that need frames, input or drawing are `Node`s.

## 1.4 Nodes and scenes

A Godot game is a **tree of nodes**. A **scene** (`.tscn`) is a saved branch of that tree.
Only one "current scene" is shown at a time. This game has four scenes:

```
boot.tscn  -> menu.tscn  -> run.tscn (hub)  <-> game.tscn (table)
```

Switching scenes:

```gdscript
get_tree().change_scene_to_file("res://scenes/run.tscn")
```

That call destroys the old scene and builds the new one. Anything that must **survive**
a scene change must live in an **autoload** (1.6).

This project builds most of its UI **in code** rather than in the editor. The scene files are tiny:
each is one root node with a script attached. Python developers usually find this easier to read and diff.
See `../instructions/00_START_HERE.md`, section "Why built in code".

## 1.5 Lifecycle callbacks

Godot calls these on a `Node` for you:

| Callback | When | Python analogy |
|---|---|---|
| `_init()` | the object is created | `__init__` |
| `_ready()` | the node and its children have entered the tree | "setup" |
| `_process(delta)` | every frame; `delta` = seconds since the last frame | the body of a `while True:` game loop |
| `_input(event)` / `_unhandled_input(event)` | mouse or keyboard input | event handler |

`Run._process(delta)` is where the AI opponents "think" (Chapter 8).

## 1.6 Signals = callbacks / observer pattern

```python
# Python: a hand-made observer
class Run:
    def __init__(self):
        self.listeners = []
    def on_changed(self, fn):
        self.listeners.append(fn)
    def _emit(self):
        for fn in self.listeners:
            fn()
```

```gdscript
# GDScript: built in
signal changed                       # declare it

changed.emit()                       # fire it (inside run.gd)

Run.changed.connect(_refresh)        # listen to it (inside run_screen.gd)
```

The `Run` autoload has three signals. Every screen listens to the ones it cares about:

```gdscript
signal game_updated                  # the table view changed -> game.gd redraws
signal error_message(text: String)   # show a toast
signal changed                       # run state changed -> run_screen.gd redraws
```

Buttons work the same way: `button.pressed.connect(func(): Run.reroll())`.

## 1.7 Autoloads = module-level singletons

In Python, `import run` gives every file the *same* module object. In Godot you register a script
as an **autoload** (Project Settings → Autoload, or in `project.godot`).
Godot then creates one node from it at startup, attaches it to the root, and makes it reachable by name from every script:

```ini
[autoload]
Run="*res://scripts/run/run.gd"
```

```gdscript
Run.new_run("ABC123")     # from anywhere
```

Autoloads survive scene changes. That is why the run state (`Run.s`) lives there.

## 1.8 `res://` and `user://`

* `res://` is your project folder. It is read-only in an exported game.
* `user://` is a writable folder per user (`%APPDATA%\Godot\app_userdata\Cambio\`).
  The save file `user://run.save`, `user://profile.cfg` and `user://settings.cfg` go here.

## 1.9 Static functions and constants as a "module"

`RunData` (Chapter 5) has no state. It only holds `const` dicts and `static func`s.
That is exactly like a Python `constants.py`:

```gdscript
Content.def("hourglass").price   # registry lookup (see scripts/content/)
RunData.turn_cap(3)                     # static function, no instance needed
```

## Check it works

Create `tests/hello.gd`:

```gdscript
extends SceneTree   # a script that IS the whole program, like `python hello.py`

func _init() -> void:
	var nums := [3, 1, 2]
	nums.sort()
	var doubled := nums.map(func(x): return x * 2)
	print("sorted %s doubled %s" % [nums, doubled])
	quit()
```

Run it:

```powershell
& $g --headless --path . --script res://tests/hello.gd
```

It should print `sorted [1, 2, 3] doubled [2, 4, 6]`. Delete the file afterwards.
