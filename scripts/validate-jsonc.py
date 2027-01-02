#!/usr/bin/env python3
"""Validate the JSONC accepted by Mangobar without third-party modules.

Mangobar accepts comments and trailing commas, but its configuration is still
JSON: comment markers inside strings and commas inside strings must remain
untouched.  This small validator removes only those two JSONC extensions and
then delegates the actual syntax checks to Python's strict JSON parser.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path


class JsoncError(ValueError):
    """A JSONC error with a useful location when one is available."""


def _blank(text: str, output: list[str], start: int, end: int) -> None:
    """Hide a comment while preserving offsets and line numbers."""
    for index in range(start, end):
        if text[index] not in "\r\n":
            output[index] = " "


def strip_comments(text: str) -> str:
    """Remove // and /* */ comments, never those inside JSON strings."""
    output = list(text)
    index = 0
    in_string = False
    length = len(text)

    while index < length:
        char = text[index]
        if in_string:
            if char == "\\":
                # Skip the escaped character as well.  A trailing backslash is
                # left for json.loads to report as invalid JSON.
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue

        if char == '"':
            in_string = True
            index += 1
            continue

        if char == "/" and index + 1 < length:
            if text[index + 1] == "/":
                end = text.find("\n", index + 2)
                if end < 0:
                    end = length
                _blank(text, output, index, end)
                index = end
                continue
            if text[index + 1] == "*":
                end = text.find("*/", index + 2)
                if end < 0:
                    line = text.count("\n", 0, index) + 1
                    raise JsoncError(
                        f"comentario de bloque sin cerrar en la línea {line}"
                    )
                end += 2
                _blank(text, output, index, end)
                index = end
                continue

        index += 1

    return "".join(output)


def strip_trailing_commas(text: str) -> str:
    """Remove commas before } or ], ignoring commas inside strings."""
    output = list(text)
    index = 0
    in_string = False
    length = len(text)

    while index < length:
        char = text[index]
        if in_string:
            if char == "\\":
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue

        if char == '"':
            in_string = True
        elif char == ",":
            following = index + 1
            while following < length and text[following].isspace():
                following += 1
            if following < length and text[following] in "}]":
                output[index] = " "
        index += 1

    return "".join(output)


def reject_constant(value: str) -> None:
    """Reject NaN and infinities, which json.loads otherwise accepts."""
    raise ValueError(f"constante JSON no válida: {value}")


def validate_jsonc(text: str):
    """Return the parsed object or profile array, or raise JsoncError."""
    cleaned = strip_trailing_commas(strip_comments(text))
    try:
        value = json.loads(cleaned, parse_constant=reject_constant)
    except json.JSONDecodeError as error:
        raise JsoncError(
            f"JSON inválido en la línea {error.lineno}, columna {error.colno}: "
            f"{error.msg}"
        ) from error
    except ValueError as error:
        raise JsoncError(str(error)) from error

    if not isinstance(value, (dict, list)):
        raise JsoncError("la raíz debe ser un objeto global o un array de perfiles")
    return value


def main(argv: list[str]) -> int:
    quiet = False
    args = list(argv[1:])
    if "--quiet" in args:
        quiet = True
        args.remove("--quiet")
    if len(args) != 1:
        print(f"Uso: {argv[0]} [--quiet] ARCHIVO.jsonc", file=sys.stderr)
        return 2

    path = Path(args[0])
    try:
        text = path.read_text(encoding="utf-8")
        validate_jsonc(text)
    except (OSError, UnicodeError, JsoncError) as error:
        print(f"{path}: {error}", file=sys.stderr)
        return 1

    if not quiet:
        print(f"JSONC válido: {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
