/*
 * bicg
 *
 *   q = A p    (A is n x m, stored row-major: A(i, j) = A[i*m + j])
 *   s = A^T r
 *
 * s and p have length m, q and r have length n.
 * s and q are outputs only; the five arrays never overlap.
 */

void bicg(long m, long n,
          const double *A, double *s, double *q,
          const double *p, const double *r)
{
    /* The spec guarantees that no two arrays overlap, so locally
       qualified pointers let the compiler assume the same. */
    const double * restrict AR = A;
          double * restrict S  = s;
          double * restrict Q  = q;
    const double * restrict P  = p;
    const double * restrict R  = r;

    long i, j;

    for (j = 0; j < m; ++j) {
        S[j] = 0.0;
    }

    i = 0;

    /*
     * Rows are processed several at a time.  For a group of rows the
     * update of a single S[j] is still performed strictly in increasing
     * row order, and every row's dot product is accumulated strictly in
     * increasing column order, so the result is exactly that of the
     * reference loops.  Interleaving independent rows merely gives the
     * CPU several independent dependency chains to work on.
     */

    /* ---------- 4 rows at a time ---------- */
    for (; i + 4 <= n; i += 4) {
        const double * const a0 = AR + (i    ) * m;
        const double * const a1 = AR + (i + 1) * m;
        const double * const a2 = AR + (i + 2) * m;
        const double * const a3 = AR + (i + 3) * m;

        const double r0 = R[i    ], r1 = R[i + 1];
        const double r2 = R[i + 2], r3 = R[i + 3];

        double q0 = 0.0, q1 = 0.0, q2 = 0.0, q3 = 0.0;

        /* s += r[i] * A[i, :]  for the four rows (one load/store of s). */
        for (j = 0; j < m; ++j) {
            const double a0j = a0[j], a1j = a1[j], a2j = a2[j], a3j = a3[j];
            double t = S[j];

            t += r0 * a0j;
            t += r1 * a1j;
            t += r2 * a2j;
            t += r3 * a3j;

            S[j] = t;
        }

        /* q[i] = A[i, :] . p  for the four rows. */
        for (j = 0; j < m; ++j) {
            const double pj = P[j];

            q0 += a0[j] * pj;
            q1 += a1[j] * pj;
            q2 += a2[j] * pj;
            q3 += a3[j] * pj;
        }

        Q[i    ] = q0;
        Q[i + 1] = q1;
        Q[i + 2] = q2;
        Q[i + 3] = q3;
    }

    /* ---------- 2 rows at a time ---------- */
    for (; i + 2 <= n; i += 2) {
        const double * const a0 = AR + (i    ) * m;
        const double * const a1 = AR + (i + 1) * m;

        const double r0 = R[i], r1 = R[i + 1];

        double q0 = 0.0, q1 = 0.0;

        for (j = 0; j < m; ++j) {
            const double a0j = a0[j], a1j = a1[j];
            double t = S[j];

            t += r0 * a0j;
            t += r1 * a1j;

            S[j] = t;
        }

        for (j = 0; j < m; ++j) {
            const double pj = P[j];

            q0 += a0[j] * pj;
            q1 += a1[j] * pj;
        }

        Q[i    ] = q0;
        Q[i + 1] = q1;
    }

    /* ---------- remaining single rows ---------- */
    for (; i < n; ++i) {
        const double * const a0 = AR + i * m;
        const double r0 = R[i];
        double q0 = 0.0;

        for (j = 0; j < m; ++j) {
            S[j] += r0 * a0[j];
        }

        for (j = 0; j < m; ++j) {
            q0 += a0[j] * P[j];
        }

        Q[i] = q0;
    }
}
