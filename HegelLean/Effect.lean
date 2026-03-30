import HegelLean.Runtime

/-!
# Effect

An `Effect` is a reactive side effect that automatically re-runs whenever any of
its dependencies (signals or computed values) change.

Unlike `Computed`, effects are eager and uncached — they exist purely for side
effects like logging, updating UI, writing to files, etc.

The effect uses its own `NodeId` as the subscriber ID for all dep subscriptions,
so transaction deduplication correctly fires the effect only once even when
multiple deps change simultaneously.
-/

namespace Hegel

/-- Create an effect that auto-runs `f` whenever any reactive value it reads changes.

    - Runs `f` once immediately on creation to establish dependencies.
    - Returns an `IO Unit` "dispose" action. Call it to stop the effect.
-/
def createEffect (f : IO Unit) : IO (IO Unit) := do
  let effectId ← freshId
  let cleanup  ← IO.mkRef (#[] : Array (IO Unit))
  -- selfRef lets the closure reference itself for re-registration
  let selfRef  ← IO.mkRef (pure () : IO Unit)
  let run : IO Unit := do
    -- Unsubscribe from old deps
    let unsubs ← cleanup.get
    unsubs.forM (fun x => x)
    cleanup.set #[]
    -- Run f with dependency tracking
    let depsRef ← IO.mkRef (#[] : Array NodeId)
    withTracking depsRef f
    -- Subscribe to new deps using effectId for correct transaction dedup
    let depIds ← depsRef.get
    let rerun  ← selfRef.get
    for depId in depIds do
      match ← subscribeToNode depId effectId rerun with
      | some unsub => cleanup.modify (·.push unsub)
      | none       => pure ()
  selfRef.set run
  -- Initial run
  run
  -- Return dispose action
  pure do
    let unsubs ← cleanup.get
    unsubs.forM (fun x => x)
    cleanup.set #[]

end Hegel
