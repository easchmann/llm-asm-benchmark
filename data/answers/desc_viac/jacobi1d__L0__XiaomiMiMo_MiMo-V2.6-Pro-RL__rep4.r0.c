/* jacobi1d: double-precision 1-D Jacobi relaxation.
 *
 * Per time step two sweeps are performed:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * The first and last element of A and B are fixed boundary values and are
 * never written.  A and B are non-overlapping; the local 'restrict'
 * qualifiers merely state this fact so the compiler may assume that the
 * read of one array never aliases the write of the other.
 *
 * The expression shape (and therefore the rounding of every operation) is
 * kept exactly as specified: left-to-right addition and a real division by
 * 3.0, so floating point results are bit-identical to the reference code.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    double * restrict const a = A;
    double * restrict const b = B;
    const long last = n - 1;   /* first index not to write */
    long t, i;

    for (t = 0; t < tsteps; ++t) {

        /* sweep 1: update B from A */
        for (i = 1; i < last; ++i)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;

        /* sweep 2: update A from B */
        for (i = 1; i < last; ++i)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
