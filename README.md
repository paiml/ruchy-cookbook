# Ruchy 5.0 Cookbook

Test-driven recipes for **Ruchy 5.17.0** (`paiml/ruchy`). Every recipe is a
standalone file in `recipes/` verified against `ruchy 5.17.0`.

> **4.x Edition:** Archived at tag `v4.x-archive`.

## Verify and Build

```bash
RUCHY=/path/to/ruchy ./scripts/verify-cookbook.sh --self-test
RUCHY=/path/to/ruchy ./scripts/verify-cookbook.sh
mdbook build
```

## Ruchy 5.17.0 CLI Highlights

- `ruchy run --engine vm|jit <file>` (or `RUCHY_ENGINE=vm|jit`) lets you verify interpreter-vs-JIT parity by hand.
- Every subcommand supports `--help` / `-h` (e.g., `ruchy run --help`).
- English `.en` and spoken-style `.voice` (plain text, not audio) use a controlled English grammar with nearest-keyword typo suggestions.
