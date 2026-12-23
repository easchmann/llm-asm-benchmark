```c
#include <math.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements
    for (long g = 0; g < n; g += 8) {
        long *base = a + g;
        
        // Unrolled insertion sort for 8 elements (0..7)
        // This sorts the 8 elements in-place in ascending order
        
        // Insert element 1
        long temp = base[1];
        long j = 0;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        // Insert element 2
        temp = base[2];
        j = 1;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        // Insert element 3
        temp = base[3];
        j = 2;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        // Insert element 4
        temp = base[4];
        j = 3;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        // Insert element 5
        temp = base[5];
        j = 4;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        // Insert element 6
        temp = base[6];
        j = 5;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
        
        // Insert element 7 (last one)
        temp = base[7];
        j = 6;
        while (j >= 0 && base[j] > temp) {
            base[j+1] = base[j];
            j--;
        }
        base[j+1] = temp;
    }
}
