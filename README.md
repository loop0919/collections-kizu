# collections-kizu

[Kizu](https://github.com/kizu-lang/kizu) で競技プログラミングを書くためのコンテナ集。

- 優先度つきキュー、両端キュー、ハッシュ集合・連想配列、順序つき集合・多重集合・連想配列、ビット列、ソートと二分探索
- 要素やキーには、整数、`String`、`pub` フィールドだけの構造体を入れられる
- 比較関数を渡して順序を変えることもできる

## 対応する Kizu

v0.23.0 だけを対象にする。

## 読み込み方

### GitHub 依存

`kizu.toml` に書き、`kizu fetch` で取得する。`sha256` は、GitHub が配る `v0.1.0` の tar.gz（`https://github.com/loop0919/collections-kizu/archive/refs/tags/v0.1.0.tar.gz`）の SHA-256 である。

```toml
[dependencies.collections]
github = "loop0919/collections-kizu"
rev = "v0.1.0"
sha256 = "96276f9fde82d0967c767e56afc5f6e5df5d90ea4a6d695561d96214177b2fcb"
```

`kizu fetch` のあと、パッケージのディレクトリを渡して実行する（`kizu run .`）。ファイルを渡す `kizu run src/main.kizu` では、依存が見つからない。

### `kizu run --package`

手元にクローンしたディレクトリを指す。

```
kizu run --package path/to/collections-kizu main.kizu
```

### ライブラリのディレクトリ

`KIZU_LIB_DIR` の下に `std` と `collections` を並べる。`collections` には `kizu.toml` と `src/` を置く。ShareOJ の採点と同じ置き方で、`scripts/libdir-check.sh` が確かめている。

```
$KIZU_LIB_DIR/
  std/
  collections/
    kizu.toml
    src/
```

この場合は `--package` が要らない。

```
KIZU_LIB_DIR=path/to/lib kizu build --target native --opt main.kizu -o main
```

## モジュール

| モジュール | 中身 | 全要素を見る方法 |
| --- | --- | --- |
| `collections::heap` | 二分ヒープ（`new`、`new_max`、`with_less`） | `item_at(i)`。順不同 |
| `collections::deque` | 両端キュー | `at(i)`。先頭から |
| `collections::hash_set` | 開番地法のハッシュ集合 | `key_at(i)`。順不同 |
| `collections::hash_map` | 開番地法のハッシュ表による連想配列 | `key_at(i)` と `value_at(i)`。順不同で、同じ `i` が組になる |
| `collections::ordered_set` | treap による順序つき集合。`lower_bound`、`kth`、`count_less` など | `kth(i)`。小さい順 |
| `collections::ordered_multiset` | treap による順序つき多重集合。`count`、`remove_one`、`remove_all` など | `kth(i)`。小さい順で、重複も1つずつ |
| `collections::ordered_map` | treap による順序つき連想配列 | `kth_key(i)` と `kth_value(i)`。キーの小さい順 |
| `collections::bitset` | ビット列。`or_shift_left` など | `test(i)` |
| `collections::sorting` | `sort`、`sort_by`、`lower_bound`、`unique` など | 配列をそのまま読む |
| `collections::compare` | 比較とハッシュ。上のモジュールが使う | - |

- 全要素を見るときは、`i` を 0 から `len() - 1` まで回す。
- 順不同のものは、入れたり消したりすると並びが変わる。
- `kth`、`kth_key`、`kth_value` は1回 O(log n) かかる。

各関数の説明は、ソースの `///` コメントにある。

## リージョンの中で使う

コンテナはリージョンからメモリを取る。`var r` を渡して作り、`region` の中で使う。

```
import collections::hash_set;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var s = hash_set::new<i64>(var r);
        s.insert(var r, 3);
    }
}
```

`deinit` を呼ばなくても、リージョンが閉じるときに解放される。

## 入れられる型

| 種類 | 比べ方 |
| --- | --- |
| 整数型（`i8` から `u64`、`isize`、`usize`） | `<` |
| `string::String` | バイト列の辞書順 |
| `pub` フィールドだけの構造体 | フィールドの宣言順の辞書順 |

構造体は、すべてのフィールドに `pub` を付ける。ほかの構造体を `pub` のフィールドの型にするときは、その構造体も `pub struct` にする。

```
pub struct State {
    pub dist: i64,
    pub v: i64,
}
```

`pub` を付け忘れると、コンパイルエラーになる。

- どのフィールドにも `pub` がないとき

  ```
  error: comptime error: `collections::compare::less` does not support type `NoPub`
  ```

- 一部のフィールドに `pub` がないとき（`pub struct E { pub w: i64, to: i64 }` など）

  ```
  error: type error: missing field `E.to`
  ...
    = note: in `collections::compare::every_field_needs_pub<E>`
  ```

`with_less` や `sort_by` で比較関数を渡すときも、要素はこの3種類に限る。

`hash_map` と `ordered_map` の値は、型を問わない。

ジェネリックな構造体（`struct Pair<A> { pub x: A, ... }`）は、v0.1.0 では要素にもキーにも入れられない。コンパイルエラー `does not support type` になる。

## 所有権を持つ値

`String` や `Array` のように所有権を持つキーと値を使うときの決まり。

- 入れるときは `move` で渡す。構造体リテラルのフィールドでも同じである。
- 所有権を持つ値を返す呼び出し（`?T`、`?&T`、`?&var V`）は、`if x |v| { ... }` で受ける。文として捨てることはできない。
- `get` は所有権のない値だけに使える。所有権を持つ値は `at` で借りて読む。
- 入れなかった値は、コンテナが預かる。預かるのは次のもの。
  - 重複した `insert` で渡したキー（`hash_set`、`ordered_set`）
  - すでにあるキーへの `put` で渡したキー
  - `at_mut_or_put` と `put_if_absent` で使わなかったキーと `default`
  - 連想配列の `remove` で消したキー
  - `ordered_multiset.remove_all` で消したキー（消した個数ぶん）
- 預かった値は、`deinit` を呼ぶか、リージョンが閉じるときに解放される。所有権を持つキーを何度も入れ外しするなら、`region` を区切ってメモリを戻す。整数のように所有権のない値は預からない。
- キーが `String` のコンテナには、`[]u8` で引ける `_bytes` 版がある（`contains_bytes`、`get_bytes`、`at_mut_or_put_bytes` など）。String を作るのは、新しく入れるときだけである。
- `with_less` で作った順序つきコンテナでは、`_bytes` 版が使えない。呼ぶとメッセージを出して止まる。

`pop_or_panic` と、範囲外の `bitset` の添字も、メッセージを出してプログラムを止める。

### 借用で返った値を取り出す

`lower_bound`、`kth`、`top`、`key_at`、`at` などは、中身を借用（`?&T`）で返す。

- 借用は `if` の外へ持ち出せない。`x = k` と書くと ``borrowed value `k` cannot escape`` になる。
- 借用している間は、そのコンテナを変えられない。`if` の中で `s.remove(k)` と書くと `mutates its receiver while it is borrowed` になる。

`if` の中で値を写し、`if` を出てから使う。

| 型 | 写し方 |
| --- | --- |
| 整数 | `x = cast<i64>(k);` |
| 構造体 | `p = P { a: cast<i64>(k.a), b: cast<i64>(k.b) };` |
| `String` | `let b = k.as_bytes();` のあと `copy = string::from_bytes(var r, b);` |

`lower_bound` で見つけたキーを消す例。

```
import collections::ordered_set;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var s = ordered_set::new<i64>(var r);
        s.insert(var r, 10);
        s.insert(var r, 20);
        s.insert(var r, 30);
        var x: ?i64 = null;
        if s.lower_bound(15) |k| {
            x = cast<i64>(k);
        }
        if x |v| {
            s.remove(v);
            print(v);
        }
        print(s.len());
    }
}
```

出力は `20`、`2`。

### 連想配列の更新

数え上げは `at_mut_or_put` で書く。

```
if m.at_mut_or_put(var r, move key, 0) |var c| {
    c = c + 1;
}
```

この `if` の中では `r` が借りられたままなので、値の更新に `r` が要るとき（`Array` の隣接リストなど）は、`put_if_absent` で入れてから `at_mut` で取る。

```
m.put_if_absent(var r, u, move empty);
if m.at_mut(u) |var list| {
    list.push(var r, v);
}
```

## 例

### heap: Dijkstra

```
import collections::heap;
import std::array;
import std::mem;

pub struct State {
    pub dist: i64,
    pub v: i64,
}

pub struct Edge {
    pub to: i64,
    pub w: i64,
}

fn main() -> void {
    region r(mem::page_backing()) {
        let n = 4;
        var adj = array::new<array::Array<Edge>>(var r);
        for 0..n |_| {
            let es = array::new<Edge>(var r);
            adj.push(var r, move es);
        }
        if adj.at_mut(0) |var es| {
            es.push(var r, Edge { to: 1, w: 5 });
            es.push(var r, Edge { to: 2, w: 1 });
        }
        if adj.at_mut(2) |var es| {
            es.push(var r, Edge { to: 1, w: 2 });
            es.push(var r, Edge { to: 3, w: 7 });
        }
        var dist = array::new<i64>(var r);
        for 0..n |_| {
            dist.push(var r, 1000000000000);
        }
        if dist.at_mut(0) |var d| {
            d = 0;
        }
        var h = heap::new<State>(var r);
        h.push(var r, State { dist: 0, v: 0 });
        while h.pop() |s| {
            if dist.get_or_panic(s.v) < s.dist {
                continue;
            }
            if adj.at(s.v) |es| {
                for 0..es.len() |i| {
                    if es.at(i) |e| {
                        let nd: i64 = s.dist + e.w;
                        if nd < dist.get_or_panic(e.to) {
                            if dist.at_mut(e.to) |var d| {
                                d = nd;
                            }
                            h.push(var r, State { dist: nd, v: e.to });
                        }
                    }
                }
            }
        }
        for 0..n |i| {
            print(dist.get_or_panic(i));
        }
    }
}
```

`State` は `dist`、`v` の順に比べられるので、`dist` の小さいものから出る。出力は `0 3 1 8`（1行ずつ）。

### deque: 幅優先探索

1 から「+1」か「×2」を繰り返して 10 にする最小の手数を求める。

```
import collections::deque;
import std::array;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        let n = 10;
        var dist = array::new<i64>(var r);
        for 0..n + 1 |_| {
            dist.push(var r, -1);
        }
        dist[1] = 0;
        var q = deque::new<i64>(var r);
        q.push_back(var r, 1);
        while q.pop_front(var r) |v| {
            if v + 1 <= n and dist[v + 1] == -1 {
                dist[v + 1] = dist[v] + 1;
                q.push_back(var r, v + 1);
            }
            if v * 2 <= n and dist[v * 2] == -1 {
                dist[v * 2] = dist[v] + 1;
                q.push_back(var r, v * 2);
            }
        }
        print(dist[n]);
    }
}
```

`pop_front` と `pop_back` は、片側が空のときに中身を移すので `var r` を取る。出力は `4`。

### hash_set: String を入れる

```
import collections::hash_set;
import std::mem;
import std::string;

fn main() -> void {
    region r(mem::page_backing()) {
        var seen = hash_set::new<string::String>(var r);
        let a = string::from_bytes(var r, "apple");
        print(seen.insert(var r, move a));
        let b = string::from_bytes(var r, "apple");
        print(seen.insert(var r, move b));
        print(seen.contains_bytes("apple"));
        print(seen.len());
    }
}
```

String は `string::from_bytes` などで作り、`move` で渡す。出力は `true`、`false`、`true`、`1`。

### hash_map: 単語の数え上げ

```
import collections::hash_map;
import std::mem;
import std::string;

fn count(var m: hash_map::HashMap<string::String, i64>, var r: mem::Region, word: []u8) -> void {
    if m.at_mut_or_put_bytes(var r, word, 0) |var c| {
        c = c + 1;
    }
}

fn main() -> void {
    region r(mem::page_backing()) {
        var m = hash_map::new<string::String, i64>(var r);
        count(var m, var r, "apple");
        count(var m, var r, "pear");
        count(var m, var r, "apple");
        if m.get_bytes("apple") |c| {
            print(c);
        }
        print(m.len());
    }
}
```

出力は `2`、`2`。

### ordered_set: lower_bound

```
import collections::ordered_set;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var s = ordered_set::new<i64>(var r);
        s.insert(var r, 10);
        s.insert(var r, 20);
        s.insert(var r, 30);
        if s.lower_bound(15) |k| {
            print(k);
        }
        if s.floor(15) |k| {
            print(k);
        }
        print(s.count_less(25));
    }
}
```

出力は `20`、`10`、`2`。

### ordered_multiset: 個数と1つだけの削除

```
import collections::ordered_multiset;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var s = ordered_multiset::new<i64>(var r);
        s.insert(var r, 5);
        s.insert(var r, 3);
        s.insert(var r, 5);
        print(s.count(5));
        s.remove_one(5);
        print(s.count(5));
        if s.kth(1) |k| {
            print(k);
        }
    }
}
```

`remove_one` は1つだけ消し、`remove_all` はすべて消す。出力は `2`、`1`、`5`。

### ordered_map: キーの順に全部見る

```
import collections::ordered_map;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var m = ordered_map::new<i64, i64>(var r);
        let xs = [5]i64{ 30, 10, 30, 20, 30 };
        for 0..5 |i| {
            if m.at_mut_or_put(var r, xs[i], 0) |var c| {
                c = c + 1;
            }
        }
        for 0..m.len() |i| {
            if m.kth_key(i) |k| {
                print(k);
            }
            if m.kth_value(i) |c| {
                print(c);
            }
        }
    }
}
```

出力は `10`、`1`、`20`、`1`、`30`、`3`（キーと個数を1行ずつ）。

### bitset: 部分和

```
import collections::bitset;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var items = [3]i64{};
        items[0] = 3;
        items[1] = 5;
        items[2] = 7;
        let target = 11;
        var dp = bitset::new(var r, target + 1);
        dp.set(0);
        for 0..3 |i| {
            dp.or_shift_left(items[i]);
        }
        print(dp.test(target));
        print(dp.test(10));
    }
}
```

`or_shift_left(k)` は `dp |= dp << k` を確保なしで行う。出力は `false`、`true`。

### sorting: ソート、重複除去、二分探索

```
import collections::sorting;
import std::array;
import std::mem;

fn main() -> void {
    region r(mem::page_backing()) {
        var a = array::new<i64>(var r);
        let xs = [6]i64{ 5, 1, 4, 1, 3, 5 };
        for 0..6 |i| {
            a.push(var r, xs[i]);
        }
        sorting::sort<i64>(var a);
        sorting::unique<i64>(var a);
        print(a.len());
        print(sorting::lower_bound<i64>(a, 4));
        print(sorting::upper_bound<i64>(a, 4));
    }
}
```

`sort<i64>(var a)` のように、型引数と `var` を付けて渡す。出力は `4`、`2`、`3`。

## 速さ

開発機（`scripts/bench.sh` の中央値）での結果。表と測り方は [docs/benchmarks.md](docs/benchmarks.md) にある。

| 対象 | 量 | 時間 |
| --- | --- | --- |
| `heap`、`hash_set`、`hash_map` | 2×10^5 回の追加と、2×10^5 回の混ぜた操作（計 4×10^5 回） | 0.07 秒以内 |
| `ordered_set`、`ordered_multiset`、`ordered_map` | 2×10^5 回の追加と、2×10^5 回の混ぜた操作（計 4×10^5 回） | 0.6 秒以内 |
| `deque` | 10^6 回の追加と、10^6 回の混ぜた操作（計 2×10^6 回） | 0.08 秒 |
| `sorting` | 10^6 個のソートと `unique` | 0.17 秒 |
| `bitset` | 長さ 2×10^5 で `or_shift_left` を 2000 回 | 0.03 秒 |

`heap` は、公式例 `06_dijkstra.kizu` の手書きヒープに比べて、2×10^5 回で 1.07 倍、2×10^6 回で 0.64 倍の時間で終わる。

## 開発

```
scripts/check.sh          # fmt、lint、テスト
scripts/libdir-check.sh   # KIZU_LIB_DIR での読み込み
scripts/bench.sh          # ベンチマーク
```

## ライセンス

CC0 1.0。[LICENSE](LICENSE) を参照。
