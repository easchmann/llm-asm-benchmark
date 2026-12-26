/*
 *  syrk:  C := alpha * A * A^T + beta * C   (lower triangle of C only)
 *
 *  A is n x m, C is n x n, both row-major.
 *  Only entries with j <= i are touched in C.
 */

/* Compute one element:
 *     *c := alpha * (a . b) + beta * (*c)
 * The k-loop uses four independent accumulation chains so that the
 * compiler can issue several independent multiply/adds per cycle.
 */
static inline void s_syrk_cell(long m, double alpha, double beta,
                               double *c, const double *a, const double *b)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0, tail = 0.0;
    long k = 0;

    for (; k + 3 < m; k += 4) {
        double a0 = a[k],     a1 = a[k + 1], a2 = a[k + 2], a3 = a[k + 3];
        double b0 = b[k],     b1 = b[k + 1], b2 = b[k + 2], b3 = b[k + 3];

        s0 += a0 * b0;
        s1 += a1 * b1;
        s2 += a2 * b2;
        s3 += a3 * b3;
    }
    for (; k < m; ++k)
        tail += a[k] * b[k];

    {
        const double s = ((s0 + s1) + (s2 + s3)) + tail;

        if (beta == 0.0)
            *c = alpha * s;
        else
            *c = alpha * s + beta * (*c);
    }
}

/* Micro kernel: update a 2 x 4 block of C (2 rows, 4 columns) with
 *     C(row r, col c) .= alpha * (a_r . b_c) + beta * C(row r, col c)
 * The eight accumulators stay in registers over the whole k-loop, which
 * keeps the memory traffic low and gives the CPU plenty of ILP.
 */
static inline void s_syrk_2x4(long m, double alpha, double beta,
                              double *c, long ldc,
                              const double *a0, const double *a1,
                              const double *b0, const double *b1,
                              const double *b2, const double *b3)
{
    double s00 = 0.0, s01 = 0.0, s02 = 0.0, s03 = 0.0;
    double s10 = 0.0, s11 = 0.0, s12 = 0.0, s13 = 0.0;
    long k;

    for (k = 0; k < m; ++k) {
        double y0 = a0[k], y1 = a1[k];
        double x0 = b0[k], x1 = b1[k], x2 = b2[k], x3 = b3[k];

        s00 += y0 * x0;
        s01 += y0 * x1;
        s02 += y0 * x2;
        s03 += y0 * x3;

        s10 += y1 * x0;
        s11 += y1 * x1;
        s12 += y1 * x2;
        s13 += y1 * x3;
    }

    if (beta == 0.0) {
        c[0]       = alpha * s00;
        c[1]       = alpha * s01;
        c[2]       = alpha * s02;
        c[3]       = alpha * s03;
        c[ldc]     = alpha * s10;
        c[ldc + 1] = alpha * s11;
        c[ldc + 2] = alpha * s12;
        c[ldc + 3] = alpha * s13;
    } else {
        c[0]       = alpha * s00 + beta * c[0];
        c[1]       = alpha * s01 + beta * c[1];
        c[2]       = alpha * s02 + beta * c[2];
        c[3]       = alpha * s03 + beta * c[3];
        c[ldc]     = alpha * s10 + beta * c[ldc];
        c[ldc + 1] = alpha * s11 + beta * c[ldc + 1];
        c[ldc + 2] = alpha * s12 + beta * c[ldc + 2];
        c[ldc + 3] = alpha * s13 + beta * c[ldc + 3];
    }
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    const long B = 32;          /* i/j tile size */
    long i0, j0;

    for (i0 = 0; i0 < n; i0 += B) {
        long bi = n - i0;
        if (bi > B) bi = B;

        for (j0 = 0; j0 <= i0; j0 += B) {
            long bj = n - j0;
            if (bj > B) bj = B;

            double *Cij = C + i0 * n + j0;    /* top-left of the tile in C */

            if (j0 == i0) {
                /*
                 * Diagonal tile: only the part j <= i is updated.
                 */
                long r, c;
                for (r = 0; r < bi; ++r) {
                    const double *ar = A + (i0 + r) * m;
                    double       *cr = Cij + r * n;
                    long cl = r + 1;
                    if (cl > bj) cl = bj;

                    for (c = 0; c < cl; ++c)
                        s_syrk_cell(m, alpha, beta, cr + c,
                                    ar, A + (j0 + c) * m);
                }
            } else {
                /*
                 * Non-diagonal tile: since tiles are aligned on the same
                 * grid, j0 + bj - 1 <= i0 - 1, i.e. every entry of this
                 * tile lies strictly below the diagonal and may be written.
                 */
                long r = 0, c;

                for (; r + 2 <= bi; r += 2) {
                    const double *a0 = A + (i0 + r) * m;
                    const double *a1 = a0 + m;
                    double       *c0 = Cij + r * n;
                    double       *c1 = c0 + n;

                    c = 0;
                    for (; c + 4 <= bj; c += 4) {
                        const double *b0 = A + (j0 + c) * m;

                        s_syrk_2x4(m, alpha, beta, c0 + c, n,
                                   a0, a1,
                                   b0, b0 + m, b0 + 2 * m, b0 + 3 * m);
                    }
                    for (; c < bj; ++c) {
                        const double *bc = A + (j0 + c) * m;

                        s_syrk_cell(m, alpha, beta, c0 + c, a0, bc);
                        s_syrk_cell(m, alpha, beta, c1 + c, a1, bc);
                    }
                }

                for (; r < bi; ++r) {
                    const double *ar = A + (i0 + r) * m;
                    double       *cr = Cij + r * n;

                    for (c = 0; c < bj; ++c)
                        s_syrk_cell(m, alpha, beta, cr + c,
                                    ar, A + (j0 + c) * m);
                }
            }
        }
    }
}
