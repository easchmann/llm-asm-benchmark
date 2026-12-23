void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k, l;

    /* ------------------------------------------------------------------
     * Stage 1: tmp = alpha * (A * B)
     *
     * Row-major layout: (i,j) of a matrix with c columns is at i*c + j.
     * The accumulation over k is done in the natural order k = 0 .. nk-1
     * for a fixed i,j, so the result is exactly what the naive triple
     * loop computes.
     *
     * Inner loop over j keeps B rows, tmp rows contiguous, which is
     * cache friendly and auto-vectorisable.
     * ---------------------------------------------------------------- */
    for (i = 0; i < ni; ++i) {
        double *Ti = tmp + i * nj;
        const double *Ai = A + i * nk;

        for (j = 0; j < nj; ++j)
            Ti[j] = 0.0;

        for (k = 0; k < nk; ++k) {
            const double a = Ai[k];
            const double *Bk = B + k * nj;

            for (j = 0; j < nj; ++j)
                Ti[j] += a * Bk[j];
        }

        if (alpha != 1.0) {
            for (j = 0; j < nj; ++j)
                Ti[j] *= alpha;
        }
    }

    /* ------------------------------------------------------------------
     * Stage 2: D = beta * D + tmp * C
     *
     * First scale row i of D by beta (exactly one scaling per element),
     * then add tmp(i,j) * C(j,:) for j = 0 .. nj-1 in order, so the
     * summation over j matches the straightforward formulation.
     * ---------------------------------------------------------------- */
    for (i = 0; i < ni; ++i) {
        double *Di = D + i * nl;
        const double *Ti = tmp + i * nj;

        if (beta != 1.0) {
            for (l = 0; l < nl; ++l)
                Di[l] *= beta;
        }

        for (j = 0; j < nj; ++j) {
            const double t = Ti[j];
            const double *Cj = C + j * nl;

            for (l = 0; l < nl; ++l)
                Di[l] += t * Cj[l];
        }
    }
}
