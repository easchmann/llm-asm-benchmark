/* Transformed-C control for trmm, stronger variant: i-k-j order (as xform.c) plus 4-way unroll-and-jam of i.
   In a block of rows i..i+3, the triangle (k < i+4) is done first, row by row in increasing order, so each row
   reads rows below it before they change; then the rows k >= i+4 (not yet modified) are added to all four rows at
   once. Every element still sums k in increasing order and is then scaled, so the result is bit-identical. */
void ref_trmm(long m, long n, double alpha, const double *restrict A, double *restrict B)
{
    long i = 0;
    for (; i + 4 <= m; i += 4) {
        double *b0 = B + i * n, *b1 = b0 + n, *b2 = b1 + n, *b3 = b2 + n;
        for (long r = 0; r < 3; r++) {
            double *br = B + (i + r) * n;
            for (long k = i + r + 1; k < i + 4; k++) {
                double a = A[k * m + i + r];
                const double *bk = B + k * n;
                for (long j = 0; j < n; j++)
                    br[j] += a * bk[j];
            }
        }
        for (long k = i + 4; k < m; k++) {
            double a0 = A[k * m + i], a1 = A[k * m + i + 1], a2 = A[k * m + i + 2], a3 = A[k * m + i + 3];
            const double *bk = B + k * n;
            for (long j = 0; j < n; j++) {
                double b = bk[j];
                b0[j] += a0 * b;
                b1[j] += a1 * b;
                b2[j] += a2 * b;
                b3[j] += a3 * b;
            }
        }
        for (long j = 0; j < 4 * n; j++)
            b0[j] = alpha * b0[j];
    }
    for (; i < m; i++) {
        double *bi = B + i * n;
        for (long k = i + 1; k < m; k++) {
            double a = A[k * m + i];
            const double *bk = B + k * n;
            for (long j = 0; j < n; j++)
                bi[j] += a * bk[j];
        }
        for (long j = 0; j < n; j++)
            bi[j] = alpha * bi[j];
    }
}
