# collections-kizu 実装手順書

## 実装中に変えたこと

この手順書の本文は書いたときのままである。今のコードは、次の点で本文と違う。

- 使わなかった所有権を持つ値は、`spare` 配列ではなく、密な配列の末尾（dead tail）に預ける。`collections::internal::dense` の `add`・`park`・`take`・`retire` で扱い、コンテナに `spare` フィールドはない。
- `at_mut_or_put` は `?&var V` を返す（null は返さない）。連想配列には `put_if_absent` と `put_if_absent_bytes` もあり、`ensure` は作らなかった。
- ライブラリの panic は `std::testing::fail` で起こす。std に公開の panic がないためである。
- treap に `retire`、`park`、`key_at`、`count_le` を足した。
- 補助のメソッドは、利用者が呼べないように非公開の関数にした。公開するメソッドは `pub fn (self: …)` と書く。
- ヒープに、全要素を順に見る `item_at` を足した。
- ヒープの速さの基準は、公式例 `06_dijkstra.kizu` の `heap_push`・`heap_pop` を写した `bench/heap_official.kizu` にした。
- `pub` のないフィールドを持つ構造体は、`compare` がコンパイル時に `missing field` で拒む。

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 競プロで手書きしているヒープ、連想配列、順序つき集合などを、Kizu v0.23.0 のライブラリ `collections` として作り、GitHub に公開する。

**Architecture:**
- 比べ方とハッシュは、公開モジュール `collections::compare` にまとめる。コンパイル時に型を読み、整数、`string::String`、`pub` のフィールドを持つ構造体を扱う。
- 各コンテナは、`std::array::Array<T>` を詰めて使う「密な配列」の上に作る。所有権を持つ値は、末尾と入れ替えてから取り除いて出し入れする。
- 順序つきの3モジュールは、内部の treap（`collections::internal::treap`）を共有する。ハッシュの2モジュールは、内部のハッシュ表（`collections::internal::hashtable`）を共有する。

**Tech Stack:** Kizu v0.23.0（linux-amd64）、bash、GitHub Actions

**Spec:** `docs/superpowers/specs/2026-12-04-collections-kizu-design.md`

## Global Constraints

- Kizu は v0.23.0 だけを対象にする。
  - 取得元：`https://github.com/kizu-lang/kizu/releases/download/v0.23.0/kizu-v0.23.0-linux-amd64.tar.gz`
  - SHA-256：`96096f18499c010cabd0642f8bc51871e7907ad5b73ffcaa2616f7ae69bc0566`
- 開発機では `scripts/install-kizu.sh` が `$HOME/.local/opt/kizu-v0.23.0` に入れる。スクリプトは `KIZU` 環境変数（既定 `$HOME/.local/opt/kizu-v0.23.0/bin/kizu`）を使う。
- パッケージ
  - `kizu.toml` は `[package] name = "collections"`、`version = "0.1.0"`、`[modules] paths = ["src"]` とする。
  - モジュールは `src/<module>/<module>.kizu` に置く。
  - 内部のモジュールは `src/internal/<name>/<name>.kizu` に置く。`collections::internal::<name>` としてパッケージの中からだけ import できる（確かめ済み）。
- 公開するのは次の10モジュールである。
  - 設計書の9つ：`heap`、`deque`、`hash_set`、`hash_map`、`ordered_set`、`ordered_multiset`、`ordered_map`、`sorting`、`bitset`
  - 加えて `compare`。ソートのモジュール名は `sorting` とする。`std::sort` とぶつけないためである。
- API の形
  - メモリは `var r: mem::Region` で受け取る。`Allocator` を受け取る `_alloc` 系は作らない。
  - 生成は `pub fn new<...>(var r: mem::Region)`、後片付けは `fn (move self: X) deinit(var r: mem::Region) -> void` とする。
  - 読むだけの操作は借用（`?&T`）で返す。取り出しは move で `?T` を返す。
- 比べる要素とキーに入れられるのは、次の3種類である。
  - 整数型：`i8 i16 i32 i64 u8 u16 u32 u64 isize usize`
  - `string::String`
  - `pub` のフィールドだけでこの3種類を組み合わせた構造体
  - 比べ方：整数は `<`、`String` はバイト列の辞書順、構造体はフィールドの宣言順の辞書順とする。
- 値（`hash_map` と `ordered_map` の V）は型を問わない。所有権を持つ値も入る。
- 所有権を持つ値を、ライブラリの型引数つきのコードの中で捨てることはできない（確かめ済み）。使わなかった値は、コンテナが持つ `spare: array::Array<K>` に `push` して預かる。`comptime if std::meta::is_owner<K>() { ... } else {}` で、所有権のない型ではこの処理をしない。預かった値は、リージョンが閉じるときか `deinit` で解放される。
- キーが `String` のときだけ使える `_bytes` メソッドは、`comptime if K == type<string::String> { ... } else { std::meta::unsupported<K>(); ... }` で書く。比較関数を渡して作ったコンテナで順序つきの `_bytes` メソッドを呼んだら、`collections: _bytes lookups need the default order` で panic する。
- Kizu v0.23.0 の書き方の注意（すべて確かめ済み）：
  - `s.as_bytes()` と `mem::region_allocator(var r)` は、`let` で受けてから使う。
  - 所有権を持つ値を渡すときは `move x` と書く。構造体リテラルのフィールドでも同じである。
  - `var r` を渡す呼び出しの引数の中で、もう一度 `var r` を使わない。`let` で先に受ける。
  - 型引数つき構造体のフィールドは、型引数つきの関数かメソッドの中でだけ読む。テストや利用者のコードからはメソッドで読む。
  - `array::Array<?T>` は作れない（「optional `?K` cannot be a static argument yet」）。空き枠の代わりに、密な配列と、末尾との入れ替えによる削除を使う。
  - `?fn(T, T) -> bool` は構造体のフィールドにできる。
  - 型引数つきの関数（`compare::less<i64>`）は値として渡せない。
  - 整数リテラルは i64 の範囲に限られる。u64 の定数は `cast<u64>(-7046029254386353131)`（= `0x9E3779B97F4A7C15`）のように書く。u64 のかけ算は桁あふれで折り返す。
  - 所有権を持つ値が入った `?T` を返り値として受けたら、`if x |v| { ... }` で受ける。`let _ =` では捨てられない。
  - 所有権のない値の返り値は、文として無視できる（`h.pop();`）。
  - モジュールの中に `test` を書くと `std::testing` の import が要る。そのため、テストは `tests/<module>_test.kizu` に分け、`kizu test --package . tests/<module>_test.kizu` で走らせる。
- `kizu lint .` を通す。`//` のコメントは書かない。`///` は、`internal` 以外の公開されたもののすぐ上にだけ書く。
- コミットの前に `kizu fmt --write` で整える。`scripts/check.sh` が `kizu fmt --check`、`kizu lint .`、全テストを走らせる。
- コミットメッセージは `prefix: 日本語の対応内容` の形にする（例：`feat: ヒープを足す`）。末尾に `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` を付ける。
- README と docs は日本語で書く。

## Review Focus

1. **空のコンテナ**
   - `pop`、`top`、`first`、`kth`、`lower_bound`、`get` は、空なら null（`count_less` は 0）を返し、止まらない。
   - `_or_panic` だけが panic する。
   - 各タスクの「empty」テストで確かめる。
2. **削除を重ねたあとの `String`**
   - 末尾との入れ替えで節点や要素が動いても、残った `String` の中身と順序が壊れない。
   - Task 4・5・6 の「strings survive removals」テストで確かめる。
3. **偏った入力**
   - 同じキーばかりの多重集合とソート。
   - 下位ビットがそろったハッシュのキー（`i * 2^20`）。
   - 昇順に入れ続ける順序つき集合。
   - どれも正しく、遅くならない。Task 4・5・6・7 のテストと、Task 9 のベンチマークで確かめる。
4. **整数の端の値**
   - i64 の最小値と最大値、負の数が、比較、ハッシュ、ソート、二分探索で正しく扱われる。
   - Task 1・7 のテストで確かめる。
5. **使い方の誤り**
   - 比較関数を渡したコンテナでの `_bytes` 検索、範囲外の `bitset` 添字、空の `pop_or_panic` は、決めた文言で panic する。
   - `pub` のない構造体は、型名を含むコンパイルエラーになる。
   - `tests/must_panic/` と `tests/compile_fail/` で確かめる（Task 1・2・5・8）。

---

### Task 1: リポジトリの土台と `compare`

**Files:**
- Create: `kizu.toml`、`LICENSE`、`.gitignore`
- Create: `scripts/install-kizu.sh`、`scripts/check.sh`
- Create: `.github/workflows/check.yml`
- Create: `src/compare/compare.kizu`
- Test: `tests/compare_test.kizu`、`tests/compile_fail/no_pub_fields.kizu`、`tests/compile_fail/no_pub_fields.expect`

**Interfaces:**
- Produces（`collections::compare`）:
  - `pub fn less<T>(a: T, b: T) -> bool`
  - `pub fn equal<T>(a: T, b: T) -> bool`
  - `pub fn hash<T>(seed: u64, value: T) -> u64`
  - `pub fn hash_bytes(seed: u64, bytes: []u8) -> u64`
  - `pub fn compare_bytes<T>(value: T, probe: []u8) -> i64`
    - T は `string::String` だけ。-1・0・1 を返す。
    - 同じ seed なら `hash<string::String>(seed, s) == hash_bytes(seed, s のバイト列)` が成り立つ。
- Produces（スクリプト）:
  - `scripts/check.sh` は、`tests/*_test.kizu` を `kizu test --package .` で走らせる。
  - `tests/compile_fail/*.kizu` は、`kizu check --package .` が失敗し、stderr に同名の `.expect` の1行目が含まれることを確かめる。
  - `tests/must_panic/*.kizu` は、`kizu run --package .` が 0 以外で終わり、stderr に同名の `.expect` の1行目が含まれることを確かめる。

- [ ] **Step 1: 土台を作る**
  - `kizu.toml`：Global Constraints の内容にする。
  - `LICENSE`：`https://creativecommons.org/publicdomain/zero/1.0/legalcode.txt` の全文を置く。
  - `.gitignore`：`.build/` を書く。
  - `scripts/install-kizu.sh`：取得、SHA-256 の照合、展開を行う。入っていれば何もしない。照合に失敗したら 0 以外で終わる。
  - `scripts/check.sh`：`set -euo pipefail` で書く。`src`・`tests`・`bench` のうち存在するディレクトリの全 `.kizu` に `fmt --check` をかけ、`lint .` と、Interfaces の3種類のテストを走らせる。
  - `.github/workflows/check.yml`：
    - `on: [push, pull_request]`、`permissions: contents: read`、`runs-on: ubuntu-24.04` とする。
    - `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1` を使う。
    - `scripts/install-kizu.sh` と `scripts/check.sh` を走らせる。

- [ ] **Step 2: Kizu を入れる**

  Run: `scripts/install-kizu.sh && $HOME/.local/opt/kizu-v0.23.0/bin/kizu version`
  Expected: `kizu v0.23.0` を含む行が出る。

- [ ] **Step 3: 失敗するテストを書く**

  `tests/compare_test.kizu` に、次のテストを書く。

  ```kizu
  struct P {
      pub a: i64,
      pub b: i64,
  }

  struct Q {
      pub p: P,
      pub name: string::String,
  }
  ```

  | テスト名 | 確かめること |
  | --- | --- |
  | `"less orders integers"` | `less<i64>(-5, 3)` が真。`less<i64>(3, 3)` が偽。`less<u8>(1, 2)` が真。`less<i64>(-9223372036854775807 - 1, 9223372036854775807)` が真。 |
  | `"less orders strings by bytes"` | `"apple" < "apricot"`、`"ab" < "abc"` が真。`"b" < "abc"` が偽。`String` は `string::from_bytes(var r, ...)` で作る。 |
  | `"less orders structs by declared fields"` | `P{1,9} < P{2,0}`、`P{2,1} < P{2,3}` が真。`P{2,3} < P{2,3}` が偽。 |
  | `"less handles nested structs and string fields"` | `Q{P{1,1},"b"} < Q{P{1,1},"c"}` が真。`Q{P{1,2},"a"} < Q{P{1,1},"z"}` が偽。 |
  | `"equal compares every field"` | `equal<P>(P{1,2}, P{1,2})` が真。`equal<P>(P{1,2}, P{1,3})` が偽。String と Q でも同様。 |
  | `"hash agrees with equal"` | seed `12345` で、等しい P と Q と String のハッシュが等しい。`P{1,2}` と `P{2,1}` のハッシュが異なる。 |
  | `"hash of a string matches hash_bytes"` | `hash<string::String>(7, s) == hash_bytes(7, "abc")`。s は `"abc"`。 |
  | `"hash mixes integers that share low bits"` | `i * 1048576`（i = 0..1023）のハッシュの下位10ビットに、512 種類以上の値が出る。 |
  | `"compare_bytes orders a string against bytes"` | s = `"b"` で、`compare_bytes(s, "a") == 1`、`(s, "b") == 0`、`(s, "c") == -1`、`(s, "bb") == -1`。 |

  `tests/compile_fail/no_pub_fields.kizu` には、`struct NoPub { a: i64 }` を `compare::less<NoPub>` に渡す `main` を書く。
  `.expect` の1行目は `does not support type \`NoPub\`` とする。

- [ ] **Step 4: テストが失敗することを確かめる**

  Run: `scripts/check.sh`
  Expected: `collections::compare` が見つからないというエラーで失敗する。

- [ ] **Step 5: `src/compare/compare.kizu` を書く**
  - 型の分け方：`comptime if T == type<string::String>` → `comptime if std::meta::has_public_fields<T>()`（`comptime for std::meta::public_fields<T>() |f|` で再帰する）→ 整数10型の `comptime if T == type<...>` → `std::meta::unsupported<T>()` の順に分ける。
  - 整数のハッシュ：splitmix64 の仕上げ処理（定数 `0x9E3779B97F4A7C15`、`0xBF58476D1CE4E5B9`、`0x94D049BB133111EB`）を `seed ^ cast<u64>(value)` にかける。定数は i64 の負の数として書いて `cast<u64>` する。
  - 構造体のハッシュ：フィールドのハッシュを順に混ぜる。
  - バイト列のハッシュ：8バイトずつ読んで混ぜ、最後に長さも混ぜる。
  - 公開する関数には、それぞれ1〜3行の `///` を付ける。

- [ ] **Step 6: テストが通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: `test: ok`、`lint: ok`。compile_fail の照合も通る。

- [ ] **Step 7: コミットする**

  ```bash
  git add -A && git commit -m "feat: リポジトリの土台と比較・ハッシュのモジュールを作る"
  ```

### Task 2: `heap`

**Files:**
- Create: `src/heap/heap.kizu`
- Test: `tests/heap_test.kizu`、`tests/must_panic/heap_pop_or_panic.kizu`、`.expect`

**Interfaces:**
- Consumes: `compare::less<T>`
- Produces（`collections::heap`）:
  - `pub struct Heap<T>`。フィールドは `items: array::Array<T>`、`less: ?fn(T, T) -> bool`、`max_first: bool`。
  - `pub fn new<T>(var r: mem::Region) -> Heap<T>`：小さいものから出る。
  - `pub fn new_max<T>(var r: mem::Region) -> Heap<T>`：大きいものから出る。
  - `pub fn with_less<T>(var r: mem::Region, less: fn(T, T) -> bool) -> Heap<T>`：`less(a, b)` が真なら a が先に出る。
  - `fn (var self: Heap<T>) push(var r: mem::Region, move value: T) -> void`
  - `fn (var self: Heap<T>) pop() -> ?T`
  - `fn (var self: Heap<T>) pop_or_panic() -> T`：空なら `collections::heap: pop from an empty heap` で panic する。
  - `fn (self: Heap<T>) top() -> ?&T`
  - `fn (self: Heap<T>) len() -> i64`
  - `fn (self: Heap<T>) is_empty() -> bool`
  - `fn (move self: Heap<T>) deinit(var r: mem::Region) -> void`

- [ ] **Step 1: 失敗するテストを書く**

  `tests/heap_test.kizu` に書く。`State` は `struct State { pub dist: i64, pub v: i64 }` とする。

  | テスト名 | 確かめること |
  | --- | --- |
  | `"heap pops integers smallest first"` | 5, 1, 4, 1, 3 を入れると、1, 1, 3, 4, 5 の順に出て、その次は null。 |
  | `"new_max pops largest first"` | 同じ入力で 5, 4, 3, 1, 1 の順に出る。 |
  | `"heap orders structs by declared fields"` | `State{3,1}`、`State{1,9}`、`State{1,2}` を入れると、v が 2, 9, 1 の順に出る。 |
  | `"with_less uses the given order"` | `fn by_v_desc(a: State, b: State) -> bool { return a.v > b.v; }` を渡すと、v が 9, 2, 1 の順に出る。 |
  | `"heap holds strings"` | `"pear"`、`"apple"`、`"fig"` を入れると、`"apple"`、`"fig"`、`"pear"` の順に出る。 |
  | `"empty heap"` | 新しいヒープで、`pop()` と `top()` が null、`is_empty()` が真、`len()` が 0。 |
  | `"heap matches a naive array under random operations"` | 下の説明のとおり。 |
  | `"deinit releases a heap built in a var region"` | 下の説明のとおり。 |

  - `"heap matches a naive array under random operations"`：`std::rand::Rng::new(1)` で 2000 回の操作を行う。`below(3) == 0` なら pop、それ以外なら `below(1000)` を push する。毎回、配列を線形に探した最小値と pop の結果、`len` が一致する。
  - `"deinit releases a heap built in a var region"`：`var r = mem::region(mem::page_backing());` で作り、push してから `h.deinit(var r); r.deinit();` する。コンパイルが通って動けばよい。

  `tests/must_panic/heap_pop_or_panic.kizu` は、空の `pop_or_panic()` を呼ぶ。`.expect` の1行目は `collections::heap: pop from an empty heap` とする。

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: `collections::heap` が見つからないというエラーで失敗する。

- [ ] **Step 3: `src/heap/heap.kizu` を書く**

  `items` の上の二分ヒープにする。比べるのは `fn (self: Heap<T>) before(a: T, b: T) -> bool` の1か所にまとめる（`less` があればそれ、`max_first` なら `compare::less<T>(b, a)`、それ以外は `compare::less<T>(a, b)`）。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: ヒープを足す"
  ```

### Task 3: `deque`

**Files:**
- Create: `src/deque/deque.kizu`
- Test: `tests/deque_test.kizu`

**Interfaces:**
- Produces（`collections::deque`）:
  - `pub struct Deque<T>`。フィールドは `front: array::Array<T>`（逆順に持つ）と `back: array::Array<T>`。
  - `pub fn new<T>(var r: mem::Region) -> Deque<T>`
  - `fn (var self: Deque<T>) push_back(var r: mem::Region, move value: T) -> void`
  - `fn (var self: Deque<T>) push_front(var r: mem::Region, move value: T) -> void`
  - `fn (var self: Deque<T>) pop_back(var r: mem::Region) -> ?T`
  - `fn (var self: Deque<T>) pop_front(var r: mem::Region) -> ?T`
    - 片方が空になったら、もう片方の半分を移すために `r` を使う。
  - `fn (self: Deque<T>) front() -> ?&T`、`fn (self: Deque<T>) back() -> ?&T`
  - `fn (self: Deque<T>) at(index: i64) -> ?&T`：0 が先頭。
  - `fn (var self: Deque<T>) at_mut(index: i64) -> ?&var T`
  - `fn (self: Deque<T>) len() -> i64`、`fn (self: Deque<T>) is_empty() -> bool`
  - `fn (move self: Deque<T>) deinit(var r: mem::Region) -> void`

- [ ] **Step 1: 失敗するテストを書く**

  | テスト名 | 確かめること |
  | --- | --- |
  | `"deque works as a queue"` | 1..5 を `push_back` すると、`pop_front` で 1..5 の順に出る。 |
  | `"deque works from both ends"` | `push_front(1)`、`push_front(2)`、`push_back(3)` で、`at(0..2)` が 2, 1, 3。`pop_back` は 3、`pop_front` は 2 を返す。 |
  | `"front and back see across the halves"` | `push_back` だけで 3 個入れたとき、`front()` が最初の値、`back()` が最後の値。 |
  | `"at_mut writes in place"` | `at_mut(1)` で書き換えた値を `at(1)` で読める。 |
  | `"deque holds strings"` | `"a"`、`"b"`、`"c"` を両端から出し入れした結果が、期待どおりの順になる。 |
  | `"empty deque"` | `pop_front`、`pop_back`、`front`、`back`、`at(0)` がすべて null。 |
  | `"deque matches a naive array under random operations"` | 下の説明のとおり。 |

  `"deque matches a naive array under random operations"`：`Rng::new(2)` で 3000 回、4種類の操作を等確率で行う。値は `below(1000)` とする。素朴な配列（先頭への追加は作り直し）と、毎回 `len` と `at(0)`、`at(len-1)` が一致する。

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: `collections::deque` が見つからないというエラーで失敗する。

- [ ] **Step 3: `src/deque/deque.kizu` を書く**

  配列2本の両端キューにする。片方が空のときに取り出すと、もう片方の要素の半分を、順序を保ったまま移す（償却 O(1)）。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: 両端キューを足す"
  ```

### Task 4: `hash_set` と `hash_map`

**Files:**
- Create: `src/internal/hashtable/hashtable.kizu`、`src/hash_set/hash_set.kizu`、`src/hash_map/hash_map.kizu`
- Test: `tests/hash_set_test.kizu`、`tests/hash_map_test.kizu`

**Interfaces:**
- Consumes: `compare::equal<T>`、`compare::hash<T>`、`compare::hash_bytes`、`compare::compare_bytes<T>`
- Produces（`collections::hash_set`）:
  - `pub struct HashSet<K>`
  - `pub fn new<K>(var r: mem::Region) -> HashSet<K>`
  - `fn (var self: HashSet<K>) insert(var r: mem::Region, move key: K) -> bool`：入れたら真。すでにあれば偽で、渡されたキーは `spare` に預ける。
  - `fn (var self: HashSet<K>) remove(key: K) -> ?K`
  - `fn (self: HashSet<K>) contains(key: K) -> bool`
  - `fn (self: HashSet<K>) contains_bytes(key: []u8) -> bool`
  - `fn (var self: HashSet<K>) remove_bytes(key: []u8) -> ?K`
  - `fn (self: HashSet<K>) key_at(index: i64) -> ?&K`
    - 0 ≤ index < len で全要素を1回ずつ見られる。順序は決めない。削除すると変わる。
  - `len`、`is_empty`、`deinit(var r)`：heap と同じ形。
- Produces（`collections::hash_map`）:
  - `pub struct HashMap<K, V>`
  - `pub fn new<K, V>(var r: mem::Region) -> HashMap<K, V>`
  - `fn (var self: HashMap<K, V>) put(var r: mem::Region, move key: K, move value: V) -> ?V`：前の値を返す。キーがあったときは、渡されたキーを預ける。
  - `fn (var self: HashMap<K, V>) put_bytes(var r: mem::Region, key: []u8, move value: V) -> ?V`：新しく入れるときだけ `string::from_bytes` でキーを作る。
  - `fn (self: HashMap<K, V>) get(key: K) -> ?V`：所有権のない値用。
  - `fn (self: HashMap<K, V>) at(key: K) -> ?&V`
  - `fn (var self: HashMap<K, V>) at_mut(key: K) -> ?&var V`
  - `fn (var self: HashMap<K, V>) at_mut_or_put(var r: mem::Region, move key: K, move default: V) -> &var V`：使わなかった key と default は預ける。
  - `fn (self: HashMap<K, V>) contains(key: K) -> bool`
  - `fn (var self: HashMap<K, V>) remove(key: K) -> ?V`：取り除いたキーは預ける。
  - `get_bytes`、`at_bytes`、`at_mut_bytes`、`contains_bytes`、`remove_bytes`：引数を `key: []u8` にした版。
  - `key_at(index) -> ?&K`、`value_at(index) -> ?&V`、`value_at_mut(index) -> ?&var V`
  - `len`、`is_empty`、`deinit(var r)`
- 内部のハッシュ表（`collections::internal::hashtable`）の API は、このタスクの中で決めてよい。次の作りにする。
  - キーと値は密な配列に持つ。削除は末尾との入れ替えで行う。
  - 枠の表（`array::Array<i64>`、空きは -1）は、オープンアドレス法の線形探査にする。
  - 容量は2のべき乗にし、使用率を 1/2 以下に保つ。
  - 削除は後方シフトで行い、墓標は使わない。
  - 要素ごとのハッシュは覚えておく。
  - seed は、作るときに `std::process::unix_millis()` を `compare::hash<i64>` に通して決める。

- [ ] **Step 1: 失敗するテストを書く**

  `struct Point { pub x: i64, pub y: i64 }` を使う。

  | テスト名 | 確かめること |
  | --- | --- |
  | `"hash_set inserts, finds and removes integers"` | insert 3 は真、もう一度 insert 3 は偽、`contains(3)` は真、`remove(3)` は 3、その後 `contains(3)` は偽。 |
  | `"hash_set holds struct keys"` | `Point{1,2}` を入れると `contains(Point{1,2})` が真、`contains(Point{2,1})` が偽。 |
  | `"hash_set holds strings and finds them by bytes"` | `"apple"` を入れると `contains_bytes("apple")` が真。同じ文字列をもう一度 insert すると偽で、`len` は 1。`remove_bytes("apple")` で取り出した String のバイト列が `"apple"`。 |
  | `"hash_map put returns the previous value"` | `put(1, 10)` は null、`put(1, 20)` は 10 を返し、`get(1)` は 20。 |
  | `"hash_map at_mut updates in place"` | `at_mut(1)` で値に 5 を足すと、`get(1)` が 25。 |
  | `"hash_map counts words with string keys"` | `"a"`、`"b"`、`"a"` を `at_mut_or_put(var r, s, 0)` で数えると、`get_bytes("a") == 2`、`get_bytes("b") == 1`。`put_bytes("c", 7)` のあと `get_bytes("c") == 7`。 |
  | `"hash_map holds arrays as values"` | `HashMap<i64, array::Array<i64>>` で、`at_mut_or_put(var r, 1, 空の配列)` に 5 と 6 を push すると、`at(1)` の `len` が 2。 |
  | `"iteration visits every entry once"` | 0..99 を入れて 0..49 の偶数を消したあと、`key_at` で集めた和が、残ったキーの和と一致する。 |
  | `"keys that share low bits"` | `i * 1048576`（i = 0..19999）をすべて入れ、すべて見つかり、`len` が 20000。 |
  | `"strings survive removals"` | `"k0"`〜`"k299"` を入れ、`Rng::new(4)` で選んだ 150 個を `remove_bytes` で消す。残りがすべて `contains_bytes` で見つかり、消したものは見つからない。 |
  | `"hash containers match a naive array under random operations"` | `Rng::new(3)` で 5000 回、キー `below(300)` に insert・remove・contains を行い、素朴な配列と結果と `len` が一致する。hash_map では put・remove・get で同様に確かめる。 |
  | `"empty hash containers"` | `get`、`at`、`remove`、`key_at(0)` が null、`contains` が偽。 |

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: モジュールが見つからないというエラーで失敗する。

- [ ] **Step 3: 内部のハッシュ表、`hash_set`、`hash_map` を書く**

  `at_mut_or_put` のように借用を返す形がコンパイルを通らないときは、`fn (var self) ensure(var r, move key: K, move default: V) -> void` と `at_mut` の組で置き換える。置き換えた理由を、コミットメッセージとタスクの報告に書く。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: ハッシュ集合とハッシュ表の連想配列を足す"
  ```

### Task 5: 内部の treap と `ordered_set`

**Files:**
- Create: `src/internal/treap/treap.kizu`、`src/ordered_set/ordered_set.kizu`
- Test: `tests/ordered_set_test.kizu`、`tests/must_panic/ordered_bytes_with_less.kizu`、`.expect`

**Interfaces:**
- Consumes: `compare::less<T>`、`compare::compare_bytes<T>`
- Produces（`collections::internal::treap`。Task 6 も使う）:
  - `pub struct Treap<K>`
    - 節点は密な配列に持つ：`keys: array::Array<K>`。
    - 構造は `left`・`right`・`parent`・`size: array::Array<i64>`（-1 はなし）と `prio: array::Array<u64>` で持つ。
    - ほかに `root: i64`、`rng: u64`、`less: ?fn(K, K) -> bool` を持つ。
  - `pub fn new<K>(var r: mem::Region, less: ?fn(K, K) -> bool) -> Treap<K>`
  - `fn (self: Treap<K>) before(a: K, b: K) -> bool`
  - `fn (self: Treap<K>) len() -> i64`
  - `fn (self: Treap<K>) key(node: i64) -> &K`
  - `fn (var self: Treap<K>) insert(var r: mem::Region, move key: K) -> i64`
    - 常に新しい節点を足す。等しいキーがあれば、その後ろに置く。
    - 新しい節点の番号（その時点の len-1）を返す。
  - `fn (var self: Treap<K>) remove(node: i64) -> K`
    - 節点を外してキーを返す。
    - 番号が末尾（len-1）だった節点は、番号 `node` に移る。
    - 値を別の配列に持つ呼び出し側は、同じ `swap(node, len-1)` と `pop()` をする。
  - 次の関数は、どれも節点の番号を返し、なければ -1 を返す。
    - `find(key: K)`：等しい節点のどれか。
    - `find_bytes(probe: []u8)`：K が String で、比較関数なしのときだけ使える。それ以外では Global Constraints の文言で panic する。
    - `lower_bound(key)`：key 以上で最初の節点。
    - `upper_bound(key)`：key より大きい最初の節点。
    - `floor(key)`：key 以下で最後の節点。
    - `prev(key)`：key より小さい最後の節点。
    - `kth(k: i64)`：0 始まりの順位。
    - `first()`、`last()`
  - `fn (self: Treap<K>) count_less(key: K) -> i64`
  - `fn (self: Treap<K>) count_less_bytes(probe: []u8) -> i64`：probe より小さいキーの数。
  - `fn (self: Treap<K>) count_le_bytes(probe: []u8) -> i64`：probe 以下のキーの数。
  - この2つは Task 6 の `count_bytes` 用で、使える条件は `find_bytes` と同じ。
  - `fn (move self: Treap<K>) deinit(var r: mem::Region) -> void`
- Produces（`collections::ordered_set`）:
  - `pub struct OrderedSet<K>`。フィールドは `tree: treap::Treap<K>`、`spare: array::Array<K>`。
  - `pub fn new<K>(var r: mem::Region) -> OrderedSet<K>`
  - `pub fn with_less<K>(var r: mem::Region, less: fn(K, K) -> bool) -> OrderedSet<K>`
  - `fn insert(var r, move key: K) -> bool`：重複なら偽で、キーを預ける。
  - `fn remove(key: K) -> ?K`
  - `fn contains(key: K) -> bool`
  - `fn contains_bytes(key: []u8) -> bool`、`fn remove_bytes(key: []u8) -> ?K`
  - `lower_bound`、`upper_bound`、`floor`、`prev`：どれも `(key: K) -> ?&K`。
  - `first() -> ?&K`、`last() -> ?&K`、`pop_first() -> ?K`、`pop_last() -> ?K`
  - `kth(k: i64) -> ?&K`、`count_less(key: K) -> i64`
  - `len`、`is_empty`、`deinit(var r)`

- [ ] **Step 1: 失敗するテストを書く**

  | テスト名 | 確かめること |
  | --- | --- |
  | `"ordered_set keeps keys sorted and unique"` | 5, 1, 3, 3 を入れると、2回目の 3 は偽。`len` は 3、`kth(0..2)` は 1, 3, 5。 |
  | `"bounds"` | {10, 20, 30} で、`lower_bound(20)=20`、`upper_bound(20)=30`、`floor(25)=20`、`prev(20)=10`。`lower_bound(31)` と `prev(10)` は null。 |
  | `"kth and count_less"` | 同じ集合で、`count_less(25)=2`、`count_less(5)=0`。`kth(3)` と `kth(-1)` は null。 |
  | `"pop_first and pop_last"` | 1, 2, 3 から、`pop_first` は 1、`pop_last` は 3 を返し、`len` は 1。 |
  | `"struct keys order by declared fields"` | `Point{2,1}`、`Point{1,5}`、`Point{1,2}` の `kth` 順が (1,2), (1,5), (2,1)。 |
  | `"with_less sorts descending"` | `fn desc(a: i64, b: i64) -> bool { return a > b; }` で、`first()` が最大値。 |
  | `"strings are found by bytes"` | `"b"`、`"a"` を入れると、`contains_bytes("a")` が真、`first()` のバイト列が `"a"`。`remove_bytes("b")` のあと `len` が 1。 |
  | `"ascending inserts stay balanced"` | 0..99999 を昇順に入れ、`kth(50000) == 50000`、`count_less(77777) == 77777`。 |
  | `"strings survive removals"` | `"s000"`〜`"s299"` を入れ、`Rng::new(5)` で選んだ 150 個を消す。`kth` で全部たどると昇順で、残ったものと一致する。 |
  | `"ordered_set matches a naive sorted array under random operations"` | 下の説明のとおり。 |
  | `"empty ordered_set"` | `first`、`last`、`kth(0)`、`lower_bound(0)`、`pop_first` が null、`count_less(0)` が 0。 |

  `"ordered_set matches a naive sorted array under random operations"`：`Rng::new(6)` で 3000 回、キー `below(500)` に insert・remove・lower_bound・upper_bound・floor・prev・kth・count_less を行う。ソート済みの素朴な配列と結果が一致する。

  `tests/must_panic/ordered_bytes_with_less.kizu` は、`with_less` で作った `OrderedSet<string::String>` に `contains_bytes` を呼ぶ。`.expect` の1行目は `collections: _bytes lookups need the default order` とする。

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: モジュールが見つからないというエラーで失敗する。

- [ ] **Step 3: treap と `ordered_set` を書く**
  - treap は、分割（split）と併合（merge）で作る。
  - 子を付け替えるたびに、`parent` と `size` を直す。
  - 節点を消したら、親をたどって根まで `size` を直す。
  - 末尾の節点を移したら、その親の子と、その子の親を付け替える。
  - 優先度は、`rng` を xorshift64 で進めて作る。種は固定の定数でよい。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: treap と順序つき集合を足す"
  ```

### Task 6: `ordered_multiset` と `ordered_map`

**Files:**
- Create: `src/ordered_multiset/ordered_multiset.kizu`、`src/ordered_map/ordered_map.kizu`
- Test: `tests/ordered_multiset_test.kizu`、`tests/ordered_map_test.kizu`

**Interfaces:**
- Consumes: Task 5 の `treap::Treap<K>` の全関数
- Produces（`collections::ordered_multiset`）:
  - `pub struct OrderedMultiset<K>`
  - `new<K>(var r)`、`with_less<K>(var r, less)`
  - `insert(var r, move key: K) -> void`
  - `count(key: K) -> i64`、`count_bytes(key: []u8) -> i64`
  - `remove_one(key: K) -> ?K`、`remove_one_bytes(key: []u8) -> ?K`
  - `remove_all(key: K) -> i64`：消した個数を返す。消したキーは預ける。
  - `contains`、`contains_bytes`、`lower_bound`、`upper_bound`、`floor`、`prev`、`first`、`last`、`pop_first`、`pop_last`、`kth`、`count_less`、`len`、`is_empty`、`deinit`：`ordered_set` と同じ形。`len`、`kth`、`count_less` は重複も数える。
- Produces（`collections::ordered_map`）:
  - `pub struct OrderedMap<K, V>`。フィールドは `tree`、`values: array::Array<V>`（節点の番号で引く）、`spare`。
  - `new<K, V>(var r)`、`with_less<K, V>(var r, less: fn(K, K) -> bool)`
  - `put`、`put_bytes`、`get`、`at`、`at_mut`、`at_mut_or_put`、`contains`、`remove`、`get_bytes`、`at_bytes`、`at_mut_bytes`、`contains_bytes`、`remove_bytes`：`hash_map` と同じ形。
  - `lower_bound`、`upper_bound`、`floor`、`prev`：どれも `(key: K) -> ?&K`。
  - `first_key() -> ?&K`、`last_key() -> ?&K`、`kth_key(k) -> ?&K`、`kth_value(k) -> ?&V`、`count_less(key) -> i64`
  - `len`、`is_empty`、`deinit(var r)`

- [ ] **Step 1: 失敗するテストを書く**

  | テスト名 | 確かめること |
  | --- | --- |
  | `"multiset keeps duplicates"` | 3, 1, 3, 3, 2 を入れると、`len` は 5、`count(3)` は 3、`kth(0..4)` は 1, 2, 3, 3, 3、`count_less(3)` は 2。 |
  | `"remove_one leaves the other copies"` | 上の状態から `remove_one(3)` で、`count(3)` が 2、`len` が 4。 |
  | `"remove_all removes every copy"` | `remove_all(3)` が 2 を返し、`contains(3)` が偽。 |
  | `"many equal keys"` | 7 を 20000 回入れ、`count(7)` が 20000。`remove_one` を 20000 回すると空になる。 |
  | `"multiset strings by bytes"` | `"x"` を2回入れると `count_bytes("x")` が 2。`remove_one_bytes("x")` で 1 になる。 |
  | `"multiset strings survive removals"` | `"s000"`〜`"s149"` をそれぞれ2回入れ、`Rng::new(9)` で選んだ 150 回を `remove_one_bytes` で消す。`kth` でたどった列が昇順で、素朴な配列と一致する。 |
  | `"ordered_map put, get and bounds"` | 10→"a"、30→"c"、20→"b" を入れると、`kth_key(1)` は 20、`kth_value(1)` のバイト列は "b"。`lower_bound(25)` は 30、`floor(25)` は 20。`put(20, "B")` は "b" を返す。 |
  | `"ordered_map at_mut_or_put and string keys"` | `"a"`、`"b"`、`"a"` を数えると `get_bytes("a") == 2`。`first_key()` のバイト列は `"a"`。 |
  | `"ordered_map holds arrays as values"` | 値の `array::Array<i64>` に push した `len` を `at` で読める。 |
  | `"ordered_map strings survive removals"` | キー `"s000"`〜`"s299"` に値 i を入れ、`Rng::new(10)` で選んだ 150 個を `remove_bytes` で消す。残りのキーと値の組がすべて正しく、`kth_key` の順が昇順。 |
  | `"multiset and map match naive arrays under random operations"` | `Rng::new(7)` と `Rng::new(8)` で 3000 回ずつ、キー `below(200)` に全操作を混ぜ、素朴な実装と一致する。 |
  | `"empty multiset and map"` | 取り出しと参照が null、`count` と `count_less` が 0。 |

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: モジュールが見つからないというエラーで失敗する。

- [ ] **Step 3: `ordered_multiset` と `ordered_map` を書く**

  `ordered_map` では、`tree.remove(node)` の直後に `values.swap(node, last)` と `values.pop()` を同じ順で行い、取り出した値を返す。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: 順序つき多重集合と順序つき連想配列を足す"
  ```

### Task 7: `sorting`

**Files:**
- Create: `src/sorting/sorting.kizu`
- Test: `tests/sorting_test.kizu`

**Interfaces:**
- Consumes: `compare::less<T>`、`compare::equal<T>`
- Produces（`collections::sorting`）:
  - `pub fn sort<T>(var values: array::Array<T>) -> void`
  - `pub fn sort_desc<T>(var values: array::Array<T>) -> void`
  - `pub fn sort_by<T>(var values: array::Array<T>, less: fn(T, T) -> bool) -> void`
  - `pub fn lower_bound<T>(values: array::Array<T>, key: T) -> i64`：`!(values[i] < key)` となる最初の i。なければ len。
  - `pub fn upper_bound<T>(values: array::Array<T>, key: T) -> i64`：`key < values[i]` となる最初の i。なければ len。
  - `pub fn lower_bound_by<T>(values: array::Array<T>, key: T, less: fn(T, T) -> bool) -> i64`、`pub fn upper_bound_by<T>(...)`
  - `pub fn unique<T>(var values: array::Array<T>) -> void`
    - ソート済みの配列から、隣り合う重複を除いて詰める。
    - 所有権を持つ T では `std::meta::unsupported<T>()` にする。

- [ ] **Step 1: 失敗するテストを書く**

  | テスト名 | 確かめること |
  | --- | --- |
  | `"sort orders integers including extremes"` | [3, -1, 9223372036854775807, 0, -9223372036854775807 - 1, 3] が、最小値、-1, 0, 3, 3, 最大値の順になる。 |
  | `"sort_desc and sort_by"` | `sort_desc` で降順になる。`sort_by` に `fn by_y(a: Point, b: Point) -> bool { return a.y < b.y; }` を渡すと y の昇順になる。 |
  | `"sort orders strings and structs"` | `"pear"`、`"apple"`、`"fig"` が辞書順になる。Point は (x, y) の辞書順になる。 |
  | `"sort handles sorted, reversed and equal inputs"` | 長さ 200000 の昇順、降順、全部同じ値、のこぎり形（i % 1000）の4つを並べ、どれも隣同士が昇順になる。 |
  | `"bounds"` | [1, 2, 2, 4] で、`lower_bound(2)=1`、`upper_bound(2)=3`、`lower_bound(5)=4`、`lower_bound(0)=0`、`upper_bound(4)=4`。 |
  | `"unique"` | [1, 1, 2, 3, 3, 3] が [1, 2, 3] になる。空の配列はそのまま。 |
  | `"sort matches insertion sort on random arrays"` | `Rng::new(11)` で、長さ 0〜300 の配列を 50 本作る（値は -1000〜999）。挿入ソートの結果と一致する。 |

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: モジュールが見つからないというエラーで失敗する。

- [ ] **Step 3: `src/sorting/sorting.kizu` を書く**

  `std::sort::strings` と同じイントロソートにする。中央値で軸を選んで `swap` で分割し、短い区間は挿入ソートにする。深さが上限を超えたらヒープソートに切り替え、同じ値の連続は1回で寄せる。比較は1か所にまとめる。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: ソートと二分探索を足す"
  ```

### Task 8: `bitset`

**Files:**
- Create: `src/bitset/bitset.kizu`
- Test: `tests/bitset_test.kizu`、`tests/must_panic/bitset_out_of_range.kizu`、`.expect`

**Interfaces:**
- Produces（`collections::bitset`）:
  - `pub struct Bitset`。フィールドは `words: array::Array<u64>` と `size: i64`。最後の語の、size を超えるビットは常に 0 にする。
  - `pub fn new(var r: mem::Region, size: i64) -> Bitset`：全ビット 0 で作る。
  - `len() -> i64`、`test(i: i64) -> bool`
  - `set(i: i64) -> void`、`reset(i: i64) -> void`、`flip(i: i64) -> void`
  - `count() -> i64`、`any() -> bool`、`none() -> bool`
  - `and_with(other: Bitset) -> void`、`or_with(other: Bitset) -> void`、`xor_with(other: Bitset) -> void`：長さが違えば panic する。
  - `shift_left(k: i64) -> void`、`shift_right(k: i64) -> void`：その場でずらす。長さは変えず、はみ出したビットは捨てる。
  - `or_shift_left(k: i64) -> void`：`self |= self << k` を、確保なしで上の語から行う。
  - `clone(var r: mem::Region) -> Bitset`、`fn (move self: Bitset) deinit(var r: mem::Region) -> void`
  - 範囲外の添字は `collections::bitset: index out of range` で panic する。

- [ ] **Step 1: 失敗するテストを書く**

  | テスト名 | 確かめること |
  | --- | --- |
  | `"set, reset, flip and count"` | size 130 で 0, 64, 129 を set、64 を reset、5 を flip すると、`count` は 3、`test(129)` は真。 |
  | `"and, or and xor"` | size 70 の2本で、3つの演算の結果が、素朴な bool 配列の計算と一致する。 |
  | `"shifts across words"` | k = 1, 63, 64, 65, 130 で、`shift_left` と `shift_right` の結果が素朴な配列と一致する。 |
  | `"or_shift_left does subset sums"` | size 16、bit 0 だけ立った状態で、3, 5, 7 の順に `or_shift_left` すると、立つビットが {0, 3, 5, 7, 8, 10, 12, 15}。 |
  | `"bits past the end stay clear"` | size 70 で 69 を set して `shift_left(1)` すると、`count` が 0、`none()` が真。 |
  | `"bitset matches a naive array under random operations"` | `Rng::new(12)` で size 200 に 2000 回の操作を行い、素朴な配列と一致する。 |

  `tests/must_panic/bitset_out_of_range.kizu` は `test(size)` を呼ぶ。`.expect` の1行目は `collections::bitset: index out of range` とする。

- [ ] **Step 2: 失敗を確かめる**

  Run: `scripts/check.sh`
  Expected: モジュールが見つからないというエラーで失敗する。

- [ ] **Step 3: `src/bitset/bitset.kizu` を書く**

  `count` は語ごとに SWAR の popcount で数える。

- [ ] **Step 4: 通ることを確かめる**

  Run: `kizu fmt --write src tests && scripts/check.sh`
  Expected: すべて通る。

- [ ] **Step 5: コミットする**

  ```bash
  git add -A && git commit -m "feat: ビット列を足す"
  ```

### Task 9: ベンチマーク、ShareOJ と同じ置き方の確認、README

**Files:**
- Create: `bench/*.kizu`（下の表）、`scripts/bench.sh`、`scripts/libdir-check.sh`、`docs/benchmarks.md`、`README.md`
- Modify: `.github/workflows/check.yml`（`scripts/libdir-check.sh` を足す）

**Interfaces:**
- Consumes: 全モジュールの公開 API

ベンチマークの共通の作り：
- 乱数は `std::rand::Rng::new(12345)` を使う。
- 最後にチェックサムを1行出す。最適化で処理が消えないようにするためである。

| ファイル | 中身 | 合格の条件 |
| --- | --- | --- |
| `heap_int.kizu` | i64 を 200000 個入れたあと、push と pop を半々に 200000 回行う。 | 1秒以内 |
| `heap_struct.kizu` | 同じ操作を `State{dist, v}` で行う。 | 1秒以内、かつ `heap_handwritten` の 1.2 倍以内 |
| `heap_handwritten.kizu` | `State` 専用で比較を直接書いた二分ヒープで、`heap_struct` と同じ操作を行う。自作する。 | 比較の基準 |
| `heap_custom.kizu` | `with_less` で `heap_struct` と同じ操作を行う。 | 1秒以内 |
| `ordered_set_int.kizu`、`ordered_set_struct.kizu`、`ordered_set_custom.kizu` | 200000 個入れたあと、insert・remove・lower_bound・kth を 200000 回混ぜる。 | 1秒以内 |
| `ordered_multiset_int.kizu`、`ordered_map_int.kizu` | 同じ作り。 | 1秒以内 |
| `hash_set_int.kizu`、`hash_map_int.kizu`、`hash_map_struct.kizu` | 200000 個入れたあと、insert（put）・remove・contains（get）を 200000 回混ぜる。キーは `below(1000000000)`。 | 1秒以内 |
| `hash_map_lowbits.kizu` | キー `i * 1048576` で `hash_map_int` と同じ操作を行う。 | 1秒以内 |
| `bitset_dp.kizu` | size 200000 で `or_shift_left` を 2000 回行う。 | 1秒以内 |

- [ ] **Step 1: ベンチマークとスクリプトを書く**
  - `scripts/bench.sh`：
    - 各ファイルを `kizu build --target native --opt --package . bench/<name>.kizu -o .build/bench/<name>` でビルドする。
    - 3回走らせた中央値の秒数を表にして出し、合格の条件を外れたら 0 以外で終わる。
  - `scripts/libdir-check.sh`：
    - `.build/libdir/std` に Kizu の `lib/kizu/std` をコピーし、`.build/libdir/collections` に `kizu.toml` と `src/` をコピーする。
    - `KIZU_LIB_DIR=.build/libdir` で、`--package` を付けずに `bench/heap_int.kizu` と `bench/hash_map_struct.kizu` を `--opt` でビルドし、走らせる。
    - ShareOJ の採点と同じ置き方を再現するためである。

- [ ] **Step 2: ShareOJ と同じ置き方で読み込めることを確かめる**

  Run: `scripts/libdir-check.sh`
  Expected: 2つともビルドでき、チェックサムが出る。

- [ ] **Step 3: ベンチマークを走らせる**

  Run: `scripts/bench.sh`
  Expected: 全行が合格する。

  不合格の行があれば、該当モジュールを直してから走らせ直す。直せなければ、数値をそのまま `docs/benchmarks.md` に書き、作業を止めて報告する。

- [ ] **Step 4: `docs/benchmarks.md` を書く**

  次の内容を書く。
  - 計測日
  - Kizu の版
  - `uname -sr`
  - `/proc/cpuinfo` の model name
  - 表（ファイル、中央値の秒数、条件、合否）

- [ ] **Step 5: `README.md` を書く**

  日本語で、次の順に書く。
  1. 何か
  2. 対応する Kizu（v0.23.0）
  3. 読み込み方3通り：GitHub 依存（`rev` と `sha256` は Task 10 で埋める）、`kizu run --package`、ライブラリのディレクトリ
  4. `region r(mem::page_backing()) { ... }` の中で使うこと
  5. 入れられる型
     - 構造体のフィールドに `pub` を付けること
     - 付け忘れたときのエラーの実際の文言（`does not support type`）
  6. 所有権を持つ値
     - move で入れること
     - `?T` の返り値は `if x |v| {}` で受けること
     - 使わなかったキーはリージョンが閉じるまで預かること
     - `_bytes` での検索
  7. モジュールごとの短い例：`heap` は Dijkstra、`hash_map` は単語の数え上げ、`ordered_set` は lower_bound、`bitset` は部分和
  8. 速さ（`docs/benchmarks.md` へのリンク）
  9. ライセンス（CC0）

- [ ] **Step 6: 全体を確かめる**

  Run: `scripts/check.sh && scripts/libdir-check.sh`
  Expected: すべて通る。

- [ ] **Step 7: コミットする**

  ```bash
  git add -A && git commit -m "docs: ベンチマークと README を足す"
  ```

### Task 10: GitHub に公開して v0.1.0 を打つ

**Files:**
- Modify: `README.md`（GitHub 依存の例を、確かめた値で埋める）

- [ ] **Step 1: 公開リポジトリを作って push する**

  Run: `gh repo create loop0919/collections-kizu --public --source . --remote origin --description "Kizu の競プロ向けコンテナ（heap, hash_map, ordered_set など）" --push`
  Expected: `main` が push される。

- [ ] **Step 2: CI が通ることを確かめる**

  Run: `gh run watch --exit-status $(gh run list --limit 1 --json databaseId --jq '.[0].databaseId')`
  Expected: `check` ジョブが success になる。

- [ ] **Step 3: タグを打つ**

  Run: `git tag -a v0.1.0 -m "v0.1.0" && git push origin v0.1.0`

- [ ] **Step 4: GitHub 依存で読み込めることを確かめる**
  - 作業用のディレクトリで `kizu init` を実行する。
  - `kizu.toml` に `[dependencies.collections]`、`github = "loop0919/collections-kizu"`、`rev = "v0.1.0"`、`sha256 = "<値>"` を書く。
  - `sha256` の値の求め方は、`kizu fetch` の誤った値に対するエラーか、Kizu の README で確かめる。
  - `kizu fetch` のあと、`import collections::heap;` を使う `main` を `kizu run` する。

  Expected: 期待どおりに出力される。

- [ ] **Step 5: README の GitHub 依存の例を埋めて push する**

  ```bash
  git commit -am "docs: GitHub から読み込む例に v0.1.0 の値を書く" && git push
  ```
