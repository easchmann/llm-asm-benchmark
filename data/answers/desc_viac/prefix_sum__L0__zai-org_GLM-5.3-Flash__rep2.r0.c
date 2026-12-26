void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;
    long i = 0;

    /* Process two elements per iteration. The running sum chain is
       inherently serial, but doing the stores with a 2x unrolled loop
       gives the compiler a better shape to schedule loads/stores. */
    for (; i + 1 < n; i += 2) {
        s += a[i];
        out[i] = s;
        s += a[i + 1];
        out[i + 1] = s;
    }

    /* Handle the final element when n is odd. */
    if (i < n) {
        s += a[i];
        out[i] = s;
    }
}
