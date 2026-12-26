# Local verification

2026-12-26: MoonBit compiler v1.0.0-rc3+59b6157b9, moon 0.1.20261218.

- `moon check --deny-warn`: passed.
- `moon build`: passed (Wasm artifact).
- `moon test --target all`: 7/7 each on wasm, wasm-gc, JavaScript, native; 28/28 executions.
- `moon run cmd/main --target wasm-gc`: passed, printed all three expected demonstration scenarios. See `demo-output.txt`.
- At the time of local verification, online CI had not run. No contest registration, mooncakes publication, contest submission, acceptance or payout had occurred.
