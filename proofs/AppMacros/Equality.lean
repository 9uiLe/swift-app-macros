import AppMacros.Decision

namespace AppMacros

/-- Values `==` actually reads: plain stored inputs, in declaration order. -/
def projection {α : Type} : List (Class × α) → List α
  | [] => []
  | (.plain, v) :: rest => v :: projection rest
  | (_, _) :: rest => projection rest

theorem projection_cons_plain {α : Type} (v : α) (rest : List (Class × α)) :
    projection ((.plain, v) :: rest) = v :: projection rest := rfl

theorem projection_cons_skipped {α : Type} (v : α) (rest : List (Class × α)) :
    projection ((.skipped, v) :: rest) = projection rest := rfl

theorem projection_cons_closure {α : Type} (v : α) (rest : List (Class × α)) :
    projection ((.closure, v) :: rest) = projection rest := rfl

theorem projection_cons_binding {α : Type} (v : α) (rest : List (Class × α)) :
    projection ((.binding, v) :: rest) = projection rest := rfl

theorem projection_cons_state {α : Type} (v : α) (rest : List (Class × α)) :
    projection ((.state, v) :: rest) = projection rest := rfl

theorem projection_eq_plain_values {α : Type} (fields : List (Class × α)) :
    projection fields = (fields.filter (fun p => p.fst = .plain)).map Prod.snd := by
  induction fields with
  | nil => rfl
  | cons head rest ih =>
    cases head with
    | mk c v =>
      cases c <;> simp [projection, List.filter, ih]

/-- Pairwise comparison along two lists of the same shape.
This is the `&&` chain the macro emits, for an arbitrary component relation. -/
inductive Pairwise {α : Type} (r : α → α → Prop) : List α → List α → Prop where
  | nil : Pairwise r [] []
  | cons {x y xs ys} : r x y → Pairwise r xs ys → Pairwise r (x :: xs) (y :: ys)

def GeneratedEq {α : Type} (r : α → α → Prop)
    (left right : List (Class × α)) : Prop :=
  Pairwise r (projection left) (projection right)

theorem pairwise_refl {α : Type} (r : α → α → Prop) (hrefl : ∀ a, r a a) :
    ∀ xs, Pairwise r xs xs := by
  intro xs
  induction xs with
  | nil => exact .nil
  | cons x xs ih => exact .cons (hrefl x) ih

theorem pairwise_symm {α : Type} (r : α → α → Prop)
    (hsymm : ∀ a b, r a b → r b a) :
    ∀ {xs ys}, Pairwise r xs ys → Pairwise r ys xs := by
  intro xs ys h
  induction h with
  | nil => exact .nil
  | cons hxy _ ih => exact .cons (hsymm _ _ hxy) ih

theorem pairwise_trans {α : Type} (r : α → α → Prop)
    (htrans : ∀ a b c, r a b → r b c → r a c) {xs ys zs : List α}
    (hxy : Pairwise r xs ys) (hyz : Pairwise r ys zs) : Pairwise r xs zs := by
  induction hxy generalizing zs with
  | nil =>
      cases hyz
      exact .nil
  | cons hhead _ ih =>
      cases hyz with
      | cons hmid hrest => exact .cons (htrans _ _ _ hhead hmid) (ih hrest)

theorem generatedEq_refl {α : Type} (r : α → α → Prop) (hrefl : ∀ a, r a a)
    (fields : List (Class × α)) :
    GeneratedEq r fields fields :=
  pairwise_refl r hrefl (projection fields)

theorem generatedEq_symm {α : Type} (r : α → α → Prop)
    (hsymm : ∀ a b, r a b → r b a)
    {left right : List (Class × α)}
    (h : GeneratedEq r left right) :
    GeneratedEq r right left :=
  pairwise_symm r hsymm h

theorem generatedEq_trans {α : Type} (r : α → α → Prop)
    (htrans : ∀ a b c, r a b → r b c → r a c)
    {a b c : List (Class × α)}
    (hab : GeneratedEq r a b) (hbc : GeneratedEq r b c) :
    GeneratedEq r a c :=
  pairwise_trans r htrans hab hbc

/-- Boolean form of the emitted `&&` chain, for any length. -/
def foldAnd : List Bool → Bool
  | [] => true
  | b :: bs => b && foldAnd bs

theorem bool_and_comm (a b : Bool) : (a && b) = (b && a) := by
  cases a <;> cases b <;> rfl

theorem bool_and_assoc (a b c : Bool) : ((a && b) && c) = (a && (b && c)) := by
  cases a <;> cases b <;> cases c <;> rfl

theorem and_left_comm (a b c : Bool) : (a && (b && c)) = (b && (a && c)) := by
  cases a <;> cases b <;> cases c <;> rfl

theorem foldAnd_append (xs ys : List Bool) :
    foldAnd (xs ++ ys) = (foldAnd xs && foldAnd ys) := by
  induction xs with
  | nil => simp [foldAnd]
  | cons x xs ih =>
      simp [foldAnd, ih]
      rw [← bool_and_assoc]

theorem foldAnd_swap_blocks (xs ys : List Bool) :
    foldAnd (xs ++ ys) = foldAnd (ys ++ xs) := by
  induction xs generalizing ys with
  | nil => simp [foldAnd]
  | cons x xs ih =>
      have hL : foldAnd ((x :: xs) ++ ys) = (x && foldAnd (xs ++ ys)) := by
        simp [foldAnd]
      rw [hL, ih, foldAnd_append, and_left_comm]
      simp [foldAnd, foldAnd_append]

theorem foldAnd_perm {xs ys : List Bool} (h : List.Perm xs ys) : foldAnd xs = foldAnd ys := by
  induction h with
  | nil => rfl
  | cons _ _ ih => simp [foldAnd, ih]
  | swap x y _ =>
      simp [foldAnd]
      rw [and_left_comm x y]
  | trans _ _ ih1 ih2 => exact Eq.trans ih1 ih2

def componentBits : List Nat → List Nat → List Bool
  | [], _ => []
  | _, [] => []
  | x :: xs, y :: ys => (x == y) :: componentBits xs ys

theorem componentBits_append (xs ys xs' ys' : List Nat) (h : xs.length = ys.length) :
    componentBits (xs ++ xs') (ys ++ ys') =
      componentBits xs ys ++ componentBits xs' ys' := by
  induction xs generalizing ys with
  | nil =>
      cases ys with
      | nil => rfl
      | cons _ _ => simp at h
  | cons x xs ih =>
      cases ys with
      | nil => simp at h
      | cons y ys =>
          simp [componentBits, ih ys (by simp at h; exact h)]

/-- Reordering two blocks of stored values does not change the boolean `==`. -/
theorem comparison_order_irrelevant (xs ys xs' ys' : List Nat)
    (h : xs.length = ys.length) (h' : xs'.length = ys'.length) :
    foldAnd (componentBits (xs ++ xs') (ys ++ ys')) =
      foldAnd (componentBits (xs' ++ xs) (ys' ++ ys)) := by
  have h1 := componentBits_append xs ys xs' ys' h
  have h2 := componentBits_append xs' ys' xs ys h'
  rw [h1, h2, foldAnd_swap_blocks]

def natChain (xs ys : List Nat) : Bool :=
  foldAnd (componentBits xs ys)

theorem natChain_iff_eq : ∀ xs ys, xs.length = ys.length → (natChain xs ys = true ↔ xs = ys) := by
  intro xs
  induction xs with
  | nil =>
      intro ys hlen
      cases ys with
      | nil => simp [natChain, componentBits, foldAnd]
      | cons _ _ =>
          simp [List.length] at hlen
  | cons x xs ih =>
      intro ys hlen
      cases ys with
      | nil => simp [List.length] at hlen
      | cons y ys =>
          have htail : xs.length = ys.length := by
            simp [List.length] at hlen
            exact hlen
          constructor
          · intro hchain
            cases hxy : x == y with
            | false =>
                simp [natChain, componentBits, foldAnd, hxy] at hchain
            | true =>
                have hrest : natChain xs ys = true := by
                  simp [natChain, componentBits, foldAnd, hxy] at hchain
                  exact hchain
                have hxs : xs = ys := (ih ys htail).mp hrest
                have hx : x = y := Nat.eq_of_beq_eq_true hxy
                simp [hx, hxs]
          · intro heq
            injection heq with hx hxs
            subst hx
            subst hxs
            simp [natChain, componentBits, foldAnd]
            exact (ih xs (by rfl)).mpr rfl

theorem generated_eq_iff_projection (left right : List (Class × Nat))
    (hlen : (projection left).length = (projection right).length) :
    natChain (projection left) (projection right) = true ↔
      projection left = projection right :=
  natChain_iff_eq (projection left) (projection right) hlen

theorem skipped_change_keeps_projection (v w : Nat) (rest : List (Class × Nat)) :
    projection ((Class.skipped, v) :: rest) = projection ((Class.skipped, w) :: rest) := rfl

theorem plain_change_breaks_projection (v w : Nat) (rest : List (Class × Nat))
    (h : v ≠ w) :
    projection ((Class.plain, v) :: rest) ≠ projection ((Class.plain, w) :: rest) := by
  intro same
  simp [projection] at same
  exact h same

end AppMacros
