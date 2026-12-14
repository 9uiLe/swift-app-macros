# AppMacros の設計

> [ドキュメント目次](README.md) ・ [利用ガイド](adoption.md)

AppMacros は、SwiftUI の View に渡す入力を比較し、入力が等しい場合の本体の再評価を抑制するためのライブラリ。一般の構造体にも、格納プロパティに基づく `Equatable` 準拠を提供する。

部品のプレビューをトークンや操作のたびに描き直すとき、省いてよい再計算と、省くと古い表示や古い操作が残る再計算を分ける。このライブラリがその境界を宣言から決める。

## 解く問題

親が View を作り直したとき、SwiftUI の `.equatable()` は前後の値が等しければ子の `body` を再評価しない。等しいと判断してよいのは、画面に出る内容と、操作したときに渡る値が同じときだけである。クロージャは比較できない。比較から黙って落とすと、ラベルは新しいのにボタンは前の動作のままになる。

## やらないこと

- クロージャそのものを比較しない。型エイリアスの中の関数型も解決しない
- 親が差し替えられる `@Binding` / `@Bindable` / `@ObservedObject` や、`@SkipEquatable` した子 View を比較境界の中に入れない
- 別 extension、継承した独自 protocol、モジュールの既定 actor 隔離は見ない
- SwiftUI の描画、部品ギャラリー、デザイントークンの保存はしない
- 速くなることは保証しない。保証するのは、比較が正直なときだけ境界を付けること

## 中心の概念

宣言は一度だけ分類し、その結果は次の三つに閉じる。

| 結果 | 意味 | 次にできること |
| --- | --- | --- |
| 比較の許可 (`EqualityProof`) | 比較対象が決まり、診断エラーがない | `==` と `Equatable` 準拠を出す |
| 通常更新 (`OrdinaryBodyProof`) | 親由来の入力に、比較すると古い操作や参照が残るものがある | `body` から `equatableBody` を返すだけ。`==` は出さない |
| 拒否 (`Refusal`) | 診断エラーがある | 追加の宣言を出さない。診断だけ返す |

許可の値は、拒否された宣言からは作れない。通常更新の値は `==` を持たない。マクロの各入口はこの三つを漏れなく受け取る。

比較対象は格納プロパティを一度分類した結果から決まる。「除外した入力がある」「親が差し替えられる」は、その分類から導く。呼び出し側で別の真偽値を立てない。

この分け方は [Decision Contract Architecture](https://github.com/9uiLe/decision-cntract-architecture) の考え方に沿う。操作の結果を閉じた型にし、結果ごとに次に許す操作を分ける。仕様を足したときに、受け忘れがコンパイルで分かるようにする。予約サンプルの Capability や Handler の実装はコピーしていない。このライブラリの判断は宣言ひとつに対する純粋な関数で、時間の流れがあるのは SwiftUI の更新ゲートだけである。ゲートの「再評価してよいか」は [TLA+ のモデル](../Specs/EqualityGate.tla) が受け持つ。

## 公開 API の契約

各マクロが足す宣言と、診断を出して宣言を足さない条件。診断の文言と細かい例は各リファレンスにある。

| API | 展開する形 | 診断を出して展開しないとき |
| --- | --- | --- |
| `@Equatable` | 比較対象を宣言順に `lhs.a == rhs.a && ...` とした `==`。隔離できた型はメンバ、それ以外は extension。`Equatable` を直接書いていなければ準拠を足す。対象が空なら `return true` | 構造体以外、引数が直書きの case / `nil` でない、準拠の隔離が不一致、単純な名前でない格納、`#if` 内の比較対象、関数型を内包する型、手書きの `==`。エラーが一つでもあれば `==` も準拠も出さない |
| `@SkipEquatable` | 宣言は足さない。印だけ | peer マクロの通常の制約（一つの格納プロパティ） |
| `EquatableBodyView` | 既定の `body` が `.equatable()` を付ける。利用者は `equatableBody` を書く。SwiftUI が無い環境では同名の空プロトコルになり、更新は抑制しない | プロトコル自体はマクロではない。`@Equatable` と併用したときの `@Binding` / `@Bindable` / `@ObservedObject`、直接書いた `body` はエラーで `==` を出さない |
| `@AutoEquatableView` | 親入力がみな比較できるとき、MainActor の `==` と `EquatableBodyView` 準拠。比較できない親入力があるときは `var body: some View { equatableBody }` だけで、`Equatable` にはしない | `View` でない、`body` を直接書いた、`equatableBody` がない。これらはエラーでどちらも出さない |

空の比較 (`return true`) は、クロージャや `@SkipEquatable` だけで対象が無くなったとき警告する。`@State` など SwiftUI が管理する wrapper だけのときは警告しない。それらの変化はゲートの下で無効化される。

`@Equatable` を、生成した `==` が既にある宣言にもう一度付けるとエラーになり、二つ目の `==` は出ない。同じ入力に対する展開結果は決まっていて、何度実行しても同じになる。

## 公開 API の役割

| API | 契約 |
| --- | --- |
| [`@Equatable`](equatable.md) | 比較対象の格納プロパティから `==` と `Equatable` 準拠を生成する |
| [`@SkipEquatable`](skip-equatable.md) | 指定した格納プロパティを比較対象から除外する |
| [`EquatableBodyView`](equatable-body-view.md) | 既定の `body` に `.equatable()` を適用し、内容を `equatableBody` で受け取る |
| [`@AutoEquatableView`](auto-equatable-view.md) | 親入力が安全に比較可能な View だけに比較境界を追加する |

`.equatable()` は、前後の View が等しい場合に子の更新を抑制する比較境界を作る。`@Equatable` は比較を提供し、通常の `View` では使用箇所で `.equatable()` を適用する。`EquatableBodyView` は、この比較境界を View の定義に含める。

## 比較が表すもの

生成する `==` は、選定した格納プロパティを宣言順に比較する。比較対象には、表示と操作の意味を決める入力を含める。等しいと判定した View は、親から渡された内容を引き続き使用してもよいことが前提となる。

クロージャや明示的に除外した値の変化は、比較結果に影響しない。除外したコールバックが異なる対象を操作する場合は、その対象の識別子などを比較対象の入力に含める。共有する可変参照を比較しても、変更前の値のスナップショットは得られない。

SwiftUI が管理する状態・環境は、親からの値入力とは別の依存関係を持つ。既知の dynamic property wrapper は、actor 隔離や `==` の配置にかかわらず比較対象から除外する。`EquatableBodyView` では、親が参照先を差し替えられる `@ObservedObject`、`@Bindable`、`@Binding` を診断エラーにする。

## Actor 隔離

通常の `struct Row: View` には、MainActor に隔離した `==` と `Equatable` 準拠を生成する。検出できる global actor 型には同じ actor の隔離を適用する。明示的に隔離を選ぶ API は `.mainActor` と `.nonisolated`。

一般の構造体では、actor をマクロが選定できなければ extension に無注釈の比較と準拠を生成し、コンパイラの隔離推論に従う。`.extension` は配置だけを指定し、隔離は自動選択する。

隔離された準拠は、その actor の文脈で利用する。型の隔離、`==` の隔離、準拠の隔離は別々の契約であり、生成コードでは対応する actor を明示する。言語規則と SwiftUI の公開 API による根拠は、[actor 隔離の設計](actor-isolation.md)にまとめている。

## 構文解析の境界

マクロが調べる範囲は、属性を付けた構造体の宣言。別 extension、型エイリアスの実体、任意の継承 protocol、利用側モジュールの既定隔離設定は解決しない。SwiftUI の wrapper と protocol は名前で認識する。

検出できる曖昧な入力には診断を返す。比較対象になる `#if` 内の格納プロパティ、関数型を内包する値、競合する手書きの `==` などはエラー。エラーのある宣言には比較関数も追加準拠も生成しない。型の準拠や actor アクセスの最終的な適否は Swift コンパイラが検査する。

## 実装の構成

| ファイル | 担当 |
| --- | --- |
| [公開マクロ宣言](../Sources/AppMacros/EquatableMacro.swift) | 引数と利用条件 |
| [EquatableBodyView.swift](../Sources/AppMacros/EquatableBodyView.swift) | 比較境界を含む View protocol と MainActor の内部 View |
| [EquatableMacro.swift](../Sources/AppMacrosMacros/EquatableMacro.swift) | `@Equatable` の入口。比較の許可か拒否かを漏れなく受け取る |
| [AutoEquatableViewMacro.swift](../Sources/AppMacrosMacros/AutoEquatableViewMacro.swift) | 比較境界、通常更新、拒否の三つを漏れなく受け取る |
| [ExpansionDecision.swift](../Sources/AppMacrosMacros/ExpansionDecision.swift) | 分類済みの宣言から許可・通常更新・拒否を作り、許可からだけコードを出す |
| [MemberSurvey.swift](../Sources/AppMacrosMacros/MemberSurvey.swift) | 格納入力の分類。危険な親入力と空比較の警告はここから導く |
| [EquatableSyntax.swift](../Sources/AppMacrosMacros/EquatableSyntax.swift) | 型・宣言の構文判定、アクセス修飾、型パラメーター制約 |
| [EquatableDiagnostic.swift](../Sources/AppMacrosMacros/EquatableDiagnostic.swift) | エラー、警告、Fix-it |

member と extension の両方の入口が同じ展開計画を使用する。診断の通知は extension 側に集約する。比較対象の解析は隔離の選定から独立している。

## 検証の構成

| 対象 | 実行可能な仕様 |
| --- | --- |
| 生成形・公開範囲・型パラメーター | [EquatableMacroTests.swift](../Tests/AppMacrosTests/EquatableMacroTests.swift) |
| Actor 選定・準拠の整合性・Fix-it | [EquatableIsolationTests.swift](../Tests/AppMacrosTests/EquatableIsolationTests.swift) |
| 比較対象・除外・不正な宣言 | [EquatablePropertyTests.swift](../Tests/AppMacrosTests/EquatablePropertyTests.swift) |
| コンパイルされた比較・隔離された入力 | [EquatableRuntimeTests.swift](../Tests/AppMacrosTests/EquatableRuntimeTests.swift) |
| EquatableBodyView の展開・状態の扱い | [EquatableBodyViewTests.swift](../Tests/AppMacrosTests/EquatableBodyViewTests.swift) |
| 自動境界の選択と通常更新へのフォールバック | [AutoEquatableViewTests.swift](../Tests/AppMacrosTests/AutoEquatableViewTests.swift) |
| マウント済み View の再評価・MainActor 上の比較 | [RenderSuppressionTests.swift](../Tests/AppMacrosTests/RenderSuppressionTests.swift) |
| 診断を一つずつ入力に結び、エラーでは宣言を出さない | [DiagnosticCatalogSpec.swift](../Tests/AppMacrosTests/Spec/DiagnosticCatalogSpec.swift) |
| 比較対象、除外、決定性、等価関係、二度目の付与の拒否 | [ExpansionPropertySpec.swift](../Tests/AppMacrosTests/Spec/ExpansionPropertySpec.swift) |
| 許可の値を作れる場所と、入口の分岐の漏れ | [DecisionShapeSpec.swift](../Tests/AppMacrosTests/Spec/DecisionShapeSpec.swift) |
| 比較が同じなら body を再評価しない、という時間方向の約束 | [EqualityGate.tla](../Specs/EqualityGate.tla) |

主張ごとに、主に保証する検査は一つにする。展開がどの名前を比較するかは Swift の仕様テスト、その比較のもとで再評価を省けるかは TLA+ のモデル、実際にマウントした View の再評価は macOS の描画テストが受け持つ。平易な説明と実行方法は [仕様の説明](specs-ja.md) にある。

描画テストは macOS の `NSHostingView` を使用する。iOS はビルドで検証する。マクロの仕様テストと TLA+ のモデルは Linux でも実行する。コマンドと開発時の規約は [CONTRIBUTING.md](../CONTRIBUTING.md) を参照。
