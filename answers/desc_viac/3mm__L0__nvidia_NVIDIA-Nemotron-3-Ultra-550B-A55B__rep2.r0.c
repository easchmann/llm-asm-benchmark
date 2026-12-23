void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* Block size tuned for L1 cache (adjust if needed) */
    const long BLOCK = 32;

    /* ---------- E = A * B (ni x nk) * (nk x nj) ---------- */
    for (long i = 0; i < ni * nj; ++i) E[i] = 0.0;

    for (long i = 0; i < ni; i += BLOCK) {
        long i_end = (i + BLOCK < ni) ? i + BLOCK : ni;
        for (long k = 0; k < nk; k += BLOCK) {
            long k_end = (k + BLOCK < nk) ? k + BLOCK : nk;
            for (long j = 0; j < nj; j += BLOCK) {
                long j_end = (j + BLOCK < nj) ? j + BLOCK : nj;
                for (long ii = i; ii < i_end; ++ii) {
                    for (long kk = k; kk < k_end; ++kk) {
                        double a = A[ii * nk + kk];
                        for (long jj = j; jj < j_end; ++jj) {
                            E[ii * nj + jj] += a * B[kk * nj + jj];
                        }
                    }
                }
            }
        }
    }

    /* ---------- F = C * D (nj x nm) * (nm x nl) ---------- */
    for (long i = 0; i < nj * nl; ++i) F[i] = 0.0;

    for (long i = 0; i < nj; i += BLOCK) {
        long i_end = (i + BLOCK < nj) ? i + BLOCK : nj;
        for (long k = 0; k < nm; k += BLOCK) {
            long k_end = (k + BLOCK < nm) ? k + BLOCK : nm;
            for (long j = 0; j < nl; j += BLOCK) {
                long j_end = (j + BLOCK < nl) ? j + BLOCK : nl;
                for (long ii = i; ii < i_end; ++ii) {
                    for (long kk = k; kk < k_end; ++kk) {
                        double c = C[ii * nm + kk];
                        for (long jj = j; jj < j_end; ++jj) {
                            F[ii * nl + jj] += c * D[kk * nl + jj];
                        }
                    }
                }
            }
        }
    }

    /* ---------- G = E * F (ni x nj) * (nj x nl) ---------- */
    for (long i = 0; i < ni * nl; ++i) G[i] = 0.0;

    for (long i = 0; i < ni; i += BLOCK) {
        long i_end = (i + BLOCK < ni) ? i + BLOCK : ni;
        for (long k = 0; k < nj; k += BLOCK) {
            long k_end = (k + BLOCK < nj) ? k + BLOCK : nj;
            for (long j = 0; j < nl; j += BLOCK) {
                long j_end = (j + BLOCK < nl) ? j + BLOCK : nl;
                for (long ii = i; ii < i_end; ++ii) {
                    for (long kk = k; kk < k_end; ++kk) {
                        double e = E[ii * nj + kk];
                        for (long jj = j; jj < j_end; ++jj) {
                            G[ii * nl + jj] += e * F[kk * nl + jj];
                        }
                    }
                }
            }
        }
    }
}
