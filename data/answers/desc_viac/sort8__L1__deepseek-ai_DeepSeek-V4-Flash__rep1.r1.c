#include <math.h>

void sort8(long n, long *a) {
    /* Process each group of 8 elements independently */
    for (long g = 0; g < n; g += 8) {
        long *base = a + g;
        /* Sort the 8 elements using insertion sort, unrolled for speed */
        long temp;
        long j;
        
        /* Insert element at index 1 */
        temp = base[1];
        j = 0;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        /* Insert element at index 2 */
        temp = base[2];
        j = 1;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        /* Insert element at index 3 */
        temp = base[3];
        j = 2;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        /* Insert element at index 4 */
        temp = base[4];
        j = 3;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        /* Insert element at index 5 */
        temp = base[5];
        j = 4;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        /* Insert element at index 6 */
        temp = base[6];
        j = 5;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        /* Insert element at index 7 */
        temp = base[7];
        j = 6;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
    }
}
