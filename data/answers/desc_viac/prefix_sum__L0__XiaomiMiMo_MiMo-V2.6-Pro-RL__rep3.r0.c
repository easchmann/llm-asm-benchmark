void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;
    long i = 0;

    /* Main loop, manually unrolled by 8. The 8 loads are hoisted before the
       add chain and the 8 stores follow it, which hides load latency and
       lets the loop-carried chain run at one add (1 cycle) per element. */
    const long m = n & ~7L;

    for (; i < m; i += 8) {
        const long x0 = a[i + 0];
        const long x1 = a[i + 1];
        const long x2 = a[i + 2];
        const long x3 = a[i + 3];
        const long x4 = a[i + 4];
        const long x5 = a[i + 5];
        const long x6 = a[i + 6];
        const long x7 = a[i + 7];

        const long t0 = s + x0;
        const long t1 = t0 + x1;
        const long t2 = t1 + x2;
        const long t3 = t2 + x3;
        const long t4 = t3 + x4;
        const long t5 = t4 + x5;
        const long t6 = t5 + x6;
        const long t7 = t6 + x7;

        out[i + 0] = t0;
        out[i + 1] = t1;
        out[i + 2] = t2;
        out[i + 3] = t3;
        out[i + 4] = t4;
        out[i + 5] = t5;
        out[i + 6] = t6;
        out[i + 7] = t7;

        s = t7;
    }

    /* Tail for the remaining n mod 8 elements (also covers n < 8). */
    for (; i < n; ++i) {
        const long t = s + a[i];
        out[i] = t;
        s = t;
    }
}
