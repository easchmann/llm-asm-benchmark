#include <math.h>

#define CMP(I, J)                                                      \
    do {                                                               \
        long _x = (p)[I];                                              \
        long _y = (p)[J];                                              \
        if (_y < _x) {                                                 \
            (p)[I] = _y;                                               \
            (p)[J] = _x;                                               \
        }                                                              \
    } while (0)

void sort8(long n, long *a)
{
    /* n is a positive multiple of 8 */
    long m = n / 8;

    for (long g = 0; g < m; ++g) {
        long *p = a + g * 8;

        /* Optimal 19-comparator sorting network for 8 elements. */
        /* Layer 1 */
        CMP(0, 1);
        CMP(2, 3);
        CMP(4, 5);
        CMP(6, 7);

        /* Layer 2 */
        CMP(0, 2);
        CMP(1, 3);
        CMP(4, 6);
        CMP(5, 7);

        /* Layer 3 */
        CMP(1, 2);
        CMP(5, 6);
        CMP(0, 4);
        CMP(3, 7);

        /* Layer 4 */
        CMP(1, 5);
        CMP(2, 6);

        /* Layer 5 */
        CMP(1, 4);
        CMP(3, 6);

        /* Layer 6 */
        CMP(2, 4);
        CMP(3, 5);

        /* Layer 7 */
        CMP(3, 4);
    }
}
