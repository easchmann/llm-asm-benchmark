/*
 * scal — scale a vector of doubles in place.
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * x holds n elements and is used for both input and output.
 */

void scal(long n, double a, double *x)
{
    long i = 0;

    /*
     * Four-way unrolled main loop: the reads are done into local
     * temporaries first, then the results are written back, so the
     * loop body has a simple, vectorizable read-then-write pattern.
     */
    for (; i + 4 <= n; i += 4) {
        const double x0 = x[i];
        const double x1 = x[i + 1];
        const double x2 = x[i + 2];
        const double x3 = x[i + 3];

        x[i]     = a * x0;
        x[i + 1] = a * x1;
        x[i + 2] = a * x2;
        x[i + 3] = a * x3;
    }

    /* Tail loop: handles the 0..3 elements left over. */
    for (; i < n; ++i) {
        const double t = x[i];
        x[i] = a * t;
    }
}
