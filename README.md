# PlateCheck (MoonBit)

A small, dependency-free research utility for the physical layout of an 8 × 12 microplate and the consistency of instrument readouts. It is a local library with a runnable example, not a laboratory information system or a clinical decision tool.

## Build and run

Install the MoonBit toolchain from the [official documentation](https://docs.moonbitlang.com/en/latest/tutorial/tour.html). From this directory:

```sh
moon check --deny-warn
moon build
moon test --target wasm-gc
moon run cmd/main --target wasm-gc
```

The runnable demo uses invented sample identifiers. It constructs a valid plate, preserves three control positions, assigns two wells per sample, catches a deliberately defective layout, and flags missing or discrepant synthetic readings. No external service or real study data is needed.

## Public API

- `Well`: 1-based `row` (1–8), `column` (1–12), `role` (`Sample`, `Blank`, `Standard`, `Control`) and `label`.
- `plan(samples, reserved, replicates)`: returns a deterministic layout or an error. It maintains existing reserved control wells, rejects duplicate or empty sample IDs and impossible capacity, and fills interior positions before peripheral wells. It cycles through sample IDs once per replicate. **It is not a randomization algorithm**; a scientist must choose any stricter blocking/randomization requirements independently.
- `audit(wells, policy)`: returns structured `Issue` records for invalid or duplicate coordinates, missing labels, insufficient blanks/standards/controls, and incorrect sample replicate counts. The caller chooses the minimum control counts and whether to review edge samples.
- `audit_readings(wells, readings, max_sample_spread)`: checks the relation between the layout and position-indexed measurements. It reports invalid, unassigned, duplicate, missing and non-finite readings. A user-selected finite nonnegative threshold optionally flags absolute differences between the largest and smallest readings of a complete sample replicate group. Incomplete or ambiguous measurements are not used to report spread.
- `well_name`, `role_name`, `format_issue`: display helpers for human-readable output.

### Example (library usage)

```mbt nocheck
///|
test "sample workflow" {
  let reserved : Array[@platecheck.Well] = [
    { row: 1, column: 1, role: Blank, label: "", },
  ]
  let policy : @platecheck.Policy = {
    sample_replicates: 2,
    min_blanks: 1,
    min_standards: 0,
    min_controls: 0,
    warn_edge_samples: true,
  }
  match @platecheck.plan(["example-01", "example-02"], reserved, 2) {
    Ok(wells) => assert_eq(@platecheck.audit(wells, policy).length(), 0)
    Err(message) => fail(message)
  }
}
```

Use `import { "linfenglingfengling/platecheck" @platecheck }` in a downstream package once the package has been published to mooncakes.io. Until then, clone this repository and use a local dependency.

## Verification and boundaries

Tests cover reserved wells, exact replicate counts, impossible capacity, duplicate assignments, invalid coordinates, missing controls, reading joins, invalid thresholds, non-finite measurements and optional review flags. All example labels and readings are synthetic. The tool does not calculate a diagnostic result, prescribe assay settings, define regulatory acceptance criteria, optimize experimental design or replace human review. It is instrument-format agnostic: callers map their file format to typed `Reading` values.

AI assistance was used for code drafting, review suggestions, documentation and tests; claims in this README are confined to implemented behaviors. The project must be reviewed by its human participant before any release or submission. This prototype is not a submitted contest entry.

License: Apache-2.0 (see LICENSE).
