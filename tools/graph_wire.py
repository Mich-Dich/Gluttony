#!/usr/bin/env python3
"""Turns the $expressions written in a .gpgraph's settings into nodes wired into them, so the graph shows what it works
out (and the hover card says what each step gave):

- a parameter becomes a node that reads it ($depth: the bare `depth` node), one per setting that reads it;
- + - * / become operation nodes; a number beside them is written into the operation's other pin;
- a minus in front (-$length) multiplies by -1;
- $index / $iteration and $count come from the graph's loop (when it has one loop);
- a vector setting written with parameters, such as scale = (1, $depth, $length), is split: each part that reads a
  parameter is linked into its own pin, the others stay written.

Settings it can't take apart (a function call, a text) are left as they are. The new nodes go below the node they feed.

Usage: graph_wire.py file.gpgraph ...   (each file is rewritten in place)"""
import re
import sys

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from graph_to_typed import Graph  # noqa: E402

OPERATIONS = {"+": "add", "-": "subtract", "*": "multiply", "/": "divide"}
LOOPS = ("for", "for_each", "while")


def tokens(text):
    return re.findall(r'\$\w+|\d+(?:[.,]\d+)?|[-+*/()]', text)


def parse(text):
    """An expression as a tree: ("num", x), ("var", name), ("neg", t), (op, a, b); None when it can't be read"""
    toks = tokens(text)
    if "".join(toks).replace(" ", "") != re.sub(r'\s', '', text):
        return None
    pos = [0]

    def peek():
        return toks[pos[0]] if pos[0] < len(toks) else None

    def take():
        pos[0] += 1
        return toks[pos[0] - 1]

    def atom():
        t = peek()
        if t is None:
            raise ValueError
        if t == "(":
            take()
            e = expr()
            if take() != ")":
                raise ValueError
            return e
        if t == "-":
            take()
            return ("neg", atom())
        take()
        if t.startswith("$"):
            return ("var", t[1:])
        return ("num", float(t.replace(",", ".")))

    def term():
        e = atom()
        while peek() in ("*", "/"):
            op = take()
            e = (op, e, atom())
        return e

    def expr():
        e = term()
        while peek() in ("+", "-"):
            op = take()
            e = (op, e, term())
        return e

    try:
        tree = expr()
        return tree if pos[0] == len(toks) else None
    except (ValueError, IndexError):
        return None


def split_vector(text):
    """The parts of a written vector "(a, b, c)" at the top level, else None"""
    t = text.strip()
    if not (t.startswith("(") and t.endswith(")")):
        return None
    parts, depth, cur = [], 0, ""
    for c in t[1:-1]:
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        if c == "," and depth == 0:
            parts.append(cur.strip())
            cur = ""
        else:
            cur += c
    parts.append(cur.strip())
    return parts if 2 <= len(parts) <= 4 else None


def number_text(x):
    return ("%g" % x)


class Wirer:
    def __init__(self, g):
        self.g = g
        loops = [n for n in g.nodes if n["kind"] in LOOPS]
        self.loop = loops[0] if len(loops) == 1 else None
        # the rectangles taken: the nodes there are (about 200 by 320, with their pins), then the new nodes' bands: (x0, y0, x1, y1)
        self.bands = [(n["x"] - 10, n["y"] - 10, n["x"] + 210, n["y"] + 320) for n in g.nodes]

    def plan(self, tree):
        """What wires `tree`: ("num", x), ("loop", output), ("get", name), ("op", operation, written, [(pin, plan)])"""
        kind = tree[0]
        if kind == "num":
            return ("num", tree[1])
        if kind == "var":
            name = tree[1]
            if name in ("index", "iteration", "count") and self.loop is not None:
                if self.loop["kind"] == "for":
                    return ("loop", 0 if name != "count" else 1)
                if self.loop["kind"] == "for_each":
                    return ("loop", 1 if name != "count" else 2)
                return ("loop", 0)
            return ("get", name)
        if kind == "neg":
            inner = self.plan(tree[1])
            if inner[0] == "num":
                return ("num", -inner[1])
            return ("op", "multiply", [["b", "-1"]], [("a", inner)])
        left = self.plan(tree[1])
        right = self.plan(tree[2])
        if left[0] == "num" and right[0] == "num":
            value = {"+": left[1] + right[1], "-": left[1] - right[1], "*": left[1] * right[1],
                     "/": left[1] / right[1] if right[1] else 0.0}[kind]
            return ("num", value)
        # x * c / d and -x / d: one multiply by a number
        if kind in ("*", "/") and (left[0] == "num") != (right[0] == "num"):
            number = left[1] if left[0] == "num" else right[1]
            other = right if left[0] == "num" else left
            if kind == "/" and right[0] == "num":
                number = 1.0 / number if number else 0.0
            if kind == "*" or right[0] == "num":
                if other[0] == "op" and other[1] == "multiply" and len(other[3]) == 1 and other[2] and other[2][0][0] == "b":
                    folded = float(other[2][0][1]) * number
                    return ("op", "multiply", [["b", number_text(folded)]], other[3])
                return ("op", "multiply", [["b", number_text(number)]], [("a", other)])
        written, linked = [], []
        for name, side in (("a", left), ("b", right)):
            if side[0] == "num":
                written.append([name, number_text(side[1])])
            else:
                linked.append((name, side))
        return ("op", OPERATIONS[kind], written, linked)

    @staticmethod
    def depth(p):
        return 1 + max([Wirer.depth(c) for _, c in p[3]] + [0]) if p[0] == "op" else (1 if p[0] == "get" else 0)

    @staticmethod
    def leaves(p):
        if p[0] == "op":
            return max(1, sum(Wirer.leaves(c) for _, c in p[3]))
        return 1 if p[0] == "get" else 0

    def emit(self, p, right, top):
        """Makes the nodes of plan `p` with its result's node ending at x `right`, its leaves from y `top`; returns
        (node id, output) giving it"""
        if p[0] == "loop":
            return (self.loop["id"], p[1])
        if p[0] == "get":
            node = self.g.add("get_variable", right - 120, top, [["variable", '"%s"' % p[1]]])
            return (node["id"], 0)
        y = top
        sources = []
        for pin, child in p[3]:
            sources.append((pin, self.emit(child, right - 150, y)))
            y += 70 * max(1, self.leaves(child))
        rows = max(1, self.leaves(p))
        middle = top + 70 * (rows - 1) / 2.0
        node = self.g.add("operation", right - (80 if p[1] in OPERATIONS.values() else 120), middle,
                          [["operation", p[1]]] + p[2])
        for pin, (src, out) in sources:
            self.g.links.append([src, out, node["id"], pin, ""])
        return (node["id"], 0)

    def place(self, plans, n):
        """A band below node `n` for `plans` that overlaps no band placed before: its right edge and top"""
        width = 150 * max([self.depth(p) for p in plans] + [1])
        height = 70 * sum(max(1, self.leaves(p)) for p in plans if p[0] not in ("num", "loop"))
        right = n["x"] - 30
        top = max(n["y"], 0) + 200
        while any(not (right <= b[0] or right - width >= b[2] or top + height <= b[1] or top >= b[3]) for b in self.bands):
            top += 70
        self.bands.append((right - width - 20, top - 10, right + 20, top + height + 10))
        return right, top

    def wire_node(self, n):
        if n["kind"] in ("math", "operation", "get_variable", "set_variable"):
            return
        # what each setting becomes: a plan per linked part (or the whole setting)
        jobs = []
        for setting in n["settings"]:
            name, value = setting
            if "$" not in value:
                continue
            parts = split_vector(value)
            if parts is not None:
                trees = [parse(p) for p in parts]
                if any(t is None for t in trees):
                    continue
                plans = [self.plan(t) for t in trees]
                jobs.append((setting, True, plans))
                continue
            tree = parse(value)
            if tree is not None:
                jobs.append((setting, False, [self.plan(tree)]))
        if not jobs:
            return
        wired_plans = [p for _, _, plans in jobs for p in plans if p[0] not in ("num",)]
        right, top = self.place(wired_plans, n)
        for setting, vector, plans in jobs:
            name = setting[0]
            if vector:
                written = []
                for i, p in enumerate(plans):
                    if p[0] == "num":
                        written.append(number_text(p[1]))
                        continue
                    written.append("0")
                    src, out = self.emit(p, right, top)
                    top += 70 * max(1, self.leaves(p)) if p[0] != "loop" else 0
                    self.g.links.append([src, out, n["id"], "%s.%s" % (name, "xyzw"[i]), ""])
                setting[1] = "(%s)" % ", ".join(written)
                splits = re.search(r'split \(([^)]*)\)', n["rest"])
                have = [k.strip() for k in splits.group(1).split(",")] if splits else []
                if name not in have:
                    have.append(name)
                    n["rest"] = re.sub(r'\s*split \([^)]*\)', '', n["rest"]).strip()
                    n["rest"] = (n["rest"] + " split (%s)" % ", ".join(have)).strip()
                continue
            p = plans[0]
            if p[0] == "num":
                setting[1] = number_text(p[1])
                continue
            src, out = self.emit(p, right, top)
            top += 70 * max(1, self.leaves(p)) if p[0] != "loop" else 0
            n["settings"].remove(setting)
            self.g.links.append([src, out, n["id"], name, ""])


def wired(text):
    g = Graph(text)
    w = Wirer(g)
    for n in list(g.nodes):
        w.wire_node(n)
    return g.write()


if __name__ == "__main__":
    for path in sys.argv[1:]:
        text = open(path).read()
        new = wired(text)
        if new != text:
            open(path, "w").write(new)
        print(path, "rewritten" if new != text else "as it was")
