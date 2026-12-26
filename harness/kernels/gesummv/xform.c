/* Transformed-C control for gesummv: one pass over the rows of A and B as in ref.c, with both row dot products
   split into 8 partial sums each (reassociated, within the 1e-8 tolerance). No intrinsics. */
void ref_gesummv(long n, double alpha, double beta, const double *restrict A, const double *restrict B,
                 double *restrict tmp, const double *restrict x, double *restrict y)
{
    for (long i = 0; i < n; i++) {
        const double *a = A + i * n, *b = B + i * n;
        double sa[8] = {0, 0, 0, 0, 0, 0, 0, 0}, sb[8] = {0, 0, 0, 0, 0, 0, 0, 0};
        long j = 0;
        for (; j + 8 <= n; j += 8)
            for (int u = 0; u < 8; u++) {
                sa[u] += a[j + u] * x[j + u];
                sb[u] += b[j + u] * x[j + u];
            }
        double ta = ((sa[0] + sa[4]) + (sa[1] + sa[5])) + ((sa[2] + sa[6]) + (sa[3] + sa[7]));
        double tb = ((sb[0] + sb[4]) + (sb[1] + sb[5])) + ((sb[2] + sb[6]) + (sb[3] + sb[7]));
        for (; j < n; j++) {
            ta += a[j] * x[j];
            tb += b[j] * x[j];
        }
        tmp[i] = ta;
        y[i] = alpha * ta + beta * tb;
    }
}
