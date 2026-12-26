/*
 * scal() -- BLAS-style in-place scaling:  x[i] = a * x[i]  for i in [0, n).
 *
 * Plain C11, no intrinsics, no inline assembly, no library dependencies.
 */

void scal(long n, double a, double *x)
{
    long i;

    for (i = 0; i < n; i++) {
        double xi = x[i];      /* do the read first: keeps the loop body a
                                  single load / one multiply / one store */
        x[i] = a * xi;
    }
}
