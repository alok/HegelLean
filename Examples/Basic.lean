import HegelLean

/-!
# Hegel Examples

Demonstrates the core reactive primitives: signals, computed values, effects,
and transactions.
-/

open Hegel

-- ── Example 1: Basic signal and effect ──────────────────────────────────────

def example1 : IO Unit := do
  IO.println "=== Example 1: Signal + Effect ==="

  let count ← createSignal 0

  let dispose ← createEffect do
    let v ← count.get
    IO.println s!"  count = {v}"
  -- ^ prints "count = 0" immediately

  count.set 1   -- prints "count = 1"
  count.set 2   -- prints "count = 2"
  count.modify (· + 10)  -- prints "count = 12"

  dispose       -- unsubscribe the effect
  count.set 99  -- prints nothing (effect is disposed)
  IO.println s!"  (after dispose, count = {← count.peek})"

-- ── Example 2: Computed values ───────────────────────────────────────────────

def example2 : IO Unit := do
  IO.println "=== Example 2: Computed ==="

  let firstName ← createSignal "Alice"
  let lastName  ← createSignal "Smith"

  let fullName ← createComputed do
    let f ← firstName.get
    let l ← lastName.get
    pure s!"{f} {l}"

  IO.println s!"  full name = {← fullName.get}"  -- Alice Smith

  lastName.set "Jones"
  IO.println s!"  full name = {← fullName.get}"  -- Alice Jones

  firstName.set "Bob"
  IO.println s!"  full name = {← fullName.get}"  -- Bob Jones

-- ── Example 3: Chained computeds ────────────────────────────────────────────

def example3 : IO Unit := do
  IO.println "=== Example 3: Chained Computeds ==="

  let x ← createSignal 3
  let y ← createSignal 4

  let sumSq  ← createComputed do
    let a ← x.get
    let b ← y.get
    pure (a * a + b * b)

  let hypotenuse ← createComputed do
    let s ← sumSq.get
    pure (Float.sqrt s.toFloat)

  IO.println s!"  hypotenuse(3, 4) = {← hypotenuse.get}"  -- 5.0

  x.set 5
  y.set 12
  IO.println s!"  hypotenuse(5, 12) = {← hypotenuse.get}"  -- 13.0

-- ── Example 4: Transactions ──────────────────────────────────────────────────

def example4 : IO Unit := do
  IO.println "=== Example 4: Transaction ==="

  let a ← createSignal 1
  let b ← createSignal 2

  let sum ← createComputed do
    let x ← a.get
    let y ← b.get
    pure (x + y)

  let dispose ← createEffect do
    IO.println s!"  sum = {← sum.get}"
  -- ^ prints "sum = 3" immediately

  -- Without transaction: two separate notifications
  IO.println "  Updating without transaction:"
  a.set 10   -- triggers effect → "sum = 12"
  b.set 20   -- triggers effect → "sum = 30"

  -- With transaction: one combined notification
  IO.println "  Updating with transaction:"
  transaction do
    a.set 100
    b.set 200
  -- ^ triggers effect exactly once → "sum = 300"

  dispose

-- ── Example 5: Effect cleanup (dynamic deps) ────────────────────────────────

def example5 : IO Unit := do
  IO.println "=== Example 5: Dynamic Dependencies ==="

  let toggle ← createSignal true
  let a      ← createSignal "hello"
  let b      ← createSignal "world"

  let dispose ← createEffect do
    -- Deps change based on toggle value
    if ← toggle.get then
      IO.println s!"  reading a: {← a.get}"
    else
      IO.println s!"  reading b: {← b.get}"
  -- ^ prints "reading a: hello"

  a.set "hi"      -- prints "reading a: hi"
  b.set "earth"   -- no print (b is not a dep when toggle = true)

  toggle.set false -- prints "reading b: earth" (now deps = {toggle, b})
  b.set "moon"     -- prints "reading b: moon"
  a.set "ignored"  -- no print (a is not a dep when toggle = false)

  dispose

-- ── Main ─────────────────────────────────────────────────────────────────────

def main : IO Unit := do
  example1
  IO.println ""
  example2
  IO.println ""
  example3
  IO.println ""
  example4
  IO.println ""
  example5
