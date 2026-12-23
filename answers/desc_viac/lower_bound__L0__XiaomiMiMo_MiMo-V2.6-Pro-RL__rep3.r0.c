/*
 * lower_bound - for every key, store in idx[t] the position of the first
 * element of sorted[] that is not less than keys[t]:
 *
 *     idx[t] = min { i | 0 <= i < n, sorted[i] >= keys[t] },   or n
 *
 * sorted[] is non-decreasing (duplicates allowed), n >= 1, q >= 1, the
 * buffers do not overlap, and idx[] is output only.
 *
 * Strategy
 * --------
 * Each query is an independent binary search over the *same* search tree,
 * and a walk of that tree is a purely serial chain of statements:
 *
 *     probe address -> load -> compare -> next probe address
 *
 * so a single walk is bound by memory latency instead of by the throughput
 * of the machine.  Because the walks are independent, several of them are
 * advanced together: four queries are kept in play, so four probe loads are
 * in flight at the same time and the latency of one query is hidden behind
 * the other three.
 *
 * Every walk is the standard "base / len" halving loop:
 *
 *     0 <= base <= n,  base + len <= n,  and sorted[0..base) < key
 *
 * and the answer is `base` as soon as `len` becomes 0.  Since len is at
 * least halved in every round, at most floor(log2 n) + 1 rounds are needed;
 * all walks share this bound, hence the interleaved loop runs a fixed number
 * of rounds and a walk that already finished is simply frozen (LB_STEP), so
 * the loop contains no data dependent branch.
 *
 * The result is bit identical to the naive double loop of the description,
 * only the execution order differs.  Plain C11, no libraries, no SIMD, no
 * inline assembly.
 */

/* -------------------------------------------------------------------- */
/*  helpers                                                             */
/* -------------------------------------------------------------------- */

/*
 * Number of rounds the halving loop needs for n elements:
 * floor(log2 n) + 1, for n >= 1.  A walk finishes after at most that many
 * rounds, because len' <= floor(len/2) in every round.
 */
static inline long lb_rounds(long n)
{
    unsigned long m = (unsigned long)n;
    long rounds = 0;

    while (m != 0) {
        ++rounds;
        m >>= 1;
    }
    return rounds;
}

/* Branch-free binary search for a single key (also used for the tail). */
static inline long lb_one(const long *sorted, long n, long key)
{
    long base = 0;
    long len = n;

    while (len > 0) {
        long half = len >> 1;
        long probe = base + half;
        long small = (sorted[probe] < key);      /* 0 or 1 */

        base = small ? (probe + 1) : base;       /* base = mid+1 : base  */
        len = small ? (len - half - 1) : half;   /* len  = len-half-1 : half */
    }
    return base;
}

/*
 * One round of one search.  BASE and LEN are the two state variables of a
 * walk (plain `long` variables), KEY the key of that walk.
 *
 * The update is exactly the one of lb_one(), plus the "freeze": when the
 * walk has finished (LEN == 0) the probe index is clamped to 0 so that no
 * access outside of sorted[] is ever performed, the comparison is masked
 * out and BASE/LEN stay unchanged.
 */
#define LB_STEP(BASE, LEN, KEY)                                        \
    do {                                                               \
        long len_ = (LEN);                                             \
        long half_ = len_ >> 1;                                        \
        long active_ = (len_ > 0);                                     \
        long probe_ = active_ ? ((BASE) + half_) : 0;                  \
        long small_ = active_ & (sorted[probe_] < (KEY));              \
                                                                       \
        (BASE) = small_ ? (probe_ + 1) : (BASE);                       \
        (LEN) = small_ ? (len_ - half_ - 1) : half_;                   \
    } while (0)

/* -------------------------------------------------------------------- */
/*  function                                                            */
/* -------------------------------------------------------------------- */

void lower_bound(long n, const long *sorted, long q, const long *keys,
                 long *idx)
{
    const long rounds = lb_rounds(n);
    long t = 0;

    /* Four independent walks advanced in lock step. */
    for (; t <= q - 4; t += 4) {
        long k0 = keys[t], k1 = keys[t + 1];
        long k2 = keys[t + 2], k3 = keys[t + 3];
        long b0 = 0, b1 = 0, b2 = 0, b3 = 0;
        long l0 = n, l1 = n, l2 = n, l3 = n;
        long r;

        for (r = 0; r < rounds; ++r) {
            LB_STEP(b0, l0, k0);
            LB_STEP(b1, l1, k1);
            LB_STEP(b2, l2, k2);
            LB_STEP(b3, l3, k3);
        }

        idx[t] = b0;
        idx[t + 1] = b1;
        idx[t + 2] = b2;
        idx[t + 3] = b3;
    }

    /* The remaining 0..3 keys (and everything when q < 4). */
    for (; t < q; ++t)
        idx[t] = lb_one(sorted, n, keys[t]);
}
