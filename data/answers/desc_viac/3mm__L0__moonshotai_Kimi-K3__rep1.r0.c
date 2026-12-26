#define TILE_J 256L

static void matmul(long rows, long cols, long inner,
                   double *restrict out,
                   const double *restrict lhs,
                   const double *restrict rhs)
{
    long i = 0;

    /* Process four output rows at a time so each row of rhs is reused. */
    for (; i <= rows - 4; i += 4) {
        for (long j0 = 0; j0 < cols; j0 += TILE_J) {
            long width = cols - j0;
            if (width > TILE_J)
                width = TILE_J;

            double *restrict o0 = out + (i + 0) * cols + j0;
            double *restrict o1 = out + (i + 1) * cols + j0;
            double *restrict o2 = out + (i + 2) * cols + j0;
            double *restrict o3 = out + (i + 3) * cols + j0;

            for (long j = 0; j < width; j++) {
                o0[j] = 0.0;
                o1[j] = 0.0;
                o2[j] = 0.0;
                o3[j] = 0.0;
            }

            const double *restrict a0 = lhs + (i + 0) * inner;
            const double *restrict a1 = lhs + (i + 1) * inner;
            const double *restrict a2 = lhs + (i + 2) * inner;
            const double *restrict a3 = lhs + (i + 3) * inner;

            for (long k = 0; k < inner; k++) {
                const double x0 = a0[k];
                const double x1 = a1[k];
                const double x2 = a2[k];
                const double x3 = a3[k];
                const double *restrict r = rhs + k * cols + j0;

                for (long j = 0; j < width; j++) {
                    const double rv = r[j];
                    o0[j] += x0 * rv;
                    o1[j] += x1 * rv;
                    o2[j] += x2 * rv;
                    o3[j] += x3 * rv;
                }
            }
        }
    }

    /* Remaining rows. */
    for (; i < rows; i++) {
        for (long j0 = 0; j0 < cols; j0 += TILE_J) {
            long width = cols - j0;
            if (width > TILE_J)
                width = TILE_J;

            double *restrict o = out + i * cols + j0;
            const double *restrict a = lhs + i * inner;

            for (long j = 0; j < width; j++)
                o[j] = 0.0;

            for (long k = 0; k < inner; k++) {
                const double x = a[k];
                const double *restrict r = rhs + k * cols + j0;

                for (long j = 0; j < width; j++)
                    o[j] += x * r[j];
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    matmul(ni, nj, nk, E, A, B);
    matmul(nj, nl, nm, F, C, D);
    matmul(ni, nl, nj, G, E, F);
}
