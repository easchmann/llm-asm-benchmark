#include <math.h>

void sort8(long n, long *a) {
    long g;
    for (g = 0; g < n / 8; g++) {
        long *p = a + 8 * g;
        /* Sort 8 elements using a simple approach: insertion sort or similar.
           We'll use a network-free approach: just do a straightforward sort
           of the 8 elements. Since 8 is small, we can use a simple method.
           
           Let's use a sorting network for 8 elements, or just a simple
           insertion sort on the 8 elements.
        */
        long i, j;
        long tmp;
        
        /* Simple insertion sort on 8 elements */
        for (i = 1; i < 8; i++) {
            tmp = p[i];
            j = i - 1;
            while (j >= 0 && p[j] > tmp) {
                p[j + 1] = p[j];
                j--;
            }
            p[j + 1] = tmp;
        }
    }
}
