# ベンチマーク

`scripts/bench.sh` が `bench/*.kizu` を `--opt` でビルドし、3回走らせた中央値の秒数を出す。条件を外れた行があれば 0 以外で終わる。

## 環境

- 計測日: 2026-12-05
- Kizu: v0.23.0
- OS: Linux 6.6.87.2-microsoft-standard-WSL2
- CPU: Intel(R) Core(TM) i7-14650HX

## 結果

乱数は `std::rand::Rng::new(12345)` で、最後にチェックサムを出す。WSL2 上の値なので、数 ms の差は揺れる。

| ファイル | 中身 | 中央値（秒） | 条件 | 合否 |
| --- | --- | --- | --- | --- |
| `heap_int` | i64 を 200000 個入れ、push と pop を半々に 200000 回 | 0.035 | 1秒以内 | 合格 |
| `heap_struct` | 同じ操作を `State{dist, v}` で | 0.049 | 1秒以内、`heap_handwritten` の 1.2 倍以内 | 合格 |
| `heap_handwritten` | `State` 専用で比較を直接書いた二分ヒープ | 0.049 | 比較の基準 | - |
| `heap_custom` | `with_less` で `heap_struct` と同じ操作 | 0.048 | 1秒以内 | 合格 |
| `ordered_set_int` | 200000 個入れ、insert・remove・lower_bound・kth を 200000 回混ぜる | 0.484 | 1秒以内 | 合格 |
| `ordered_set_struct` | 同じ操作を `P{a, b}` で | 0.565 | 1秒以内 | 合格 |
| `ordered_set_custom` | 同じ操作を `with_less` で | 0.530 | 1秒以内 | 合格 |
| `ordered_multiset_int` | `ordered_set_int` と同じ作り | 0.367 | 1秒以内 | 合格 |
| `ordered_map_int` | `ordered_set_int` と同じ作り（put・remove・lower_bound・kth_key） | 0.405 | 1秒以内 | 合格 |
| `hash_set_int` | 200000 個入れ、insert・remove・contains を 200000 回混ぜる。キーは `below(1000000000)` | 0.049 | 1秒以内 | 合格 |
| `hash_map_int` | 同じ操作を put・remove・get で | 0.053 | 1秒以内 | 合格 |
| `hash_map_struct` | 同じ操作を `P{a, b}` のキーで | 0.065 | 1秒以内 | 合格 |
| `hash_map_lowbits` | キー `i * 1048576` で `hash_map_int` と同じ操作 | 0.050 | 1秒以内 | 合格 |
| `bitset_dp` | size 200000 で `or_shift_left` を 2000 回 | 0.024 | 1秒以内 | 合格 |

## 再現

```
scripts/bench.sh
```
