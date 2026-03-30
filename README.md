# HegelLean

**Reactive state management for Lean 4**, inspired by [Hegel](https://hegel.dev/) and the
design of MobX/Jotai. HegelLean brings signals, computed values, effects, and
transactions to the Lean 4 ecosystem.

## What is it?

HegelLean implements a *push-based reactivity graph*:

- **Signal** — a mutable reactive value. Reading it inside a computed or effect
  registers an automatic dependency; writing it notifies all subscribers.
- **Computed** — a lazily-derived value that recomputes whenever its dependencies
  change. Results are memoized between invalidations.
- **Effect** — an eager side effect (logging, IO, etc.) that re-runs whenever any
  reactive value it reads changes. Supports dynamic dependency tracking.
- **Transaction** — batches multiple signal writes so that subscribers are notified
  exactly once, with correct deduplication even for diamond-shaped dependency graphs.

The implementation is pure Lean 4 (no C, no FFI) and relies only on `IO.Ref` and
the standard library.

## Quick start

```lean
import HegelLean
open Hegel

def main : IO Unit := do
  -- Create signals
  let x ← createSignal 3
  let y ← createSignal 4

  -- Derived value (lazy, memoized)
  let hyp ← createComputed do
    let a ← x.get
    let b ← y.get
    pure (Float.sqrt ((a * a + b * b).toFloat))

  -- Side effect (runs immediately, re-runs on change)
  let dispose ← createEffect do
    IO.println s!"hypotenuse = {← hyp.get}"
  -- prints: hypotenuse = 5.0

  -- Mutate — effect re-runs automatically
  x.set 5
  y.set 12
  -- prints: hypotenuse = 13.0

  -- Batch updates: effect fires exactly once
  transaction do
    x.set 8
    y.set 15
  -- prints: hypotenuse = 17.0

  dispose  -- stop the effect
```

## Architecture

```
Signal<T>                  Computed<T>              Effect
  id : NodeId                id : NodeId              id : NodeId
  ref : IO.Ref T             cache : IO.Ref (Option T)  f : IO Unit
  subs : subscriptions       dirty : IO.Ref Bool      cleanup : subscriptions
                             subs : subscriptions
         │                          │                      │
         └──────────────────────────┴──────────────────────┘
                         Runtime (global IO.Ref)
                           nextId      : NodeId
                           txDepth     : Nat
                           observer    : Option (IO.Ref (Array NodeId))
                           pending     : deferred callbacks
                           pendingIds  : dedup set
```

### Dependency tracking

When a `Computed` or `Effect` runs its function, the runtime sets a "current
observer". Every `Signal.get` or `Computed.get` call within that function records
its node ID in the observer. After the function completes, the observer subscribes
to each recorded dep.

### Transaction dedup

Each subscriber uses its own `NodeId` as the subscription key. In a transaction,
`notify` defers callbacks keyed by that ID. When two signals (e.g., `a` and `b`)
both trigger the same `Computed.invalidate`, only the first is enqueued — the
dedup set prevents duplicate entries, so the effect fires exactly once.

## Building

```bash
lake build          # build the library
lake exe examples   # run the examples
```

Requires Lean 4 nightly (see `lean-toolchain`).

## File structure

```
HegelLean/
  Runtime.lean     -- global state, tracking, transactions
  Signal.lean      -- mutable reactive values
  Computed.lean    -- lazy derived values
  Effect.lean      -- eager reactive side effects
  Transaction.lean -- batch updates
  Hegel.lean       -- public facade
HegelLean.lean     -- root re-export
Examples/
  Basic.lean       -- runnable demos
```

## Inspiration

This library is inspired by [Hegel](https://hegel.dev/) — a universal reactive
state management protocol — and brings similar abstractions natively to Lean 4's
type system.

## License

MIT — see [LICENSE](LICENSE).
