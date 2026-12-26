/*
 * sort8.c
 *
 * void sort8(long n, long *a);
 *
 * Sorts every group of 8 consecutive 64-bit words of a[] in ascending order,
 * in place.  n is a positive multiple of 8 and a[] holds exactly n words.
 *
 * Each block of 8 words is ordered with the 19-comparator sorting network
 * specified by NET[]:
 *
 *   (0,1) (2,3) (4,5) (6,7) | (0,2) (1,3) (4,6) (5,7) | (1,2) (5,6)
 *   (0,4) (3,7) | (1,5) (2,6) (1,4) (3,6) | (2,4) (3,5) (3,4)
 *
 * A comparator (i,j) leaves the smaller word at index i and the larger word at
 * index j, i.e. it is exactly "if (v[i] > v[j]) swap(v[i], v[j])".  Applying
 * the 19 comparators in the given order fully sorts the 8 words, so the arrays
 * produced are identical to those of the reference NET[]-driven code.
 *
 * The network is unrolled by hand and the eight words are kept in local
 * variables, so gcc keeps them in registers for the whole block: there are
 * 8 loads, ~19 conditional swaps (compiled to conditional moves) and 8 stores
 * per block.  No inline assembly, no intrinsics, no dependencies beyond C11.
 */

#define SORT8_CMP_SWAP(x, y)                        \
    do {                                            \
        const long sort8_lo_ = (x);                 \
        const long sort8_hi_ = (y);                 \
        if (sort8_lo_ > sort8_hi_) {                \
            (x) = sort8_hi_;                        \
            (y) = sort8_lo_;                        \
        }                                           \
    } while (0)

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        long *v = a + g;

        long w0 = v[0];
        long w1 = v[1];
        long w2 = v[2];
        long w3 = v[3];
        long w4 = v[4];
        long w5 = v[5];
        long w6 = v[6];
        long w7 = v[7];

        /* stage 1 : (0,1) (2,3) (4,5) (6,7) */
        SORT8_CMP_SWAP(w0, w1);
        SORT8_CMP_SWAP(w2, w3);
        SORT8_CMP_SWAP(w4, w5);
        SORT8_CMP_SWAP(w6, w7);

        /* stage 2 : (0,2) (1,3) (4,6) (5,7) */
        SORT8_CMP_SWAP(w0, w2);
        SORT8_CMP_SWAP(w1, w3);
        SORT8_CMP_SWAP(w4, w6);
        SORT8_CMP_SWAP(w5, w7);

        /* stage 3 : (1,2) (5,6) (0,4) (3,7) */
        SORT8_CMP_SWAP(w1, w2);
        SORT8_CMP_SWAP(w5, w6);
        SORT8_CMP_SWAP(w0, w4);
        SORT8_CMP_SWAP(w3, w7);

        /* stage 4 : (1,5) (2,6) (1,4) (3,6) */
        SORT8_CMP_SWAP(w1, w5);
        SORT8_CMP_SWAP(w2, w6);
        SORT8_CMP_SWAP(w1, w4);
        SORT8_CMP_SWAP(w3, w6);

        /* stage 5 : (2,4) (3,5) (3,4) */
        SORT8_CMP_SWAP(w2, w4);
        SORT8_CMP_SWAP(w3, w5);
        SORT8_CMP_SWAP(w3, w4);

        v[0] = w0;
        v[1] = w1;
        v[2] = w2;
        v[3] = w3;
        v[4] = w4;
        v[5] = w5;
        v[6] = w6;
        v[7] = w7;
    }
}

#undef SORT8_CMP_SWAP
