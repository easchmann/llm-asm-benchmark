/* scal — in-place scaling of a double-precision vector: x[i] = a * x[i] */

void scal(long n, double a, double *x)
{
    /* n is at least 1 per contract, but the loop guard makes the code safe
       for any n <= 0 as well (no-op). */
    for (long i = 0; i < n; i++) {
        x[i] = a * x[i];
    }
}
