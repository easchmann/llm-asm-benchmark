void axpy(long n, double a, const double *x, double *y)
{
    long i = 0;

    /* Unrolled by 4 to help the compiler pipeline the loop;
       gcc on x86-64 will auto-vectorize this at -O2/-O3. */
    for (; i + 4 <= n; i += 4) {
        y[i]     = a * x[i]     + y[i];
        y[i + 1] = a * x[i + 1] + y[i + 1];
        y[i + 2] = a * x[i + 2] + y[i + 2];
        y[i + 3] = a * x[i + 3] + y[i + 3];
    }

    for (; i < n; i++)
        y[i] = a * x[i] + y[i];
}
