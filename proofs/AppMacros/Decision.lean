namespace AppMacros

/-- How one stored input is classified before any code is emitted.
Plain values are compared. Everything else is left out of `==`.
Skipped inputs, closures, and parent-swappable bindings are unsafe to gate. -/
inductive Class where
  | plain
  | skipped
  | closure
  | binding
  | state
  deriving DecidableEq, Repr

namespace Class

def compared : Class → Bool
  | .plain => true
  | .skipped | .closure | .binding | .state => false

def notComparable : Class → Bool
  | .skipped | .closure | .binding => true
  | .plain | .state => false

theorem plain_is_compared : compared .plain = true := rfl
theorem skipped_not_compared : compared .skipped = false := rfl
theorem closure_not_compared : compared .closure = false := rfl
theorem binding_not_compared : compared .binding = false := rfl
theorem state_not_compared : compared .state = false := rfl

theorem skipped_is_notComparable : notComparable .skipped = true := rfl
theorem closure_is_notComparable : notComparable .closure = true := rfl
theorem binding_is_notComparable : notComparable .binding = true := rfl
theorem plain_is_comparable : notComparable .plain = false := rfl
theorem state_is_comparable : notComparable .state = false := rfl

end Class

def anyUnsafe : List Class → Bool
  | [] => false
  | c :: cs => c.notComparable || anyUnsafe cs

inductive Boundary where
  | gate
  | alwaysRerender
  | refused
  deriving DecidableEq, Repr

/-- `@AutoEquatableView`: an error emits nothing; any unsafe class
always re-renders; otherwise the equality gate is allowed. -/
def decideBoundary (classes : List Class) (hasError : Bool) : Boundary :=
  if hasError then .refused
  else if anyUnsafe classes then .alwaysRerender
  else .gate

theorem error_refuses (classes : List Class) :
    decideBoundary classes true = .refused := by
  simp [decideBoundary]

theorem error_refuses_even_when_unsafe (classes : List Class) (_ : anyUnsafe classes = true) :
    decideBoundary classes true = .refused := by
  simp [decideBoundary]

theorem unsafe_always_rerenders (classes : List Class) (h : anyUnsafe classes = true) :
    decideBoundary classes false = .alwaysRerender := by
  simp [decideBoundary, h]

theorem safe_uses_gate (classes : List Class) (h : anyUnsafe classes = false) :
    decideBoundary classes false = .gate := by
  simp [decideBoundary, h]

theorem anyUnsafe_of_skipped (rest : List Class) :
    anyUnsafe (.skipped :: rest) = true := by
  simp [anyUnsafe, Class.notComparable]

theorem anyUnsafe_of_closure (rest : List Class) :
    anyUnsafe (.closure :: rest) = true := by
  simp [anyUnsafe, Class.notComparable]

theorem anyUnsafe_of_binding (rest : List Class) :
    anyUnsafe (.binding :: rest) = true := by
  simp [anyUnsafe, Class.notComparable]

end AppMacros
