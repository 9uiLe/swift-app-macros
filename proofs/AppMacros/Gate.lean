import AppMacros.Decision

namespace AppMacros

/-- One parent input in the update-gate model.
`compared` is what `==` reads. `excluded` is everything `==` ignores. -/
structure ParentInput where
  compared : Nat
  excluded : Nat
  deriving DecidableEq, Repr

/-- What is on screen after the gate has run. -/
structure GateState where
  compared : Nat
  excluded : Nat
  evals : Nat
  deriving DecidableEq, Repr

/-- One parent update. Same compared value keeps the previous snapshot. -/
def GateState.step (state : GateState) (input : ParentInput) : GateState :=
  if input.compared = state.compared then state
  else ⟨input.compared, input.excluded, state.evals + 1⟩

def replay : List ParentInput → GateState
  | [] => ⟨0, 0, 0⟩
  | first :: rest => stepAll ⟨first.compared, first.excluded, 1⟩ rest
where
  stepAll (state : GateState) : List ParentInput → GateState
    | [] => state
    | input :: rest => stepAll (state.step input) rest

def lastCompared : List ParentInput → Nat
  | [] => 0
  | [input] => input.compared
  | _ :: next :: rest => lastCompared (next :: rest)

def keptExcluded (prevCompared prevExcluded : Nat) : List ParentInput → Nat
  | [] => prevExcluded
  | input :: rest =>
      if input.compared = prevCompared then
        keptExcluded prevCompared prevExcluded rest
      else
        keptExcluded input.compared input.excluded rest

def changeCount (prevCompared : Nat) : List ParentInput → Nat
  | [] => 0
  | input :: rest =>
      if input.compared = prevCompared then
        changeCount prevCompared rest
      else
        1 + changeCount input.compared rest

/-- Whole-history reading of the same rule, not written as one `step`. -/
def historySnap : List ParentInput → GateState
  | [] => ⟨0, 0, 0⟩
  | first :: rest =>
      ⟨lastCompared (first :: rest),
        keptExcluded first.compared first.excluded rest,
        1 + changeCount first.compared rest⟩

def finalCompared (start : Nat) : List ParentInput → Nat
  | [] => start
  | input :: rest => finalCompared input.compared rest

theorem stepAll_compared (state : GateState) (inputs : List ParentInput) :
    (replay.stepAll state inputs).compared = finalCompared state.compared inputs := by
  induction inputs generalizing state with
  | nil => rfl
  | cons input rest ih =>
      by_cases h : input.compared = state.compared
      · simp [replay.stepAll, GateState.step, h, finalCompared, ih]
      · simp [replay.stepAll, GateState.step, h, finalCompared, ih]

theorem lastCompared_eq_final (first : ParentInput) (rest : List ParentInput) :
    lastCompared (first :: rest) = finalCompared first.compared rest := by
  induction rest generalizing first with
  | nil => rfl
  | cons next tail ih =>
      simp [lastCompared, finalCompared, ih]

theorem stepAll_excluded (state : GateState) (inputs : List ParentInput) :
    (replay.stepAll state inputs).excluded =
      keptExcluded state.compared state.excluded inputs := by
  induction inputs generalizing state with
  | nil => rfl
  | cons input rest ih =>
      simp [replay.stepAll, keptExcluded, GateState.step]
      split
      · simp [replay.stepAll, keptExcluded, GateState.step, *]
      · simp [replay.stepAll, keptExcluded, GateState.step, *]

theorem stepAll_evals (state : GateState) (inputs : List ParentInput) :
    (replay.stepAll state inputs).evals =
      state.evals + changeCount state.compared inputs := by
  induction inputs generalizing state with
  | nil => simp [replay.stepAll, changeCount]
  | cons input rest ih =>
      simp [replay.stepAll, changeCount, GateState.step]
      split
      · simpa [GateState.step, *] using ih state
      · simpa [GateState.step, Nat.add_assoc, Nat.add_left_comm, Nat.add_comm] using
          ih ⟨input.compared, input.excluded, state.evals + 1⟩

private theorem lastCompared_cons (first next : ParentInput) (rest : List ParentInput) :
    lastCompared (first :: next :: rest) = lastCompared (next :: rest) := rfl

private theorem GateState.eq_of_fields {a b : GateState}
    (hc : a.compared = b.compared) (he : a.excluded = b.excluded) (hv : a.evals = b.evals) :
    a = b := by
  cases a
  cases b
  cases hc
  cases he
  cases hv
  rfl

theorem replay_eq_history : ∀ inputs, replay inputs = historySnap inputs := by
  intro inputs
  cases inputs with
  | nil => rfl
  | cons first rest =>
      apply GateState.eq_of_fields
      · simp [replay, historySnap, lastCompared_eq_final, stepAll_compared]
      · simp [replay, historySnap, stepAll_excluded]
      · simp [replay, historySnap, stepAll_evals]

theorem example_same_compared_keeps_first_excluded :
    historySnap [⟨0, 0⟩, ⟨0, 1⟩] = ⟨0, 0, 1⟩ := by
  native_decide

theorem example_compared_change_shows_new_excluded :
    historySnap [⟨0, 0⟩, ⟨1, 2⟩] = ⟨1, 2, 2⟩ := by
  native_decide

theorem example_return_to_earlier_compared_is_new :
    historySnap [⟨0, 0⟩, ⟨1, 1⟩, ⟨0, 2⟩] = ⟨0, 2, 3⟩ := by
  native_decide

theorem example_unchanged_compared_stays_on_first :
    historySnap [⟨1, 0⟩, ⟨1, 1⟩, ⟨1, 2⟩] = ⟨1, 0, 1⟩ := by
  native_decide

/-- An ordinary body copies the new excluded value. The gate may not. -/
def observe (boundary : Boundary) (state : GateState) (input : ParentInput) : GateState :=
  match boundary with
  | .gate => state.step input
  | .alwaysRerender | .refused =>
      ⟨input.compared, input.excluded, state.evals + 1⟩

theorem rerender_uses_latest_excluded (state : GateState) (input : ParentInput) :
    (observe .alwaysRerender state input).excluded = input.excluded := rfl

theorem gate_keeps_old_excluded_when_compared_matches
    (state : GateState) (newExcluded : Nat) :
    (observe .gate state ⟨state.compared, newExcluded⟩).excluded = state.excluded := by
  simp [observe, GateState.step]

theorem notComparable_class_observes_new_excluded
    (classes : List Class) (h : anyUnsafe classes = true)
    (state : GateState) (input : ParentInput) :
    (observe (decideBoundary classes false) state input).excluded = input.excluded := by
  rw [unsafe_always_rerenders classes h]
  rfl

end AppMacros
