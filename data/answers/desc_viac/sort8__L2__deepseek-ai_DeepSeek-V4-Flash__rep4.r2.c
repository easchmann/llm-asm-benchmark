void sort8(long n, long *a) {
    for (long g = 0; g < n/8; g++) {
        long *base = a + 8*g;
        
        #define SWAP(i, j) do { \
            long tmp; \
            if (base[i] > base[j]) { tmp = base[i]; base[i] = base[j]; base[j] = tmp; } \
        } while(0)
        
        SWAP(0, 1); SWAP(2, 3); SWAP(4, 5); SWAP(6, 7);
        SWAP(0, 2); SWAP(1, 3); SWAP(4, 6); SWAP(5, 7);
        SWAP(0, 4); SWAP(1, 5); SWAP(2, 6); SWAP(3, 7);
        SWAP(1, 2); SWAP(5, 6);
        SWAP(0, 1); SWAP(3, 4); SWAP(5, 7);
        SWAP(2, 3); SWAP(4, 5);
        SWAP(3, 4);
        
        #undef SWAP
    }
}
