#!/usr/bin/env python3
"""Rewrites an old .gpgraph (containers, no step lines) into the step-line form: a start node, a white line through the
step nodes in data order, for_each containers flattened (input 0 -> element, input 1 -> the loop's source, the body's
output -> add_to_results, the container's result -> output 3). Math nodes written with an operation get the formula that
does the same (operation = "divide" -> formula = "a / b"). Loops that collected with add_to_results keep what they make in a
local variable instead: add_to_results becomes set_variable (append in a for_each), a for_each's results and a while's
current become get_variable nodes, and a while's source is set into the variable before the loop. A graph already in
the step-line form only gets the last two."""
import re, sys

PURE = {"number", "integer", "vector", "split", "math", "vector_math", "vector_measure", "compare", "choose", "random",
        "random_vector", "input"}

def parse(text):
    header, nodes, links, rest, params = [], [], [], [], []
    lines = text.split("\n")
    i = 0
    graph_block = []
    while i < len(lines):
        l = lines[i]; s = l.strip()
        if not nodes and not graph_block and not params and (s == "" or s.startswith("//")) and not s.startswith("procedural_graph"):
            header.append(l); i += 1; continue
        if s.startswith("procedural_graph"):
            j = i
            while lines[j].strip() != "}": j += 1
            graph_block = lines[i:j+1]; i = j + 1; continue
        if s.startswith("parameter "):
            j = i
            while lines[j].strip() != "}": j += 1
            params.append("\n".join(lines[i:j+1])); i = j + 1; continue
        if s.startswith("node "):
            m = re.match(r'node (\d+) (\w+) at \(([-\d.]+), ([-\d.]+)\)( in (\d+))?( called "([^"]*)")? \{', s)
            assert m, s
            n = {"id": int(m.group(1)), "kind": m.group(2), "x": float(m.group(3)), "y": float(m.group(4)),
                 "parent": int(m.group(6)) if m.group(6) else 0, "label": m.group(8), "settings": []}
            j = i + 1
            while lines[j].strip() != "}":
                n["settings"].append(lines[j].strip()); j += 1
            nodes.append(n); i = j + 1; continue
        if s.startswith("link "):
            m = re.match(r'link (\d+) -> (\d+)\.(\w+);', s)
            assert m, s
            links.append({"from": int(m.group(1)), "out": 0, "to": int(m.group(2)), "end": m.group(3)}); i += 1; continue
        if s:
            rest.append(l)
        i += 1
    return header, graph_block, params, nodes, links

def topo(ids, links):
    deps = {i: set() for i in ids}
    for l in links:
        if l["from"] in deps and l["to"] in deps: deps[l["to"]].add(l["from"])
    order, done = [], set()
    def visit(i):
        if i in done: return
        done.add(i)
        for d in sorted(deps[i]): visit(d)
        order.append(i)
    for i in sorted(ids, key=lambda k: k): visit(i)
    return order

def convert(text):
    header, graph_block, params, nodes, links = parse(text)
    byid = {n["id"]: n for n in nodes}
    next_id = max(byid) + 1
    steps = []
    def is_pure(n): return n["kind"] in PURE
    # flatten for_each containers (one level at a time, outermost first)
    for c in [n for n in nodes if n["kind"] == "for_each"]:
        body = [n for n in nodes if n["parent"] == c["id"]]
        src = [l for l in links if l["to"] == c["id"] and l["end"] == "0"]
        c["settings"] = [s for s in c["settings"] if not s.startswith("feedback")]
        for n in body:
            n["parent"] = c["parent"]
            n["x"] += c["x"] + 280; n["y"] += c["y"] + 200
        for inp in [n for n in body if n["kind"] == "input"]:
            idx = 0
            for s in inp["settings"]:
                if s.startswith("index"): idx = int(s.split("=")[1].strip(" ;"))
            for l in links:
                if l["from"] == inp["id"]:
                    if idx == 0: l["from"], l["out"] = c["id"], 0
                    elif src: l["from"], l["out"] = src[0]["from"], src[0]["out"]
            nodes.remove(inp); del byid[inp["id"]]
        for o in [n for n in body if n["kind"] == "output"]:
            o["kind"] = "add_to_results"
        for l in links:
            if l["from"] == c["id"] and byid.get(l["to"], {}).get("parent", -1) == c["parent"] and l["to"] not in [b["id"] for b in body]:
                l["out"] = 3
        c["body"] = [n["id"] for n in body if n["id"] in byid]
    # step lines: per loop body, then the top level
    def line_of(ids):
        order = topo(ids, links)
        return [i for i in order if not is_pure(byid[i])]
    loops = [n for n in nodes if n["kind"] == "for_each"]
    in_body = set()
    for c in loops: in_body |= set(c["body"])
    for c in loops:
        line = line_of([i for i in c["body"] if not any(i in d["body"] for d in loops if d is not c and d["id"] in c["body"])])
        ends = [i for i in line if byid[i]["kind"] == "add_to_results"]
        line = [i for i in line if byid[i]["kind"] != "add_to_results"] + ends
        prev, out = c["id"], 0
        for i in line:
            steps.append((prev, out, i)); prev, out = i, 0
    top = line_of([n["id"] for n in nodes if n["id"] not in in_body])
    outs = [i for i in top if byid[i]["kind"] == "output"]
    top = [i for i in top if byid[i]["kind"] != "output"] + outs
    start = next_id; next_id += 1
    first = byid[top[0]] if top else {"x": 0, "y": 0}
    nodes.insert(0, {"id": start, "kind": "start", "x": first["x"] - 260, "y": first["y"], "parent": 0, "label": None, "settings": []})
    prev, out = start, 0
    for i in top:
        steps.append((prev, out, i))
        prev, out = i, (1 if byid[i]["kind"] == "for_each" else 0)
    # layout: the top line left to right, a loop's body under it, data nodes above what reads them
    pos = {}
    nexts = {}
    for (a, o, b) in steps: nexts[(a, o)] = b
    def place_line(first, x, y):
        cur = first
        while cur is not None:
            pos[cur] = (x, y)
            n = byid[cur] if cur in byid else None
            if n is not None and n["kind"] == "for_each":
                body = nexts.get((cur, 0))
                end_x = place_line(body, x + 300, y + 460) if body is not None else x
                x = max(x + 300, end_x)
                cur = nexts.get((cur, 1))
            else:
                x += 300
                cur = nexts.get((cur, 0))
        return x
    place_line(start, 0, 0)
    stacked = {}
    for n in nodes:
        if n["id"] in pos: continue
        readers = [l["to"] for l in links if l["from"] == n["id"] and l["to"] in pos]
        if readers:
            rx, ry = pos[readers[0]]
            k = stacked.get(readers[0], 0); stacked[readers[0]] = k + 1
            pos[n["id"]] = (rx - 40, ry - 200 - 170 * k)
    for n in nodes:
        if n["id"] in pos: n["x"], n["y"] = pos[n["id"]]
    # write
    t = "\n".join(header).rstrip("\n") + "\n" if header else ""
    gb = "\n".join(graph_block) + "\n"
    t += gb
    for p in params: t += p + "\n"
    for n in nodes:
        lab = f' called "{n["label"]}"' if n["label"] else ""
        t += f'node {n["id"]} {n["kind"]} at ({n["x"]:g}, {n["y"]:g}){lab} {{\n'
        for s in n["settings"]: t += f"    {s}\n"
        t += "}\n"
    for (a, o, b) in steps:
        t += f"step {a} -> {b};\n" if o == 0 else f"step {a}.{o} -> {b};\n"
    for l in links:
        fr = f'{l["from"]}' if l["out"] == 0 else f'{l["from"]}.{l["out"]}'
        t += f'link {fr} -> {l["to"]}.{l["end"]};\n'
    return t

FORMULAS = {"add": "a + b", "subtract": "a - b", "multiply": "a * b", "divide": "a / b", "power": "pow(a, b)",
            "modulo": "a % b", "minimum": "min(a, b)", "maximum": "max(a, b)", "sine": "sin(a)", "cosine": "cos(a)",
            "tangent": "tan(a)", "absolute": "abs(a)", "floor": "floor(a)", "ceiling": "ceil(a)", "round": "round(a)",
            "square_root": "sqrt(a)", "clamp": "clamp(a, min(b, c), max(b, c))", "mix": "lerp(a, b, c)",
            "snap": "round(a / b) * b"}

def math_formulas(text):
    out, in_math = [], False
    for l in text.split("\n"):
        s = l.strip()
        if s.startswith("node "):
            in_math = re.match(r'node \d+ math ', s) is not None
        elif s == "}":
            in_math = False
        elif in_math and s.startswith("operation"):
            op = s.split("=", 1)[1].strip(" ;").strip('"')
            l = l[:len(l) - len(l.lstrip())] + f'formula = "{FORMULAS.get(op, "a + b")}";'
        out.append(l)
    return "\n".join(out)

def slug(text):
    out = re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")
    return out if out and not out[0].isdigit() else "loop_" + out

def results_to_variables(text):
    lines = text.split("\n")
    nodes, order, steps, links, other = {}, [], [], [], []
    i = 0
    head = []
    while i < len(lines):
        l = lines[i]; s = l.strip()
        m = re.match(r'node (\d+) (\w+) at \(([-\d.]+), ([-\d.]+)\)( called "([^"]*)")? \{', s)
        if m:
            n = {"id": int(m.group(1)), "kind": m.group(2), "x": float(m.group(3)), "y": float(m.group(4)), "label": m.group(6), "settings": []}
            j = i + 1
            while lines[j].strip() != "}":
                n["settings"].append(lines[j].strip()); j += 1
            nodes[n["id"]] = n; order.append(n["id"]); i = j + 1; continue
        m = re.match(r'step (\d+)(\.(\d+))? -> (\d+);', s)
        if m:
            steps.append([int(m.group(1)), int(m.group(3) or 0), int(m.group(4))]); i += 1; continue
        m = re.match(r'link (\d+)(\.(\d+))? -> (\d+)\.(\w+);', s)
        if m:
            links.append([int(m.group(1)), int(m.group(3) or 0), int(m.group(4)), m.group(5)]); i += 1; continue
        if s.startswith("comment "):
            other.append(l); i += 1; continue
        if not nodes:
            head.append(l)
        i += 1
    adds = [k for k in order if nodes[k]["kind"] == "add_to_results"]
    if not adds:
        return text
    next_id = max(list(nodes) + [int(re.match(r'comment (\d+)', c.strip()).group(1)) for c in other]) + 1
    def into(k):
        for st in steps:
            if st[2] == k: return st
        return None
    variables, taken = [], set()
    done_loops = {}
    for a in adds:
        # the loop whose body the add_to_results is on
        k, loop = a, None
        while True:
            st = into(k)
            if st is None: break
            if nodes[st[0]]["kind"] in ("for_each", "while") and st[1] == 0:
                loop = st[0]; break
            k = st[0]
        if loop is None: continue
        L = nodes[loop]
        if loop not in done_loops:
            name = slug(L["label"] or f"loop {loop}") + ("_results" if L["kind"] == "for_each" else "_current")
            while name in taken: name += "_"
            taken.add(name); variables.append(name)
            done_loops[loop] = name
            get = {"id": next_id, "kind": "get_variable", "x": L["x"] + 40, "y": L["y"] + 330, "label": None, "settings": [f'variable = "{name}";']}
            next_id += 1
            nodes[get["id"]] = get; order.append(get["id"])
            if L["kind"] == "for_each":
                for ln in links:
                    if ln[0] == loop and ln[1] == 3: ln[0], ln[1] = get["id"], 0
            else:
                # a while: its current is the variable; what came in is set into it before the loop
                for ln in links:
                    if ln[0] == loop and ln[1] == 0: ln[0], ln[1] = get["id"], 0
                    elif ln[0] == loop and ln[1] == 1: ln[1] = 0
                first = {"id": next_id, "kind": "set_variable", "x": L["x"] - 40, "y": L["y"] - 200, "label": None, "settings": [f'variable = "{name}";']}
                next_id += 1
                nodes[first["id"]] = first; order.append(first["id"])
                for st in steps:
                    if st[2] == loop: st[2] = first["id"]
                steps.append([first["id"], 0, loop])
                for ln in links:
                    if ln[2] == loop and ln[3] == "0": ln[2] = first["id"]
                links.append([get["id"], 0, loop, "0"])
        A = nodes[a]
        A["kind"] = "set_variable"
        A["settings"] = [f'variable = "{done_loops[loop]}";'] + (["append = true;"] if L["kind"] == "for_each" else [])
    out = []
    # the head up to the first node, the variables after the parameters
    out.extend(h for h in head if h != "")
    for name in variables:
        out.append(f"variable {name} {{\n    kind = geometry;\n}}")
    def num(v): return str(int(v)) if v == int(v) else str(v)
    for k in order:
        n = nodes[k]
        called = f' called "{n["label"]}"' if n["label"] else ""
        out.append(f'node {n["id"]} {n["kind"]} at ({num(n["x"])}, {num(n["y"])}){called} {{')
        for st in n["settings"]: out.append(f"    {st}")
        out.append("}")
    for st in steps:
        out.append(f"step {st[0]} -> {st[2]};" if st[1] == 0 else f"step {st[0]}.{st[1]} -> {st[2]};")
    for ln in links:
        fr = f"{ln[0]}" if ln[1] == 0 else f"{ln[0]}.{ln[1]}"
        out.append(f"link {fr} -> {ln[2]}.{ln[3]};")
    out.extend(other)
    return "\n".join(out) + "\n"

if __name__ == "__main__":
    for path in sys.argv[1:]:
        text = open(path).read()
        changed = text if "\nstep " in text else convert(text)
        changed = results_to_variables(math_formulas(changed))
        if changed != text:
            open(path, "w").write(changed)
            print("converted", path)
