import HegelLean.Runtime
import HegelLean.Signal
import HegelLean.Computed
import HegelLean.Effect
import HegelLean.Transaction

/-!
# Hegel — Reactive State Management for Lean 4

Hegel brings reactive state management to Lean 4, inspired by MobX and Jotai.
The core abstraction is the *reactivity graph*: signals, computeds, and effects
that automatically propagate changes.

## Core primitives

- `createSignal v` — create a mutable reactive value
- `createComputed f` — create a lazily-derived value
- `createEffect f` — create an eager side effect
- `transaction action` — batch signal updates, notify once

See `Examples.Basic` for runnable demos.
-/

namespace Hegel

-- All reactive primitives are defined in the imported modules and are
-- available under the `Hegel` namespace.

end Hegel
