#include <math.h>

/* Find the index of the first element of sorted[0..n) that is >= key,
   or n if no such element exists. */
static long lb_search(long n, const long *sorted, long key)
{
    long lo = 0;
    long hi = n;
    while (lo < hi) {
        long mid = lo + (hi - lo) / 2;
        if (sorted[mid] < key)
            lo = mid + 1;
        else
            hi = mid;
    }
    return lo;
}

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long i = 0; i < q; ++i) {
        idx[i] = lb_search(n, sorted, keys[i]);
    }
}
