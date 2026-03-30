import HegelLean.Runtime

/-!
# Signal

A `Signal` is a mutable reactive value. Reading it (via `Signal.get`) registers a
dependency when inside a `Computed` or `Effect` evaluation context. Writing it
(via `Signal.set` / `Signal.modify`) notifies all subscribers.
-/

namespace Hegel

/-- A mutable reactive value.

    Subscribers are stored as `(subscriberId, callback)` pairs.
    The `subscriberId` is the subscriber's own node ID, enabling correct
    transaction deduplication when a subscriber depends on multiple signals.
-/
structure Signal (α : Type) where
  /-- Unique ID for this reactive node. -/
  id   : NodeId
  /-- The underlying mutable value. -/
  ref  : IO.Ref α
  /-- Live subscriber callbacks keyed by subscriber ID. -/
  subs : IO.Ref (Array (NodeId × IO Unit))

/-- Subscribe with an explicit `subscriberId` (the subscriber's own node ID).
    Any previous subscription with the same ID is replaced.
    Returns an `IO Unit` action that cancels the subscription. -/
def Signal.subscribeWithId (s : Signal α) (subscriberId : NodeId) (cb : IO Unit)
    : IO (IO Unit) := do
  -- Replace any existing subscription with this subscriber ID
  s.subs.modify (·.filter fun e => e.1 != subscriberId)
  s.subs.modify (·.push (subscriberId, cb))
  pure <| s.subs.modify (·.filter fun e => e.1 != subscriberId)

/-- Subscribe using a fresh generated ID (for one-off subscriptions).
    Returns an `IO Unit` action that cancels the subscription. -/
def Signal.subscribe (s : Signal α) (cb : IO Unit) : IO (IO Unit) := do
  let subId ← freshId
  s.subscribeWithId subId cb

/-- Create a new signal with initial value `v`. -/
def createSignal (v : α) : IO (Signal α) := do
  let id   ← freshId
  let ref  ← IO.mkRef v
  let subs ← IO.mkRef #[]
  let s := Signal.mk id ref subs
  -- Register with subscriberId-aware subscribe function
  registerNode id s.subscribeWithId
  pure s

/-- Read the current value.
    Automatically registers this signal as a dependency in the active tracking context. -/
def Signal.get (s : Signal α) : IO α := do
  trackAccess s.id
  s.ref.get

/-- Write a new value and notify all subscribers. -/
def Signal.set (s : Signal α) (v : α) : IO Unit := do
  s.ref.set v
  notify s.id s.subs

/-- Apply a pure function to update the value, then notify subscribers. -/
def Signal.modify (s : Signal α) (f : α → α) : IO Unit := do
  s.ref.modify f
  notify s.id s.subs

/-- Apply a monadic function to update the value, then notify subscribers. -/
def Signal.modifyM (s : Signal α) (f : α → IO α) : IO Unit := do
  let v ← s.ref.get
  s.ref.set (← f v)
  notify s.id s.subs

/-- Read the current value WITHOUT registering a dependency. -/
def Signal.peek (s : Signal α) : IO α :=
  s.ref.get

end Hegel
