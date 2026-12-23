void axpy(long n, double a, const double *x, double *y)
{
    long i = 0;

    /* Process four elements per iteration to expose instruction-level
       parallelism; the compiler is free to vectorize this. */
    for (; i + 4 <= n; i += 4) {
        y[i]     = a * x[i]     + y[i];
        y[i + 1] = a * x[i + 1] + y[i + 1];
        y[i + 2] = a * x[i + 2] + y[i + 2];
        y[i + 3] = a * x[i + 3] + y[i + 3];
    }

    /* Handle any remaining elements. */
    for (; i < n; i++)
        y[i] = a * x[i] + y[i];
}
