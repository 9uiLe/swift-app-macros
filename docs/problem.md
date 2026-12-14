# The problem this library solves / このライブラリが解く問題

English follows, then Japanese. The two sections say the same thing.

## English

AppMacros is a home for coding patterns the owner wants to reuse. It is closer to a lint than to an application framework: each macro says "this is how I write this," and the compiler checks that the declaration matches.

### The pain

The same conventions get copied from app to app. Hand-written `==` is the example that keeps going wrong.

- A new stored property is added and the comparison is not. Two views look equal and the screen keeps the old one.
- A closure is compared by accident, or it is dropped without anyone deciding that the old closure is still the right action.
- `@Binding`, `@Bindable`, and `@ObservedObject` are parent-owned. Leaving them out of `==` and still installing `.equatable()` keeps the previous subscription after the parent replaces the source.
- An AI, or the author on a tired evening, can write a comparison that type-checks and is still subtly wrong. The mistake shows up as a stale control, not as a compiler error.

Doing this once in a macro means the next app, and the next generated edit, get the same decision.

### What the library is

A growing set of enforced conventions. `@Equatable`, `@SkipEquatable`, `EquatableBodyView`, and `@AutoEquatableView` are the ones that exist today. A later macro belongs here when it encodes another pattern of the same kind: a small, repeated decision that is easy to get subtly wrong, with a mechanical expansion and a diagnostic when the declaration is not honest.

The library does not try to be every Swift style rule. It generates code and refuses unsafe cases. It does not format source, and it does not police names.

### When to add a macro

Add one when all of these hold:

1. The pattern already shows up more than once, or it is about to, across apps.
2. Getting it wrong still compiles, and the bad result is a stale view, a dropped action, or a comparison that ignores a field that matters.
3. The macro can decide from the declaration in front of it. It does not need a whole-program analysis.
4. There is a closed outcome: emit the pattern, or diagnose and emit nothing. A boolean the call site must remember to check is not enough.

### When it belongs in SwiftLint instead

Use SwiftLint when the rule does not generate the pattern. Naming, indentation, a forbidden free function, or "do not write this syntax" are lint. AppMacros writes the implementation the author would have written, and it refuses the cases where that implementation would lie.

### What each macro guarantees, and what it does not

| API | It guarantees | It does not guarantee |
| --- | --- | --- |
| `@Equatable` | `==` mentions exactly the plain stored properties, in declaration order. Closures, `@SkipEquatable`, and known SwiftUI wrappers are left out. An error emits no `==` and no conformance. | A faster frame. That the caller remembered `.equatable()`. That a closure left out of `==` is still the right action when the compared values match. |
| `@SkipEquatable` | The marked stored property is not part of generated `==`. On `@AutoEquatableView`, the view does not take the equality gate. | That skipping is safe. The author still has to be sure the screen stays correct when that value changes alone. |
| `EquatableBodyView` | The default `body` applies `.equatable()`. Call sites do not have to remember it. | A parent-swappable `@Binding`, `@Bindable`, or `@ObservedObject`. Those are errors. |
| `@AutoEquatableView` | If any parent input is a closure, a skip, or a replaceable binding, the view is an ordinary `body` and is not `Equatable`. Otherwise it gets the equality gate. | A speedup. A reading of typealiases or other extensions. |

The proofs in [`proofs/`](../proofs/) check the decision on lists of any length. They check the model. The Swift expansion tests check that the macros emit the Swift that model describes. The gap is written in [the Japanese proof guide](proofs-ja.md).

## 日本語

AppMacros は、作者がアプリをまたいで繰り返したい書き方を置いておく場所である。アプリの土台というより、lint に近い。各マクロは「ここではこう書く」と宣言し、その宣言から外れていたらコンパイラが止める。

### 困っていること

同じ決まりが、アプリごとに手でコピーされる。手書きの `==` は、そのなかで何度も静かに壊れる。

- 格納プロパティを足したのに比較へ足し忘れる。二つの View は等しいことになり、画面は古い方のまま残る。
- クロージャを比較してしまう。あるいは、古いクロージャのままでよいかを決めないまま比較から落とす。
- `@Binding` や `@Bindable`、`@ObservedObject` は親が差し替えられる。それらを `==` から外したまま `.equatable()` を付けると、親が参照を取り換えたあとも前の購読が残る。
- AI も、疲れた夜の作者も、型は通るが少しだけ間違った比較を書ける。間違いはコンパイラエラーではなく、古いボタンとして現れる。

この判断をマクロに一度書いておけば、次のアプリでも、次の生成された修正でも、同じ判断になる。

### ライブラリの役割

守らせたい決まりを、少しずつ足していく置き場である。今あるのは `@Equatable`、`@SkipEquatable`、`EquatableBodyView`、`@AutoEquatableView`。次のマクロを足すのは、同じ種類の決まりがもう一つできたときである。宣言を見ただけで決められ、間違えると古い画面や落とした操作になる、そういう小さい判断。

すべての Swift の流儀をここへは集めない。ここがやるのは、コードを生成することと、危ない宣言を拒否することである。整形や名前の規則はしない。

### マクロを足してよいとき

次を全部満たすときだけ足す。

1. その書き方が、アプリをまたいで何度も出る。あるいは、これから何度も出る。
2. 間違えてもコンパイルは通る。悪い結果は、古い View、押しても届かない操作、比べるべき項目の抜けである。
3. 目の前の宣言だけを見て決められる。プログラム全体の解析は要らない。
4. 結果が閉じている。パターンを出すか、診断して何も出さないか。呼び出し側が真偽値を覚えている必要のある形にはしない。

### SwiftLint に置くとき

パターンを生成しない規則は SwiftLint である。名前、インデント、ファイル先頭の関数の禁止、「この構文は書くな」は lint である。AppMacros は、作者が手で書いていた実装を出し、その実装が嘘になる場合は出さない。

### 各マクロが保証することと、保証しないこと

| API | 保証すること | 保証しないこと |
| --- | --- | --- |
| `@Equatable` | `==` は、普通の格納プロパティだけを、宣言の順に比べる。クロージャ、`@SkipEquatable`、既知の SwiftUI wrapper は入らない。エラーのときは `==` も準拠も出さない。 | 速くなること。呼び出し側が `.equatable()` を付けたこと。比較から外したクロージャが、比べた値が同じときに正しい操作であり続けること。 |
| `@SkipEquatable` | 印を付けた格納プロパティは、生成した `==` に入らない。`@AutoEquatableView` では比較のゲートを付けない。 | 外してよいこと。その値だけが変わったときに画面が正しく残るかは、書いた人が引き受ける。 |
| `EquatableBodyView` | 既定の `body` が `.equatable()` を付ける。使う場所で付け忘れない。 | 親が差し替えられる `@Binding`、`@Bindable`、`@ObservedObject`。これらはエラーになる。 |
| `@AutoEquatableView` | クロージャ、除外、差し替えられる binding が一つでもあれば、普通の `body` になり `Equatable` にはしない。なければ比較のゲートを付ける。 | 速くなること。型エイリアスや別の extension の中身を読むこと。 |

[`proofs/`](../proofs/) の証明は、格納プロパティが何個でも、この判断が成り立つことをモデルの上で確かめる。マクロの展開テストは、生成される Swift がそのモデルどおりであることを確かめる。その境目は [証明の説明](proofs-ja.md) に書いた。
