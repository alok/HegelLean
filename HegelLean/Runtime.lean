/-!
# Hegel Runtime

Global reactive runtime state: node ID generation, dependency tracking,
and transaction management.
-/

namespace Hegel

/-- Unique identifier for any reactive node (Signal, Computed, or Effect). -/
abbrev NodeId := Nat

private structure RuntimeState where
  nextId     : NodeId                         := 0
  txDepth    : Nat                            := 0
  observer   : Option (IO.Ref (Array NodeId)) := none
  pending    : Array (NodeId × IO Unit)       := #[]
  pendingIds : Array NodeId                   := #[]
  deriving Inhabited

-- ── Global state ─────────────────────────────────────────────────────────────

initialize runtimeRef : IO.Ref RuntimeState ← IO.mkRef {}

-- Registry maps NodeId → (subscriberId → callback → IO unsubscribe)
-- Using the subscriber's own ID enables transaction deduplication.
initialize registryRef : IO.Ref (Array (NodeId × (NodeId → IO Unit → IO (IO Unit)))) ←
  IO.mkRef #[]

-- ── Node Registry ─────────────────────────────────────────────────────────────

/-- Register a node so others can subscribe to it by their own ID. -/
def registerNode (id : NodeId) (subscribe : NodeId → IO Unit → IO (IO Unit)) : IO Unit :=
  registryRef.modify (·.push (id, subscribe))

/-- Subscribe to node `depId` with subscriber identity `subscriberId`.
    Using the subscriber's own ID lets transactions deduplicate notifications
    correctly even when a subscriber depends on multiple signals.
    Returns the unsubscribe action, or `none` if the node is unregistered. -/
def subscribeToNode (depId : NodeId) (subscriberId : NodeId) (cb : IO Unit)
    : IO (Option (IO Unit)) := do
  let reg ← registryRef.get
  match reg.find? (fun (e : NodeId × (NodeId → IO Unit → IO (IO Unit))) => e.1 == depId) with
  | none       => pure none
  | some entry =>
    let subFn : NodeId → IO Unit → IO (IO Unit) := entry.2
    let unsub ← subFn subscriberId cb
    pure (some unsub)

-- ── ID Generation ─────────────────────────────────────────────────────────────

/-- Allocate a fresh unique `NodeId`. -/
def freshId : IO NodeId :=
  runtimeRef.modifyGet fun s => (s.nextId, { s with nextId := s.nextId + 1 })

-- ── Dependency Tracking ───────────────────────────────────────────────────────

/-- Report that node `id` was accessed (records it if an observer is active). -/
def trackAccess (id : NodeId) : IO Unit := do
  let st ← runtimeRef.get
  match st.observer with
  | none     => pure ()
  | some ref => ref.modify (·.push id)

/-- Run `action` while recording every `trackAccess` call into `depsRef`.
    Restores the previous observer on exit, even if `action` throws. -/
def withTracking (depsRef : IO.Ref (Array NodeId)) (action : IO α) : IO α := do
  let st   ← runtimeRef.get
  let prev := st.observer
  runtimeRef.set { st with observer := some depsRef }
  try
    let r ← action
    runtimeRef.modify fun s => { s with observer := prev }
    pure r
  catch e =>
    runtimeRef.modify fun s => { s with observer := prev }
    throw e

-- ── Change Notification ───────────────────────────────────────────────────────

/-- Fire subscriber callbacks.
    Defers them (deduped by subscriber ID) if inside a transaction. -/
def notify (_nodeId : NodeId) (subs : IO.Ref (Array (NodeId × IO Unit))) : IO Unit := do
  let st  ← runtimeRef.get
  let cbs ← subs.get
  if st.txDepth == 0 then
    cbs.forM fun ⟨_, cb⟩ => cb
  else
    cbs.forM fun ⟨subId, cb⟩ =>
      unless st.pendingIds.contains subId do
        runtimeRef.modify fun s => { s with
          pending    := s.pending.push (subId, cb)
          pendingIds := s.pendingIds.push subId
        }

-- ── Transactions ──────────────────────────────────────────────────────────────

/-- Begin a transaction. Signal writes are batched until `endTransaction`. -/
def beginTransaction : IO Unit :=
  runtimeRef.modify fun s => { s with txDepth := s.txDepth + 1 }

/-- End the outermost transaction and flush all deferred subscriber callbacks. -/
def endTransaction : IO Unit := do
  let st ← runtimeRef.get
  if st.txDepth == 0 then throw (IO.userError "endTransaction: no active transaction")
  if st.txDepth == 1 then
    let toRun := st.pending
    runtimeRef.set { st with txDepth := 0, pending := #[], pendingIds := #[] }
    toRun.forM fun ⟨_, cb⟩ => cb
  else
    runtimeRef.modify fun s => { s with txDepth := s.txDepth - 1 }

end Hegel
