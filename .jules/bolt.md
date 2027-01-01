## 2024-05-24 - [Avoid `findChildIndexCallback` precomputation in `build()`]
**Learning:** Do not precompute a full ID-to-index Map inside `build()` for `ListView.builder`'s `findChildIndexCallback`, as iterating all items on every render negates the O(V) lazy rendering benefit and causes a performance regression.
**Action:** Instead, convert the widget to a `StatefulWidget` and cache the map in `initState` and `didUpdateWidget`.
## 2026-08-31 - [Dart Collections]
**Learning:** Using chained methods like `.where(...).map(...).toList()` or `.map(...).toList()` results in intermediate object allocations (like `MappedListIterable`), which increases Garbage Collection (GC) pressure significantly on large collections. This creates unexpected latency inside the Dart engine.
**Action:** Always prefer inline list comprehensions (`[for (final x in items) if (...) x]`) in Dart over chained iteration methods when generating lists to eliminate intermediate allocations and boost iteration performance.
## 2026-08-20 - [Performance] Collection Iteration Optimization
**Learning:** Found multiple instances where `.where().map().toList()` and `.asMap().entries.map().toList()` chains were used. These methods allocate intermediate iterables, closures, and MapEntries which increases garbage collection overhead and cpu cycles.
**Action:** Replace functional chaining (`.where().map().toList()`) with direct collection comprehensions (`[for ... if ...]`) or traditional loops to construct collections in a single pass without intermediate allocations.
## 2024-05-24 - [Avoid chained Iterables during collection deletion]
**Learning:** Chaining `.where(...).map(...).toList()` on Hive `Box.values` (or any Iterable) creates multiple intermediate collections and closures, heavily contributing to memory allocation and garbage collection pressure, particularly on list-heavy operations like deleting relational data.
**Action:** Use single-pass Dart collection comprehensions like `[for (final x in list) if (condition) x.id]` instead of `list.where(condition).map((x) => x.id).toList()` to improve performance and avoid GC spikes.
