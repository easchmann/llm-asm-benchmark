/*
 * axpy:  y[i] <- a * x[i] + y[i]   for i = 0 .. n-1
 *
 * x and y each hold n doubles, do not overlap, and y is read and written.
 * Compiled as plain C11 with gcc on x86-64 Linux; no intrinsics or
 * inline assembly are used, so the compiler is free to vectorize the loop.
 */

void axpy(long n, double a, const double *x, double *y)
{
    long i;

    for (i = 0; i < n; ++i) {
        y[i] = a * x[i] + y[i];
    }
}
