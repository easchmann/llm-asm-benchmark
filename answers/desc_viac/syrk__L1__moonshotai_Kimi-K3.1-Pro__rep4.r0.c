void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    enum { I_TILE = 8, J_TILE = 64, K_TILE = 32 };

    /* Small problems avoid the tiling and panel-packing overhead. */
    if (n < I_TILE) {
        for (long i = 0; i < n; ++i) {
            const double *ai = A + i * m;

            for (long j = 0; j <= i; ++j) {
                const double *aj = A + j * m;
                double sum = 0.0;

                for (long k = 0; k < m; ++k)
                    sum += ai[k] * aj[k];

                C[i * n + j] = beta * C[i * n + j] + alpha * sum;
            }
        }
        return;
    }

    double sums[I_TILE * J_TILE];
    double panel[K_TILE * J_TILE];

    for (long i0 = 0; i0 < n; i0 += I_TILE) {
        long ib = n - i0;
        if (ib > I_TILE)
            ib = I_TILE;

        long j0 = 0;

        for (;;) {
            long jb;
            int diagonal_tile;

            if (j0 < i0) {
                /* This tile lies entirely below the diagonal. */
                jb = i0 - j0;
                if (jb > J_TILE)
                    jb = J_TILE;
                diagonal_tile = 0;
            } else {
                /* Compute the diagonal block, but store only its lower half. */
                j0 = i0;
                jb = ib;
                diagonal_tile = 1;
            }

            for (long ii = 0; ii < ib; ++ii) {
                double *sum_row = sums + ii * J_TILE;
                for (long jj = 0; jj < jb; ++jj)
                    sum_row[jj] = 0.0;
            }

            for (long k0 = 0; k0 < m; k0 += K_TILE) {
                long kb = m - k0;
                if (kb > K_TILE)
                    kb = K_TILE;

                /* Transpose a panel so the innermost computation is contiguous. */
                for (long jj = 0; jj < jb; ++jj) {
                    const double *src = A + (j0 + jj) * m + k0;
                    for (long kk = 0; kk < kb; ++kk)
                        panel[kk * J_TILE + jj] = src[kk];
                }

                for (long ii = 0; ii < ib; ++ii) {
                    const double *ai = A + (i0 + ii) * m + k0;
                    double *restrict sum_row = sums + ii * J_TILE;

                    for (long kk = 0; kk < kb; ++kk) {
                        const double a = ai[kk];
                        const double *restrict panel_row =
                            panel + kk * J_TILE;

                        for (long jj = 0; jj < jb; ++jj)
                            sum_row[jj] += a * panel_row[jj];
                    }
                }
            }

            for (long ii = 0; ii < ib; ++ii) {
                const double *sum_row = sums + ii * J_TILE;
                double *dst = C + (i0 + ii) * n + j0;
                long width = diagonal_tile ? ii + 1 : jb;

                for (long jj = 0; jj < width; ++jj)
                    dst[jj] = beta * dst[jj] + alpha * sum_row[jj];
            }

            if (diagonal_tile)
                break;

            j0 += J_TILE;
        }
    }
}
