"""Check basic repository formatting without additional dependencies."""

from pathlib import Path


def main() -> None:
    """Validate encoding, LF, indentation, line length and trailing whitespace."""
    root = Path(__file__).resolve().parents[1]
    files = sorted((root / "LinguaFlagsDebug").glob("*.lua"))
    files += sorted((root / "LinguaFlags").glob("*.lua"))
    files += sorted((root / "tests").glob("*.lua"))
    files += sorted((root / "tests").glob("*.py"))
    errors = []
    for path in files:
        relative_path = path.relative_to(root)
        raw = path.read_bytes()
        if b"\r" in raw or not raw.endswith(b"\n"):
            errors.append(f"{relative_path}: expected LF and final newline")
        text = raw.decode("utf-8")
        for number, line in enumerate(text.splitlines(), 1):
            prefix = f"{relative_path}:{number}"
            if "\t" in line:
                errors.append(f"{prefix}: tabs are not permitted")
            if line.rstrip() != line:
                errors.append(f"{prefix}: trailing whitespace")
            indent = len(line) - len(line.lstrip(" "))
            if line.strip() and indent % 4:
                errors.append(f"{prefix}: indentation must be a multiple of four")
            if len(line) > 120:
                errors.append(f"{prefix}: exceeds 120 characters")
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"PASS: style ({len(files)} files)")


if __name__ == "__main__":
    main()
