# 証明を日常の言葉で

> [問題](problem.md) ・ [仕様の説明](specs-ja.md)

数学の前提はない。ここでいう「証明」は、Lean という検査器に、モデルの上の約束を最後まで確認させた、という意味である。`sorry` や `admit` や `axiom` は置いていない。途中で「ここは正しいことにする」と逃げていない。

実行する。

```sh
cd proofs
lake build
```

CI の `Lean proofs` が同じことをする。あわせて、証明ファイルに `sorry`、`admit`、`axiom` が無いことを検索で確かめる。

## モデルと、本物の Swift のあいだ

Lean が確かめるのは、格納プロパティの分類と、比較と、更新ゲートを Lean の言葉で書いた模型である。プロパティの個数に上限はない。リストの長さは何でもよい。

Swift のテストが確かめるのは、マクロが実際に出すソースである。`==` にどの名前が出るか、危ない入力のときは普通の `body` になるか、である。

TLA+（`Specs/EqualityGate.tla`）が確かめるのは、比較に使う値が 0、1、2 のどれかである短い入力の列について、一回の更新と、列全体から読んだ結果が食い違わないことである。長さは 5 までである。

三つの検査は同じ物語の別のページである。Lean は個数の上限を外す。TLA+ は更新の時間の流れを、機械が全部の短い列で試す。Swift のテストは、生成されたコードがその物語どおりかを見る。Lean は Swift のコンパイラを動かさない。そこが境目である。

## 分類

| 定理 | ふだんの言葉 | 対応するもの |
| --- | --- | --- |
| `plain_is_compared` | 普通の格納値は比較に入る | `ExpansionPropertySpec` の「plain は `==` に出る」 |
| `skipped_not_compared` `closure_not_compared` `binding_not_compared` `state_not_compared` | `@SkipEquatable`、クロージャ、binding、`@State` は比較に入らない | 同じテストの除外 |
| `skipped_is_notComparable` ほか | 除外・クロージャ・binding は、ゲートに使うと危ない。`@State` は危なくない | `@AutoEquatableView` の分かれ方 |
| `error_refuses` | エラーがある宣言には、何も出さない | 診断カタログ。エラーでは `==` が出ない |
| `error_refuses_even_when_unsafe` | 危ない入力があっても、エラーの方が先で、やはり何も出さない | 展開テスト。エラーがあると普通の `body` も出ない |
| `unsafe_always_rerenders` | 危ない入力が一つでもあれば、常に描き直す側になる | `ExpansionPropertySpec` の ordinary body |
| `safe_uses_gate` | 危ない入力が無ければ、比較のゲートを付けてよい | 同じテストの gate |
| `anyUnsafe_of_skipped` `anyUnsafe_of_closure` `anyUnsafe_of_binding` | その三つは、リストのどこにあっても危ない側に倒す | 上と同じ |

## 生成される比較

部品どうしの「等しい」が、自分自身と等しく、左右を入れ替えても同じで、A と B、B と C が等しければ A と C も等しい、という性質を持つなら、それらを `&&` でつないだ比較も同じ性質を持つ。個数は何個でもよい。

| 定理 | ふだんの言葉 | 対応するもの |
| --- | --- | --- |
| `generatedEq_refl` `generatedEq_symm` `generatedEq_trans` | 生成した `==` は、部品の比較がそうであるかぎり、普通の「等しい」になる | `ExpansionPropertySpec` の等価関係。部品が `Nat` のときは `natChain_iff_eq` |
| `projection_eq_plain_values` | 比較に出てくる値は、普通の格納値だけで、書いてある順である | 展開テストが名前の順を見る |
| `projection_cons_skipped` ほか | 除外、クロージャ、binding、`@State` は、先頭にあっても比較の列に入らない | 上と同じ |
| `skipped_change_keeps_projection` | `@SkipEquatable` の値だけを変えても、比較の結果は変わらない | 「無視した項目を変えても等しい」 |
| `plain_change_breaks_projection` | 普通の値を変えると、除外がどうであっても、比較は等しくなくなる | 「比べる項目を変えると等しくない」 |
| `foldAnd_perm` `comparison_order_irrelevant` | `&&` でつなぐ順番を入れ替えても、はい・いいえは変わらない | 宣言順で出しても、別の順で考えても結果は同じ |
| `generated_eq_iff_projection` | 数が同じなら、`==` が真なのは比較に使う値の列が同じときだけである | 展開が投影と一致すること |

## 更新ゲート

これは TLA+ の `Step` と `Snapshot` を、長さの上限なしで書いたものである。`replay` は一回ずつ更新する書き方、`historySnap` は列全体から「最後に比較値が変わった場所」を読む書き方である。

| 定理 | ふだんの言葉 | 対応するもの |
| --- | --- | --- |
| `replay_eq_history` | 一回ずつの更新と、列全体から読んだ結果は、どんな長さでも一致する | TLA+ の `StepAgrees`。あちらは長さ 5 までを全部試す |
| `example_same_compared_keeps_first_excluded` | 比較値が同じで、無視した値だけが変わったら、画面は最初の無視した値のまま、描画は 1 回 | TLA+ の同じ例 |
| `example_compared_change_shows_new_excluded` | 比較値が変わったら、新しい無視した値で描き、描画は 2 回 | TLA+ の同じ例 |
| `example_return_to_earlier_compared_is_new` | 前に見た比較値に戻っても、直前と違えば描き直す | TLA+ の同じ例 |
| `example_unchanged_compared_stays_on_first` | 比較値がずっと同じなら、最初の無視した値が残る | TLA+ の同じ例 |
| `gate_keeps_old_excluded_when_compared_matches` | ゲートを付けたまま比較値が同じだと、無視した値は古いままになり得る | TLA+ の「古くてよいのは、見せなくてよい値だけ」 |
| `rerender_uses_latest_excluded` | 常に描き直す側は、新しい無視した値を使う | `@AutoEquatableView` の ordinary body |
| `notComparable_class_observes_new_excluded` | 危ない分類が一つでもあれば、その「常に描き直す」側になり、新しい値が見える | `unsafe_always_rerenders` と ordinary body のテスト |

`NoStaleWhenExcludedTracksCompared`（無視した値が比較値と常に一緒に動くなら、画面の値は最新）は、`replay_eq_history` と「比較値が最後の入力の比較値になる」ことから同じ物語になる。TLA+ はそれを長さ 5 まで検査する。Lean は更新の二つの書き方があらゆる長さで一致することを証明する。

## 境目

Lean は模型を証明する。模型が Swift のマクロとずれたら、Lean は成功したまま、画面は間違いうる。そのずれを止めるのは、マクロ展開のテストと、マウントした View のテストである。TLA+ は模型の更新規則を、別の検査器でもう一度、ただし短い範囲で試す。
