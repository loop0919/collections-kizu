# collections-kizu

[Kizu](https://github.com/kizu-lang/kizu) で競技プログラミングを書くためのコンテナ集。

- 優先度つきキュー、両端キュー、ハッシュ集合・連想配列、順序つき集合・多重集合・連想配列、ビット列、ソートと二分探索
- 要素やキーには、整数、`String`、`pub` フィールドだけの構造体を入れられる
- 比較関数を渡して順序を変えることもできる

## 対応する Kizu

v0.23.0 だけを対象にする。

## 読み込み方

### GitHub 依存

`kizu.toml` に書き、`kizu fetch` で取得する。`rev` と `sha256` は公開時に埋める。

```toml
[dependencies.collections]
github = "<owner>/collections-kizu"
rev = "<コミットの SHA を入れる>"
sha256 = "<sha256 を入れる>"
```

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

| モジュール | 中身 |
| --- | --- |
| `collections::heap` | 二分ヒープ（`new`、`new_max`、`with_less`） |
| `collections::deque` | 両端キュー |
| `collections::hash_set`、`collections::hash_map` | 開番地法のハッシュ表 |
| `collections::ordered_set`、`collections::ordered_multiset`、`collections::ordered_map` | treap による順序つきコンテナ。`lower_bound`、`kth`、`count_less` など |
| `collections::bitset` | ビット列。`or_shift_left` など |
| `collections::sorting` | `sort`、`sort_by`、`lower_bound`、`unique` など |
| `collections::compare` | 比較とハッシュ。上のモジュールが使う |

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

構造体は、フィールドに `pub` を付ける。ほかの構造体を `pub` のフィールドの型にするときは、その構造体も `pub struct` にする。

```
pub struct State {
    pub dist: i64,
    pub v: i64,
}
```

`pub` を付け忘れると、コンパイルエラーになる。

```
error: comptime error: `collections::compare::less` does not support type `NoPub`
```

`hash_map` と `ordered_map` の値は、型を問わない。

## 所有権を持つ値

`String` や `Array` のように所有権を持つキーと値を使うときの決まり。

- 入れるときは `move` で渡す。構造体リテラルのフィールドでも同じである。
- 所有権を持つ値を返す呼び出し（`?T`、`?&T`、`?&var V`）は、`if x |v| { ... }` で受ける。文として捨てることはできない。
- `get` は所有権のない値だけに使える。所有権を持つ値は `at` で借りて読む。
- 入れなかった値は、コンテナが預かる。重複した insert のキー、`remove` した連想配列のキー、使わなかった `default` が対象で、リージョンが閉じるまで解放されない。所有権を持つキーを何度も入れ外しするなら、`region` を区切ってメモリを戻す。
- キーが `String` のコンテナには、`[]u8` で引ける `_bytes` 版がある（`contains_bytes`、`get_bytes`、`at_mut_or_put_bytes` など）。String を作るのは、新しく入れるときだけである。
- `with_less` で作った順序つきコンテナでは、`_bytes` 版が使えない。呼ぶとメッセージを出して止まる。

`pop_or_panic` と、範囲外の `bitset` の添字も、メッセージを出してプログラムを止める。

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

## 速さ

200000 件規模の操作で、どのコンテナも 1 秒以内に収まっている。測り方と表は [docs/benchmarks.md](docs/benchmarks.md) にある。

## 開発

```
scripts/check.sh          # fmt、lint、テスト
scripts/libdir-check.sh   # KIZU_LIB_DIR での読み込み
scripts/bench.sh          # ベンチマーク
```

## ライセンス

CC0 1.0。[LICENSE](LICENSE) を参照。
