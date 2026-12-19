# Ruchy 5.0 Cookbook

Test-driven recipes for **Ruchy 5.0.0** (`paiml/ruchy`). Every recipe is a
standalone file in `recipes/` verified against `ruchy 5.0.0`.

> **4.x Edition:** Archived at tag `v4.x-archive`.

## Verify and Build

```bash
RUCHY=/path/to/ruchy ./scripts/verify-cookbook.sh --self-test
RUCHY=/path/to/ruchy ./scripts/verify-cookbook.sh
mdbook build
```
