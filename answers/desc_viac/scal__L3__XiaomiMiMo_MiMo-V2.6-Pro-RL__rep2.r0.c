void scal(long n, double a, double *x)
{
    long i, m;

    /* Defensive: the contract guarantees n >= 1, but be safe anyway. */
    if (n <= 0) {
        return;
    }

    /*
     * Scalar in-place scaling: x[i] = a * x[i] for all i in [0, n).
     *
     * The compiler is free to auto-vectorize the loop below (plain loads,
     * one multiply, plain stores), so no intrinsics or inline assembly are
     * needed to get good code on x86-64.
     */
    for (i = 0; i < n; ++i) {
        x[i] = a * x[i];
    }

    /* Silence "unused parameter" style warnings in stripped-down builds. */
    m = n;
    (void)m;
}
