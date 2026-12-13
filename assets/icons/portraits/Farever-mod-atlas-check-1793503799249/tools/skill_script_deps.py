"""Resolve what a CastleDB skill script's virtuals depend on, without executing hscript.

A skill's `script` column is a small program. The engine virtuals the HUD cares about are usually thin wrappers:

    var Proc = Skill.Bow_Craft_Passive_Status;
    function haveProc() { return owner.getStatusCount(Proc) > 0; }
    function shouldHighlightSkill() { return haveProc(); }

so the dependency is a status row named by a script-level constant, reached through a helper. This module returns, per
virtual, the skill ids it references after inlining local helper calls (depth 2) and resolving `var NAME = Skill.X`.
Only ids that exist in the sheet are returned. It is a reader, not an interpreter: conditions are not evaluated.
"""
from __future__ import annotations

import re

CONST = re.compile(r"^\s*(?:static\s+)?(?:var|final|const)\s+([A-Za-z_]\w*)\s*(?::\s*\w+)?\s*=\s*Skill\.([A-Za-z0-9_]+)\s*;", re.M)
SKILL_REF = re.compile(r"\bSkill\.([A-Za-z0-9_]+)")
CALL = re.compile(r"\b([A-Za-z_]\w*)\s*\(")
IDENT = re.compile(r"\b[A-Za-z_]\w*\b")


def function_body(script: str, name: str) -> str:
    m = re.search(r"function\s+" + re.escape(name) + r"\s*\([^)]*\)\s*(?::\s*\w+\s*)?\{", script)
    if not m:
        return ""
    i, depth = m.end(), 1
    while i < len(script) and depth:
        depth += (script[i] == "{") - (script[i] == "}")
        i += 1
    return script[m.end():i - 1]


def constants(script: str) -> dict[str, str]:
    return {name: target for name, target in CONST.findall(script)}


def deps(script: str, virtual: str, ids: set[str], depth: int = 2) -> list[str]:
    """Skill ids referenced by `virtual` (after inlining local helpers and resolving constants), in first-seen order."""
    if not isinstance(script, str) or not script.strip():
        return []
    consts = constants(script)
    out: list[str] = []

    def visit(body: str, d: int) -> None:
        for ref in SKILL_REF.findall(body):
            if ref in ids and ref not in out:
                out.append(ref)
        for ident in IDENT.findall(body):
            tgt = consts.get(ident)
            if tgt and tgt in ids and tgt not in out:
                out.append(tgt)
        if d > 0:
            for fn in CALL.findall(body):
                helper = function_body(script, fn)
                if helper and helper != body:
                    visit(helper, d - 1)

    visit(function_body(script, virtual), depth)
    return out
