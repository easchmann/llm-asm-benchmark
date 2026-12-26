/*
 * heat3d(tsteps, n, A, B)
 *
 * A and B are n x n x n arrays of doubles laid out with the last index
 * fastest:  X[i][j][k] == X[(i * n + j) * n + k].  The arrays ping-pong:
 * per time step the interior is first written to B from A and then to A
 * from B.  Boundary elements are never written, so they keep their initial
 * values straight through, exactly as in the specification.
 *
 * Each half-sweep only reads from one array and only writes to the other
 * (the two arrays do not overlap), which is expressed with `restrict` so
 * the compiler may keep every neighbour row in registers/vector registers
 * while it streams along the unit-stristride k dimension.
 *
 * The arithmetic and its operand order are identical to the naive triple
 * loop in the specification (in particular each of the three scaled terms
 * is added in the same order), so the produced values have exactly the same
 * round-off behaviour.
 */

static inline void heat3d_half_sweep(double * restrict dst,
                                     const double * restrict src,
                                     long n, long n2)
{
    const double eighth = 0.125;

    for (long i = 1; i < n - 1; ++i) {
        /* three consecutive planes of src: i-1, i, i+1 */
        const double * restrict p_im = src + (i - 1) * n2;
        const double * restrict p_i  = src + i * n2;
        const double * restrict p_ip = src + (i + 1) * n2;
        double * restrict q_i = dst + i * n2;

        for (long j = 1; j < n - 1; ++j) {
            const double * restrict r_im = p_im + j * n;  /* src[i-1][j][*] */
            const double * restrict r_i  = p_i  + j * n;  /* src[i]  [j][*] */
            const double * restrict r_ip = p_ip + j * n;  /* src[i+1][j][*] */
            const double * restrict r_jm = r_i  - n;      /* src[i][j-1][*] */
            const double * restrict r_jp = r_i  + n;      /* src[i][j+1][*] */
            double * restrict out = q_i + j * n;

            for (long k = 1; k < n - 1; ++k) {
                const double c  = r_i[k];
                const double c2 = 2.0 * c;

                const double t1 = (r_ip[k]    - c2) + r_im[k];     /* i-term */
                const double t2 = (r_jp[k]    - c2) + r_jm[k];     /* j-term */
                const double t3 = (r_i[k + 1] - c2) + r_i[k - 1];  /* k-term */

                out[k] = (((eighth * t1) + (eighth * t2)) + (eighth * t3)) + c;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long n2 = n * n;
    double * restrict a = A;
    double * restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        heat3d_half_sweep(b, a, n, n2);
        heat3d_half_sweep(a, b, n, n2);
    }
}
