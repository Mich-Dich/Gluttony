#!/usr/bin/env python3
"""Rewrites a .gpgraph of the step-line form into the typed form:

- parameters and local variables get a type in place of a kind (number -> f32, integer -> i32, boolean/truth -> bool,
  vec3/vector -> vec3<f32>, text -> string, geometry stays);
- a set_variable that appended gets what it added built in front of it: a geometry variable a merge of the variable and
  the piece, a value variable its value added to $variable (a linked one through a math node);
- a for_each over "count" becomes a for (what read its element reads the loop's source);
- vector_math and vector_measure become math nodes with the formula that does the same;
- a boolean's "intersection" is intersect, a polyline's points are a list;
- a split node becomes links from that part of the vector (a split pin), its length a math node.

Usage: graph_to_typed.py file.gpgraph ...   (each file is rewritten in place)"""
import re, sys

PARAMETER_TYPES = {"number": "f32", "integer": "i32", "boolean": "bool", "vec2": "vec2<f32>", "vec3": "vec3<f32>",
                   "vec4": "vec4<f32>", "text": "string"}
VARIABLE_TYPES = {"number": "f32", "integer": "i32", "truth": "bool", "vector": "vec3<f32>", "text": "string",
                  "geometry": "geometry", "curve": "curve", "points": "points", "field": "field"}
GEOMETRY = {"geometry", "curve", "points", "field"}
VECTOR_FORMULAS = {"add": "a + b", "subtract": "a - b", "multiply": "a * b", "scale": "a * factor", "cross": "cross(a, b)",
                   "normalize": "normalize(a)", "mix": "lerp(a, b, factor)", "minimum": "min(a, b)", "maximum": "max(a, b)",
                   "rotate_y": "rotate_y(a, factor)"}
MEASURE_FORMULAS = {"length": "length(a)", "distance": "distance(a, b)", "dot": "dot(a, b)"}


def unquoted(text):
    t = text.strip()
    return t[1:-1] if len(t) >= 2 and t[0] == '"' and t[-1] == '"' else t


class Graph:
    def __init__(self, text):
        self.head, self.blocks, self.nodes, self.steps, self.links, self.tail = [], [], [], [], [], []
        lines = text.split("\n")
        i = 0
        while i < len(lines):
            s = lines[i].strip()
            if s.startswith("node "):
                m = re.match(r'node (\d+) (\w+) at \(([-\d.]+), ([-\d.]+)\)(.*)\{', s)
                assert m, s
                node = {"id": int(m.group(1)), "kind": m.group(2), "x": float(m.group(3)), "y": float(m.group(4)),
                        "rest": m.group(5).strip(), "settings": []}
                i += 1
                while lines[i].strip() != "}":
                    entry = lines[i].strip().rstrip(";")
                    name, _, value = entry.partition("=")
                    node["settings"].append([name.strip(), value.strip()])
                    i += 1
                self.nodes.append(node)
            elif s.startswith("step "):
                m = re.match(r'step (\d+)(?:\.(\d+))? -> (\d+);', s)
                assert m, s
                self.steps.append([int(m.group(1)), int(m.group(2) or 0), int(m.group(3))])
            elif s.startswith("link "):
                m = re.match(r'link (\d+)(?:\.(\d+))?(?:\.([xyzw]))? -> (\d+)\.([\w.]+);', s)
                assert m, s
                self.links.append([int(m.group(1)), int(m.group(2) or 0), int(m.group(4)), m.group(5), m.group(3) or ""])
            elif s.startswith("parameter ") or s.startswith("variable ") or s.startswith("procedural_graph"):
                block = [lines[i]]
                while lines[i].strip() != "}":
                    i += 1
                    block.append(lines[i])
                self.blocks.append(block)
            elif not self.blocks and not self.nodes:
                self.head.append(lines[i])
            elif s:
                self.tail.append(lines[i])
            i += 1
        self.next_id = max([n["id"] for n in self.nodes] + [0]) + 1

    def setting(self, node, name):
        for s in node["settings"]:
            if s[0] == name:
                return s[1]
        return None

    def drop(self, node, name):
        node["settings"] = [s for s in node["settings"] if s[0] != name]

    def put(self, node, name, value):
        for s in node["settings"]:
            if s[0] == name:
                s[1] = value
                return
        node["settings"].append([name, value])

    def add(self, kind, x, y, settings, rest=""):
        node = {"id": self.next_id, "kind": kind, "x": x, "y": y, "rest": rest, "settings": [list(s) for s in settings]}
        self.next_id += 1
        self.nodes.append(node)
        return node

    def variable_types(self):
        out = {}
        for block in self.blocks:
            first = block[0].strip()
            if not first.startswith("variable "):
                continue
            name = first.split()[1]
            for line in block[1:]:
                key, _, value = line.strip().rstrip(";").partition("=")
                if key.strip() in ("kind", "type"):
                    out[name] = value.strip()
        return out

    def write(self):
        out = list(self.head)
        for block in self.blocks:
            out.extend(block)
        for n in self.nodes:
            rest = (" " + n["rest"]) if n["rest"] else ""
            out.append("node %d %s at (%g, %g)%s {" % (n["id"], n["kind"], n["x"], n["y"], rest))
            for name, value in n["settings"]:
                out.append("    %s = %s;" % (name, value))
            out.append("}")
        for a, k, b in self.steps:
            out.append("step %d%s -> %d;" % (a, (".%d" % k) if k else "", b))
        for a, k, b, end, part in self.links:
            source = "%d.%d.%s" % (a, k, part) if part else "%d%s" % (a, (".%d" % k) if k else "")
            out.append("link %s -> %d.%s;" % (source, b, end))
        out.extend(self.tail)
        return "\n".join(out) + "\n"


def typed(text):
    g = Graph(text)
    # types in place of kinds
    for block in g.blocks:
        first = block[0].strip()
        table = PARAMETER_TYPES if first.startswith("parameter ") else VARIABLE_TYPES if first.startswith("variable ") else None
        if table is None:
            continue
        for i in range(1, len(block)):
            m = re.match(r'(\s*)kind = (\w+);', block[i])
            if m and m.group(2) in table:
                block[i] = "%stype = %s;" % (m.group(1), table[m.group(2)])
    kinds = g.variable_types()
    for n in list(g.nodes):
        kind = n["kind"]
        if kind == "set_variable" and (g.setting(n, "append") or "").strip() == "true":
            name = unquoted(g.setting(n, "variable") or "")
            g.drop(n, "append")
            if kinds.get(name, "geometry") in GEOMETRY:
                read = g.add("get_variable", n["x"] - 300, n["y"] + 140, [["variable", '"%s"' % name]])
                merge = g.add("merge", n["x"], n["y"], [])
                n["x"] += 300
                pieces = [l for l in g.links if l[2] == n["id"] and l[3] == "0"]
                g.links = [l for l in g.links if not (l[2] == n["id"] and l[3] == "0")]
                g.links.append([read["id"], 0, merge["id"], "0", ""])
                for p in pieces:
                    g.links.append([p[0], p[1], merge["id"], "0", p[4]])
                g.links.append([merge["id"], 0, n["id"], "0", ""])
                for s in g.steps:
                    if s[2] == n["id"]:
                        s[2] = merge["id"]
                g.steps.append([merge["id"], 0, n["id"]])
            else:
                linked = [l for l in g.links if l[2] == n["id"] and l[3] == "value"]
                joins = "||" if kinds.get(name) in ("truth", "bool") else "+"
                if linked:
                    math = g.add("math", n["x"] - 260, n["y"] + 140, [["formula", '"a %s b"' % joins], ["a", "$" + name]])
                    for l in linked:
                        l[2], l[3] = math["id"], "b"
                    g.links.append([math["id"], 0, n["id"], "value", ""])
                else:
                    old = g.setting(n, "value")
                    g.put(n, "value", "$%s %s (%s)" % (name, joins, old) if old else "$" + name)
        if kind == "for_each" and unquoted(g.setting(n, "over") or "") == "count":
            n["kind"] = "for"
            g.drop(n, "over")
            g.drop(n, "group")
            sources = [l for l in g.links if l[2] == n["id"] and l[3] == "0"]
            g.links = [l for l in g.links if not (l[2] == n["id"] and l[3] == "0")]
            kept = []
            for l in g.links:
                if l[0] == n["id"]:
                    if l[1] == 0:
                        # what read the element (the whole source each pass) reads the source
                        for s in sources:
                            kept.append([s[0], s[1], l[2], l[3], s[4]])
                        continue
                    l[1] -= 1
                kept.append(l)
            g.links = kept
        if kind in ("vector_math", "vector_measure"):
            table = VECTOR_FORMULAS if kind == "vector_math" else MEASURE_FORMULAS
            default = "add" if kind == "vector_math" else "length"
            formula = table.get(unquoted(g.setting(n, "operation") or default), table[default])
            g.drop(n, "operation")
            names = [w for w in ("a", "b") if re.search(r'\b%s\b' % w, formula)]
            n["kind"] = "math"
            n["settings"] = [["formula", '"%s"' % formula], ["types", '"%s"' % ", ".join("%s: vec3<f32>" % w for w in names)]] + \
                [s for s in n["settings"] if s[0] in names or (s[0] == "factor" and "factor" in formula)]
            g.links = [l for l in g.links if not (l[2] == n["id"] and l[3] not in names and not (l[3] == "factor" and "factor" in formula))]
        if kind in ("boolean", "sdf_combine"):
            operation = g.setting(n, "operation")
            if operation is not None:
                word = unquoted(operation)
                g.put(n, "operation", "intersect" if word == "intersection" else word)
        if kind == "split":
            # a split node: what read it reads that part of the vector linked in (a written vector: a vector node with
            # its output split), its length a math node
            part = unquoted(g.setting(n, "part") or "x")
            sources = [l for l in g.links if l[2] == n["id"] and l[3] == "vector"]
            g.links = [l for l in g.links if not (l[2] == n["id"] and l[3] == "vector")]
            if part == "length":
                n["kind"] = "math"
                written = g.setting(n, "vector")
                n["settings"] = [["formula", '"length(v)"'], ["types", '"v: vec3<f32>"']] + ([["v", written]] if written else [])
                for s in sources:
                    g.links.append([s[0], s[1], n["id"], "v", s[4]])
                continue
            if sources:
                src = sources[0]
                readers = [l for l in g.links if l[0] == n["id"]]
                g.links = [l for l in g.links if l[0] != n["id"]]
                for r in readers:
                    g.links.append([src[0], src[1], r[2], r[3], part])
                g.nodes.remove(n)
                continue
            n["kind"] = "vector"
            numbers = re.findall(r'[-\d.]+', g.setting(n, "vector") or "(0, 0, 0)")
            n["settings"] = [[w, v] for w, v in zip(("x", "y", "z"), numbers)]
            n["rest"] = (n["rest"] + " split (o0)").strip()
            for l in g.links:
                if l[0] == n["id"]:
                    l[4] = part
        if kind == "polyline":
            points = g.setting(n, "points")
            if points is not None and not points.strip().startswith("["):
                g.put(n, "points", "[" + ", ".join(re.findall(r'\([^()]*\)', points)) + "]")
    return g.write()


if __name__ == "__main__":
    for path in sys.argv[1:]:
        text = open(path).read()
        new = typed(text)
        if new != text:
            open(path, "w").write(new)
        print(path, "rewritten" if new != text else "as it was")
