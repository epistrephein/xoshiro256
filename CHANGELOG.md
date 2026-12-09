# Changelog

## 1.0.0 - 2026-12-09

### Added

- Introduce `==`, comparing generators by class and current state like Ruby's `Random#==`.

## 0.2.0 - 2026-12-08

### Changed

- Reduce allocations in `jump` and `long_jump` by testing polynomial bits with `Integer#[]`.
- Speed up output generation by dropping redundant 64-bit masks when storing state.
- Speed up `dup` and `clone` by copying the state once.

## 0.1.0 - 2026-12-03

- xoshiro256++ generator, verified against the C reference.
- SplitMix64 seeding and raw-state restore with `from_state`.
- Ruby-like `rand` for floats, integers and ranges, without modulo bias.
- `bytes` for binary output.
- `jump` and `long_jump` for parallel streams.
