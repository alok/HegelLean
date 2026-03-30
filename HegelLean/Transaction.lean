import HegelLean.Runtime

/-!
# Transaction

A transaction batches multiple signal updates so that subscribers are only
notified once, after all updates are complete, with deduplication.

```lean
-- Without transaction: each set notifies immediately
sig1.set 1   -- notifies any effects that read sig1
sig2.set 2   -- notifies any effects that read sig2

-- With transaction: both updates happen before any notification
transaction do
  sig1.set 1
  sig2.set 2
-- subscribers notified exactly once here
```
-/

namespace Hegel

/-- Run `action` as a transaction. All signal updates inside are batched:
    subscribers are notified exactly once at the end (deduplicated). -/
def transaction (action : IO α) : IO α := do
  beginTransaction
  try
    let result ← action
    endTransaction
    pure result
  catch e =>
    endTransaction
    throw e

/-- Alias for `transaction`. -/
abbrev batch := @transaction

end Hegel
