/*
 * axpy — y := a*x + y (in place)
 *
 *   void axpy(long n, double a, const double *x, double *y);
 *
 * x and y each hold n doubles, do not overlap, and y is both input and output.
 * Plain C11; no intrinsics, no inline assembly, no standard-library headers
 * needed. gcc may auto-vectorize the loop since the arrays are known not to
 * overlap and there are no loop-carried dependencies.
 */

void axpy(long n, double a, const double *x, double *y)
{
    long i;

    if (n <= 0) {
        return;
    }

    for (i = 0; i < n; ++i) {
        y[i] = y[i] + a * x[i];
    }
}
