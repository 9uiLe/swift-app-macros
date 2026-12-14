------------------------------ MODULE EqualityGate ------------------------------
\* When may a SwiftUI view skip re-evaluating its body?
\*
\* An input has two parts:
\*   c  the compared projection, the values generated == looks at
\*   e  everything == ignores (a closure, a skipped child, and similar)
\*
\* The body runs for the first input. It runs again only when c changes.
\* If c stays the same, the excluded snapshot from the previous evaluation
\* stays on screen. That is safe only when an excluded change does not need
\* to be shown. @AutoEquatableView refuses the gate in that situation.
\*
\* Snapshot reads that rule off the whole history.
\* Step is the same rule written as one update.
\* The named examples fix what the rule means. StepAgrees checks that the
\* two writings still match for every short history.

EXTENDS Naturals, Sequences, FiniteSets

CONSTANT MaxLen
ASSUME MaxLen >= 1

VARIABLE history

Input == [c: 0..2, e: 0..2]

IsChange(seq, j) ==
  IF j = 1 THEN TRUE ELSE seq[j].c /= seq[j - 1].c

RenderedIndex(seq) ==
  CHOOSE j \in 1..Len(seq):
    /\ IsChange(seq, j)
    /\ \A k \in (j + 1)..Len(seq): ~IsChange(seq, k)

EvalCount(seq) ==
  Cardinality({k \in 1..Len(seq): IsChange(seq, k)})

Snapshot(seq) ==
  LET j == RenderedIndex(seq)
  IN [c |-> seq[Len(seq)].c, e |-> seq[j].e, evals |-> EvalCount(seq)]

Step(state, inp) ==
  IF inp.c = state.c
  THEN state
  ELSE [c |-> inp.c, e |-> inp.e, evals |-> state.evals + 1]

TypeOK ==
  /\ history \in Seq(Input)
  /\ Len(history) \in 1..MaxLen

Init == \E inp \in Input: history = <<inp>>

Next ==
  \/ /\ Len(history) < MaxLen
     /\ \E inp \in Input: history' = Append(history, inp)
  \/ /\ Len(history) = MaxLen
     /\ UNCHANGED history

Spec == Init /\ [][Next]_history

\* One update agrees with the history rule.
StepAgrees ==
  \/ Len(history) < 2
  \/ Step(Snapshot(SubSeq(history, 1, Len(history) - 1)), history[Len(history)])
       = Snapshot(history)

\* If the excluded value changes exactly when the compared value changes,
\* the value on screen is the latest one. Nothing has been left behind.
NoStaleWhenExcludedTracksCompared ==
  (\A i \in 1..Len(history): history[i].e = history[i].c)
    => Snapshot(history).e = history[Len(history)].e

\* Same compared value, new excluded value: keep the first snapshot. One evaluation.
ASSUME Snapshot(<<[c |-> 0, e |-> 0], [c |-> 0, e |-> 1]>>)
         = [c |-> 0, e |-> 0, evals |-> 1]

\* Compared value changes: show the new excluded snapshot. Second evaluation.
ASSUME Snapshot(<<[c |-> 0, e |-> 0], [c |-> 1, e |-> 2]>>)
         = [c |-> 1, e |-> 2, evals |-> 2]

\* Returning to an earlier compared value is a new evaluation.
\* The gate remembers the last compared value, not every value it has seen.
ASSUME Snapshot(<<[c |-> 0, e |-> 0], [c |-> 1, e |-> 1], [c |-> 0, e |-> 2]>>)
         = [c |-> 0, e |-> 2, evals |-> 3]

\* Three inputs, compared value unchanged: the first excluded snapshot remains.
ASSUME Snapshot(<<[c |-> 1, e |-> 0], [c |-> 1, e |-> 1], [c |-> 1, e |-> 2]>>)
         = [c |-> 1, e |-> 0, evals |-> 1]

=============================================================================
