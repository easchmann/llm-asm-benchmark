/* Transformed-C control for mvt: the two sweeps (x1 = A y1 by rows, x2 = A^T y2 by columns) fused into one pass
   over the rows of A. x2 is updated with contiguous row slices (same order of terms as ref.c); the row dot product
   for x1 uses 8 partial sums (reassociated, within the 1e-8 tolerance). No intrinsics. */
void ref_mvt(long n, double *restrict x1, double *restrict x2, const double *restrict y_1, const double *restrict y_2,
             const double *restrict A)
{
    for (long i = 0; i < n; i++) {
        const double *a = A + i * n;
        double yi = y_2[i];
        double acc[8] = {0, 0, 0, 0, 0, 0, 0, 0};
        long j = 0;
        for (; j + 8 <= n; j += 8)
            for (int u = 0; u < 8; u++) {
                acc[u] += a[j + u] * y_1[j + u];
                x2[j + u] += a[j + u] * yi;
            }
        double t = ((acc[0] + acc[4]) + (acc[1] + acc[5])) + ((acc[2] + acc[6]) + (acc[3] + acc[7]));
        for (; j < n; j++) {
            t += a[j] * y_1[j];
            x2[j] += a[j] * yi;
        }
        x1[i] += t;
    }
}
