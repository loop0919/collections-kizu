# ベンチマーク

`scripts/bench.sh` が `bench/*.kizu` を `--opt` でビルドし、5回走らせた中央値の秒数を出す。条件を外れた行があるか、どれかが 0 以外で終わるかチェックサムを出さなければ、0 以外で終わる。

## 環境

- 計測日: 2026-12-05
- Kizu: v0.23.0
- OS: Linux 6.6.87.2-microsoft-standard-WSL2
- CPU: Intel(R) Core(TM) i7-14650HX

## 結果

乱数は `std::rand::Rng::new(12345)` で、最後にチェックサムを出す。WSL2 上の値なので、数 ms の差は揺れる。

| ファイル | 中身 | 中央値（秒） | 条件 | 合否 |
| --- | --- | --- | --- | --- |
| `heap_int` | i64 を 200000 個入れ、push と pop を半々に 200000 回 | 0.032 | 1秒以内 | 合格 |
| `heap_struct` | 同じ操作を `State{dist, v}` で | 0.043 | 1秒以内、`heap_official` の 1.2 倍以内 | 合格（1.07 倍） |
| `heap_official` | 公式例 `06_dijkstra.kizu` の `heap_push`・`heap_pop` をそのまま写し、同じ操作をする | 0.040 | 比較の基準 | - |
| `heap_custom` | `with_less` で `heap_struct` と同じ操作 | 0.048 | 1秒以内 | 合格 |
| `heap_struct_2m` | `heap_struct` を 2000000 個、2000000 回にしたもの | 0.595 | `heap_official_2m` の 1.2 倍以内 | 合格（0.64 倍） |
| `heap_official_2m` | `heap_official` を 2000000 個、2000000 回にしたもの | 0.926 | 比較の基準 | - |
| `deque_int` | 1000000 個入れ、両端への追加と取り出し、`at` を 1000000 回混ぜる | 0.079 | 1秒以内 | 合格 |
| `ordered_set_int` | 200000 個入れ、insert・remove・lower_bound・kth を 200000 回混ぜる | 0.428 | 1秒以内 | 合格 |
| `ordered_set_struct` | 同じ操作を `P{a, b}` で | 0.484 | 1秒以内 | 合格 |
| `ordered_set_custom` | 同じ操作を `with_less` で | 0.481 | 1秒以内 | 合格 |
| `ordered_multiset_int` | `ordered_set_int` と同じ作り | 0.373 | 1秒以内 | 合格 |
| `ordered_map_int` | `ordered_set_int` と同じ作り（put・remove・lower_bound・kth_key） | 0.429 | 1秒以内 | 合格 |
| `hash_set_int` | 200000 個入れ、insert・remove・contains を 200000 回混ぜる。キーは `below(1000000000)` | 0.047 | 1秒以内 | 合格 |
| `hash_map_int` | 同じ操作を put・remove・get で | 0.053 | 1秒以内 | 合格 |
| `hash_map_struct` | 同じ操作を `P{a, b}` のキーで | 0.063 | 1秒以内 | 合格 |
| `hash_map_lowbits` | キー `i * 1048576` で `hash_map_int` と同じ操作 | 0.047 | 1秒以内 | 合格 |
| `bitset_dp` | size 200000 で `or_shift_left` を 2000 回 | 0.025 | 1秒以内 | 合格 |
| `sort_int` | 1000000 個の i64 を `sort` して `unique` し、`lower_bound` を 200000 回 | 0.167 | 1秒以内 | 合格 |

- `_2m` の行は、大きさを変えても公式例より遅くならないことを見る。1秒の条件は当てない。
- `heap_official` は距離だけで比べる。`heap_struct` は (距離, 頂点) の辞書順で比べる。

## ヒープと公式例

以前は `heap_struct` が比べるたびに `with_less` と `new_max` かどうかを調べていた。2×10^5 回で公式例の 1.17〜1.29 倍かかったので、この分岐を push と pop の入口に移した。

| 回数 | `heap_official` | 変える前の `heap_struct` | 今の `heap_struct` |
| --- | --- | --- | --- |
| 2×10^5 | 0.042 | 0.049（1.17 倍） | 0.042（1.00 倍） |
| 2×10^6 | 0.899 | 0.689（0.77 倍） | 0.586（0.65 倍） |

交互に15回（2×10^6 は7回）走らせた中央値で、単位は秒。

## 再現

```
scripts/bench.sh
```
