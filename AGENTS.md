# AGENTS.md — エージェント作業規約

## 情報配置の原則: 「一番長生きする場所」に書く

同じ情報でも、置き場所によって寿命と信頼性が変わる。コードの生成・変更・レビュー・コミットでは、情報の種類ごとに以下の置き場所を使うこと。

| 情報の種類 | 置き場所 | 書き方 |
| --- | --- | --- |
| **How** — 処理がどう動くか | コード本体 | 命名と構造で表現する。コメントで動作を説明しない |
| **What** — 何を満たすべきか | テストコード | テスト名とアサーションで仕様を宣言する(実行可能な仕様書) |
| **Why** — なぜこの変更が必要か | コミットログ | 背景・動機・トレードオフをコミットメッセージ本文に書く |
| **Why Not** — なぜ素直な書き方を避けたか | コードコメント | コードから読み取れない制約と、検討して却下した代替案だけを書く |

### 実践チェックリスト

コメントを書く・残す前に判定する:

1. 動作の説明(How)になっていないか → コメントを消し、命名・関数分割で表現する
2. 仕様の宣言(What)になっていないか → テスト名・アサーションに移す
3. 変更理由(Why)になっていないか → コミットメッセージに移す
4. 残ってよいのは **Why Not** のみ — 非自明な制約、罠、検討して却下した代替案とその理由

補足:

- 公開 API の `///` ドキュメントコメント(DocC)は利用者向けの API 契約であり、この規則の削除対象ではない。ただし実装の How 説明に寄っている場合は、契約(保証・制約・注意点)中心に書き直す
- テスト名は「満たすべき振る舞い」が文として読めるように書く。実装の詳細ではなく観察可能な振る舞いを宣言する
- コミットメッセージ本文には Why を書く。変更内容の列挙(What/How)は diff とテストが語るので書かない

## 機械が確かめる仕様

公開契約の概要は [docs/design.md](docs/design.md)。各仕様が何を保証するかと実行方法は [docs/specs-ja.md](docs/specs-ja.md)。仕様を弱めて実装に合わせない。契約を変えるときだけ仕様を変え、その理由をコミットメッセージに書く。

| 仕様 | 保証の持ち主 | 実行 |
| --- | --- | --- |
| [DiagnosticCatalogSpec.swift](Tests/AppMacrosTests/Spec/DiagnosticCatalogSpec.swift) | 診断ごとに、それを出す入力がある。エラーでは `==` も準拠も出さない | `swift test --filter DiagnosticCatalogSpec` |
| [ExpansionPropertySpec.swift](Tests/AppMacrosTests/Spec/ExpansionPropertySpec.swift) | 生成した `==` は比較対象そのもの。除外は比較に出ない。エラーでは何も出さない。同じ入力は同じ結果。二度目の `@Equatable` は拒否する。生成した比較は等価関係である | `swift test --filter ExpansionPropertySpec` |
| [DecisionShapeSpec.swift](Tests/AppMacrosTests/Spec/DecisionShapeSpec.swift) | `EqualityProof` と `OrdinaryBodyProof` を作れるのは `ExpansionDecision.swift` だけ。マクロ入口は結果の分岐を `default` で受けない | `swift test --filter DecisionShapeSpec` |
| [EqualityGate.tla](Specs/EqualityGate.tla) | 比較に使う値が同じなら body は再評価されない。比較が変われば再評価され、除外していた値もその時点のものになる | `bash scripts/check-equality-gate.sh` |
| [proofs/](proofs/) | 格納プロパティが何個でも、比較は等価関係で、危ない分類は常に描き直す。`sorry` / `admit` / `axiom` は禁止 | `cd proofs && lake build` |

`swift test` は上の Swift 仕様をまとめて実行する。CI は pull request ごとに Linux で `swift test` とゲートのモデルを実行する。macOS の描画テストは、マウントした View の再評価だけを受け持つ。モデルが仮定する「`==` が見る項目」を、描画テストで確かめ直さない。

入口の `switch` に `default` を足さない。`hasUnsafeParentInput` をマクロ入口で分岐に使わない。危険な親入力は `ViewBoundaryOutcome.ordinary` として扱う。

## ファイル先頭の関数は書かない

Swift の関数は、型の中の `static func` にする。構造体でも、ケースのない enum でもよい。ファイルの先頭に置く `func`、`private func`、`public func` は書かない。ソース、マクロ実装、テスト、仕様の補助コード、すべて同じである。

演算子の宣言（`infix operator` など）はこの禁止の対象ではない。型の中にあるメソッドも対象ではない。

この規則は [.swiftlint.yml](.swiftlint.yml) の `no_top_level_free_function` がエラーにする。行頭の `func` だけを見るので、インデントされたメソッドや、文字列・コメントの中の `func` は拾わない。CI の `SwiftLint` ジョブが pull request ごとに実行し、違反があると失敗する。

```sh
bash scripts/check-swiftlint.sh
```

[decision-cntract-architecture](https://github.com/9uiLe/decision-cntract-architecture) の実装はコピーしない。閉じた結果や、結果ごとに次の操作を分ける、という考え方だけを使う。

Lean の証明に `sorry`、`admit`、`axiom` を書かない。模型の証明であり、マクロ展開のテストの代わりにはならない。説明は [docs/proofs-ja.md](docs/proofs-ja.md)。
