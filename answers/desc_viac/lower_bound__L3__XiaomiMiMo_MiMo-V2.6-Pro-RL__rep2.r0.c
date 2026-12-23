/*
 * lower_bound
 * ==========
 *   sorted : n elements of type long, non-decreasing order, duplicates allowed
 *   keys   : q elements of type long
 *   idx    : q elements of type long, written completely on return
 *
 *   idx[k] = position of the first element of sorted not less than keys[k],
 *            or n when no such element exists.
 *
 * Method
 * ------
 * A plain binary search answers one query with ~log2(n) probes.  Each probe
 * touches a different cache line of sorted and the probes chain one after the
 * other, so for a large array almost all of the running time is spent waiting
 * for cache misses.  Two things are done about that:
 *
 *   1. The scalar search core is branchless: the result of the comparison is
 *      scaled to an all-zero / all-ones mask that selects the next state with
 *      bitwise operations.  The inner loop therefore contains only one
 *      predictable branch (the loop condition) and no data dependent branches
 *      that could mispredict.
 *
 *   2. LB_BATCH independent searches are interleaved.  All probes of one
 *      binary search level are issued back to back, so the CPU holds several
 *      cache misses of sorted in flight at the same time and the memory
 *      latency is overlapped instead of being serialised.  Every channel is a
 *      fully independent (base, len, key) state machine.
 *
 * No external headers are needed; everything is plain C11.
 */

#define LB_BATCH 8      /* searches interlaced in the main loop            */

/*
 * Advance one in-flight search by exactly one binary step.
 *
 * Invariant: the answer lies in [base[k], base[k] + len[k]] and equals
 * base[k] precisely when len[k] == 0 (channel finished).
 * A finished channel keeps its state and still probes a valid index (0) so
 * that no out-of-bounds load is ever issued.
 *
 * m =  0 ... sorted[mid] >= key : base unchanged,  len becomes half
 * m = -1 ... sorted[mid] <  key : base becomes mid+1, len becomes len-half-1
 */
#define LB_STEP(k)                                                         \
    do {                                                                   \
        long half = len[k] >> 1;                                           \
        long rest = len[k] - 2 * half - 1;                                 \
        long mid  = base[k] + half;                                        \
        long act  = (long)(len[k] != 0);                                   \
        long safe = mid & -act;                                    \
        long v    = sorted[safe];                                          \
        long m    = -((long)(v < keyv[k]) & act);                          \
        base[k] += (mid + 1 - base[k]) & m;                                \
        len[k]    = half + (rest & m);                                     \
    } while (0)

#define LB_INIT(k)                                                         \
    do {                                                                   \
        base[k] = 0;                                                       \
        len[k]  = n;                                                       \
        keyv[k] = keys[j + (k)];                                           \
    } while (0)

#define LB_STORE(k)                                                        \
    do {                                                                   \
        idx[j + (k)] = base[k];                                            \
    } while (0)

/*
 * Scalar version used for the few keys that do not fill a whole batch.
 * Same mask arithmetic, no need for the activity mask because the loop stops
 * exactly when the range becomes empty.
 */
static long lower_bound_one(const long *sorted, long n, long key)
{
    long base = 0;
    long len  = n;

    while (len > 0) {
        long half = len >> 1;
        long rest = len - 2 * half - 1;
        long mid  = base + half;
        long v    = sorted[mid];
        long m    = -(long)(v < key);
        base   += (mid + 1 - base) & m;
        len     = half + (rest & m);
    }
    return base;
}

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long j = 0;

    /* ---- main loop: LB_BATCH searches interlaced ---------------------- */
    for (; j + LB_BATCH <= q; j += LB_BATCH) {
        long base[LB_BATCH];
        long len[LB_BATCH];
        long keyv[LB_BATCH];

        LB_INIT(0);
        LB_INIT(1);
        LB_INIT(2);
        LB_INIT(3);
        LB_INIT(4);
        LB_INIT(5);
        LB_INIT(6);
        LB_INIT(7);

        while (len[0] | len[1] | len[2] | len[3] |
               len[4] | len[5] | len[6] | len[7]) {
            LB_STEP(0);      /* all probes of this level are issued       */
            LB_STEP(1);      /* back to back: up to LB_BATCH cache misses */
            LB_STEP(2);      /* in flight at the same time                */
            LB_STEP(3);
            LB_STEP(4);
            LB_STEP(5);
            LB_STEP(6);
            LB_STEP(7);
        }

        LB_STORE(0);
        LB_STORE(1);
        LB_STORE(2);
        LB_STORE(3);
        LB_STORE(4);
        LB_STORE(5);
        LB_STORE(6);
        LB_STORE(7);
    }

    /* ---- remaining keys (fewer than LB_BATCH) ------------------------- */
    for (; j < q; ++j)
        idx[j] = lower_bound_one(sorted, n, keys[j]);
}
