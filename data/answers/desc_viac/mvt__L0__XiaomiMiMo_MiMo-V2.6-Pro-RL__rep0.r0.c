/*
 * mvt -- matrix-vector products with the transposed matrix.
 *
 *     x1 += A   * y_1
 *     x2 += A^T * y_2
 *
 * A is an n x n matrix stored row-major, so its element (i, j) is
 * A[i*n + j].  x1 and x2 are read as well as written and only ever grow:
 * the products are added to their incoming values.
 *
 * Note on the loop order: for every single entry of x1 and x2 the addends
 * are accumulated over j = 0, 1, ..., n-1 in exactly that order.  Only the
 * nesting of the loop levels is permuted where this helps the memory
 * access pattern; the rounding of each intermediate sum therefore matches
 * the straightforward reference code bit for bit (up to whatever the
 * compiler does in both cases, e.g. FP contraction).
 */

/* Blocking factor for the transposed product: a tile of i's has
   8*MVT_BLK bytes of x2 and of one row of A, comfortably inside L1. */
#define MVT_BLK 512

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* ---- x1[i] += sum_j A[i*n + j] * y_1[j] -------------------------
       One row of A at a time is read with stride 1 and dotted with y_1,
       so the natural "i outside, j inside" order is already optimal.
       The running sum is kept in a scalar, so it can live in a register. */
    for (i = 0; i < n; i++) {
        const double *row = A + i * n;
        double s = x1[i];

        for (j = 0; j < n; j++) {
            s += row[j] * y_1[j];
        }

        x1[i] = s;
    }

    /* ---- x2[i] += sum_j A[j*n + i] * y_2[j] -------------------------
       Here a column of A is wanted, which would give a stride of n.
       Instead the innermost loop runs over i, so each row of A is read
       sequentially.  The i dimension is tiled, keeping one block of x2
       hot in cache while a contiguous segment of every row of A is
       streamed through it.  The j-tiles are visited in increasing order
       and, inside a tile, j itself increases, so every x2[i] still
       receives its products in increasing j order. */
    for (long i0 = 0; i0 < n; i0 += MVT_BLK) {
        long i1 = i0 + MVT_BLK;
        if (i1 > n) {
            i1 = n;
        }

        for (long j0 = 0; j0 < n; j0 += MVT_BLK) {
            long j1 = j0 + MVT_BLK;
            if (j1 > n) {
                j1 = n;
            }

            for (j = j0; j < j1; j++) {
                const double *row = A + j * n;
                const double c = y_2[j];

                for (i = i0; i < i1; i++) {
                    x2[i] += row[i] * c;
                }
            }
        }
    }
}
