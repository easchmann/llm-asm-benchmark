void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    const long block_i = 64;
    const long block_j = 64;

    /* n and m are guaranteed to be at least 1, but stay safe anyway. */
    if (n < 1 || m < 1) return;

    /*
     * Cache-blocked traversal: for a tile of rows of A we touch only a
     * limited number of A rows, so they can be reused while a whole tile
     * of C is updated.  Row i of C is updated only in columns j = 0..i.
     */
    for (long i0 = 0; i0 < n; i0 += block_i) {
        long i1 = (i0 + block_i < n) ? (i0 + block_i) : n;

        for (long j0 = 0; j0 < i1; j0 += block_j) {
            long j1 = (j0 + block_j < i1) ? (j0 + block_j) : i1;

            for (long i = i0; i < i1; i++) {
                const double *ai = A + (unsigned long)i * (unsigned long)m;
                double *ci = C + (unsigned long)i * (unsigned long)n;

                /* rightmost column touched in this row and j-tile */
                long jend = (i < j1 - 1) ? i : (j1 - 1);
                long j = j0;

                /* four dot products at a time: keeps ai and a0..a3 hot */
                for (; j + 3 <= jend; j += 4) {
                    const double *a0 = A + (unsigned long)j * (unsigned long)m;
                    const double *a1 = a0 + m;
                    const double *a2 = a1 + m;
                    const double *a3 = a2 + m;

                    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
                    long k = 0;

                    for (; k + 3 < m; k += 4) {
                        const double v0 = ai[k];
                        const double v1 = ai[k + 1];
                        const double v2 = ai[k + 2];
                        const double v3 = ai[k + 3];

                        s0 += v0 * a0[k] + v1 * a0[k + 1] + v2 * a0[k + 2] + v3 * a0[k + 3];
                        s1 += v0 * a1[k] + v1 * a1[k + 1] + v2 * a1[k + 2] + v3 * a1[k + 3];
                        s2 += v0 * a2[k] + v1 * a2[k + 1] + v2 * a2[k + 2] + v3 * a2[k + 3];
                        s3 += v0 * a3[k] + v1 * a3[k + 1] + v2 * a3[k + 2] + v3 * a3[k + 3];
                    }
                    for (; k < m; k++) {
                        const double v = ai[k];
                        s0 += v * a0[k];
                        s1 += v * a1[k];
                        s2 += v * a2[k];
                        s3 += v * a3[k];
                    }

                    ci[j]     = beta * ci[j]     + alpha * s0;
                    ci[j + 1] = beta * ci[j + 1] + alpha * s1;
                    ci[j + 2] = beta * ci[j + 2] + alpha * s2;
                    ci[j + 3] = beta * ci[j + 3] + alpha * s3;
                }

                /* remaining columns of this tile */
                for (; j <= jend; j++) {
                    const double *aj = A + (unsigned long)j * (unsigned long)m;

                    double s = 0.0;
                    long k = 0;

                    for (; k + 3 < m; k += 4) {
                        s += ai[k]     * aj[k]
                           + ai[k + 1] * aj[k + 1]
                           + ai[k + 2] * aj[k + 2]
                           + ai[k + 3] * aj[k + 3];
                    }
                    for (; k < m; k++) {
                        s += ai[k] * aj[k];
                    }

                    ci[j] = beta * ci[j] + alpha * s;
                }
            }
        }
    }
}
