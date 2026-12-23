/*
 * Batched lower_bound on a sorted array of "long".
 *
 *      idx[t] = smallest i in [0..n] with sorted[i] >= keys[t]
 *             = number of elements of sorted[] that are strictly < keys[t]
 *             (keys[t] > sorted[n-1] gives idx[t] == n;  duplicates in
 *              sorted[] are handled automatically).
 *
 * Implementation
 * --------------
 * Each query is answered with a *branchless* binary search that maintains a
 * window [base, base+len) known to contain the answer.  One iteration does
 * exactly one load plus two register moves (the compiler emits cmov's):
 *
 *      half  = len >> 1
 *      probe = base + half
 *      right = (*probe < key)          // monotone predicate
 *      base  = right ? probe+1 : base
 *      len   = right ? len-half-1 : half
 *
 * Because there is no branch inside the search there are no mispredictions,
 * and the loop carries the shortest possible dependent-load chain (one cache
 * line per level).
 *
 * For arrays that do not fit in L1 the successive loads are also *dependent*
 * on each other, so they stall while the data comes back from L2/L3/DRAM.
 * In that case we prefetch the two possible children of the current window one
 * iteration in advance (both of them, since the direction is not known yet):
 * the load needed by the next iteration is then already in flight when the
 * current one retires, which hides most of the memory latency.
 *
 * The routine needs no temporary storage: everything runs in registers, so it
 * is safe to call with overlapping-lifetimes / tight memory budgets.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    /* The caller guarantees that the three arrays do not overlap. */
    const long *restrict sp = sorted;
    const long *restrict kp = keys;
    long *restrict op = idx;
    long t;

    /* Single-element array: the whole tree collapses to one comparison. */
    if (n == 1) {
        const long v = sp[0];
        for (t = 0; t != q; ++t)
            op[t] = (long)(v < kp[t]);
        return;
    }

    if (n >= 4096) {
        /* Big input: hide the dependent-load latency with prefetching. */
        for (t = 0; t != q; ++t) {
            const long key = kp[t];
            const long *base = sp;
            long len = n;

            while (len > 0) {
                const long half = len >> 1;
                const long *probe = base + half;
                const long right = (long)(*probe < key);

                /* Children of the current window, needed right next. */
                __builtin_prefetch(base + (half >> 1), 0, 3);
                __builtin_prefetch(probe + 1 + ((len - half - 1) >> 1), 0, 3);

                base = right ? probe + 1 : base;
                len  = right ? len - half - 1 : half;
            }

            op[t] = (long)(base - sp);
        }
        return;
    }

    /* Normal case: the touched lines are already hot in cache. */
    for (t = 0; t != q; ++t) {
        const long key = kp[t];
        const long *base = sp;
        long len = n;

        while (len > 0) {
            const long half = len >> 1;
            const long *probe = base + half;
            const long right = (long)(*probe < key);

            base = right ? probe + 1 : base;
            len  = right ? len - half - 1 : half;
        }

        op[t] = (long)(base - sp);
    }
}
