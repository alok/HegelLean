import HegelLean.Runtime

/-!
# Computed

A `Computed` is a lazily-evaluated reactive value whose result is automatically
recomputed whenever any of its dependencies (signals or other computeds) change.

Key properties:
- **Lazy**: only recomputes when `.get` is called after invalidation
- **Memoized**: returns the cached result if no deps have changed
- **Cascading**: can depend on other Computeds, forming a DAG
- **Correct transactions**: uses `c.id` as subscriber ID, so batched updates
  from multiple deps only invalidate the computed once
-/

namespace Hegel

/-- A derived reactive value. -/
structure Computed (α : Type) where
  /-- Unique ID for this reactive node. -/
  id         : NodeId
  /-- Cached result; `none` when dirty. -/
  cache      : IO.Ref (Option α)
  /-- Whether the cached value is stale. -/
  dirty      : IO.Ref Bool
  /-- The IO action that produces a value from reactive sources. -/
  compute    : IO α
  /-- Subscribers that should be notified when THIS computed changes. -/
  subs       : IO.Ref (Array (NodeId × IO Unit))
  /-- Cleanup: unsubscribe from current deps before recomputing. -/
  depCleanup : IO.Ref (Array (IO Unit))

/-- Subscribe to changes on this computed value.
    Returns an `IO Unit` action that cancels the subscription. -/
def Computed.subscribeWithId (c : Computed α) (subscriberId : NodeId) (cb : IO Unit)
    : IO (IO Unit) := do
  c.subs.modify (·.filter fun e => e.1 != subscriberId)
  c.subs.modify (·.push (subscriberId, cb))
  pure <| c.subs.modify (·.filter fun e => e.1 != subscriberId)

/-- Mark this computed dirty and propagate to its subscribers. -/
def Computed.invalidate (c : Computed α) : IO Unit := do
  let wasDirty ← c.dirty.get
  unless wasDirty do
    c.dirty.set true
    notify c.id c.subs

/-- Recompute, tracking fresh deps, updating the cache, and resubscribing.
    Uses `c.id` as the subscriber ID so that transactions correctly
    deduplicate invalidation when multiple deps change simultaneously. -/
private def Computed.recompute (c : Computed α) : IO α := do
  -- 1. Unsubscribe from old deps
  let unsubs ← c.depCleanup.get
  unsubs.forM (fun x => x)
  c.depCleanup.set #[]
  -- 2. Run `compute` with fresh tracking
  let depsRef ← IO.mkRef (#[] : Array NodeId)
  let result  ← withTracking depsRef c.compute
  -- 3. Subscribe to each dep using c.id as subscriber ID
  let depIds ← depsRef.get
  for depId in depIds do
    match ← subscribeToNode depId c.id c.invalidate with
    | some unsub => c.depCleanup.modify (·.push unsub)
    | none       => pure ()
  -- 4. Update cache
  c.cache.set (some result)
  c.dirty.set false
  pure result

/-- Create a computed value from an IO action `f` that reads reactive sources. -/
def createComputed (f : IO α) : IO (Computed α) := do
  let id      ← freshId
  let cache   ← IO.mkRef (none : Option α)
  let dirty   ← IO.mkRef true
  let subs    ← IO.mkRef #[]
  let cleanup ← IO.mkRef (#[] : Array (IO Unit))
  let c := Computed.mk id cache dirty f subs cleanup
  registerNode id c.subscribeWithId
  pure c

/-- Read the current value, recomputing if stale.
    Auto-tracks this computed as a dep in the active observer context. -/
def Computed.get (c : Computed α) : IO α := do
  trackAccess c.id
  if ← c.dirty.get then
    c.recompute
  else
    match ← c.cache.get with
    | some v => pure v
    | none   => c.recompute  -- defensive fallback

end Hegel
