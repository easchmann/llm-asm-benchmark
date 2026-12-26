/*
 * sort8: in-place bitonic sorting network for 8-element chunks
 * void sort8(long n, long *a)
 * n: positive multiple of 8
 * a: array of n int64 elements
 */

.section .text
.globl sort8
.type sort8, @function
sort8:
    /* 
     * System V AMD64 ABI:
     * rdi = n (count)
     * rsi = a (pointer)
     */
    
    testq %rdi, %rdi
    jle .Lend
    
    /* Process in chunks of 8 */
    movq %rdi, %rcx         /* rcx = n */
    shrq $3, %rcx           /* rcx = n/8 (number of chunks) */
    testq %rcx, %rcx
    je .Lend
    
.Lchunk_loop:
    /* Load 8 elements from memory */
    vmovdqu (%rsi), %ymm0       /* load 8 x 64-bit = 256 bits */
    
    /* Stage 1: {0,1}, {2,3}, {4,5}, {6,7} - adjacent pairs */
    vmovdqa %ymm0, %ymm1
    vpermq $0b11011001, %ymm0, %ymm2  /* swap adjacent: [1,0,3,2,5,4,7,6] */
    vmaxpd %ymm2, %ymm0, %ymm3        /* max of pairs */
    vminpd %ymm2, %ymm0, %ymm0        /* min of pairs */
    vblendpd $0b11011001, %ymm3, %ymm0, %ymm0  /* restore order: min in even, max in odd */
    
    /* Stage 2: {0,2}, {1,3}, {4,6}, {5,7} - stride 2 */
    vmovdqa %ymm0, %ymm1
    vpermq $0b10001110, %ymm0, %ymm2  /* [2,3,0,1,6,7,4,5] */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vblendpd $0b10001110, %ymm3, %ymm0, %ymm0
    
    /* Stage 3: {1,2}, {5,6} - cross pairs */
    vmovdqa %ymm0, %ymm1
    vpermq $0b10010011, %ymm0, %ymm2  /* [1,2,3,0,5,6,7,4] */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vblendpd $0b10010011, %ymm3, %ymm0, %ymm0
    
    /* Stage 4: {0,4}, {3,7}, {1,5}, {2,6} - stride 4 (cross 128-bit lanes) */
    vmovdqa %ymm0, %ymm1
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2  /* swap 128-bit lanes: [4,5,6,7,0,1,2,3] */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vperm2i128 $0x01, %ymm3, %ymm0, %ymm0  /* restore */
    
    /* Stage 5: {1,4}, {3,6}, {2,4}, {3,5} */
    /* {1,4}, {3,6} - cross-lane pairs */
    vmovdqa %ymm0, %ymm1
    vpermd $0x4E, %ymm0, %ymm2           /* indices per lane: 1,4,3,6 -> 0x4E = 01 00 11 10 */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vpermd $0x4E, %ymm3, %ymm0, %ymm0
    
    /* {2,4}, {3,5} */
    vmovdqa %ymm0, %ymm1
    vpermd $0x93, %ymm0, %ymm2           /* indices per lane: 2,4,3,5 -> 0x93 = 10 01 00 11 */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vpermd $0x93, %ymm3, %ymm0, %ymm0
    
    /* Stage 6: {3,4} - middle elements (cross-lane swap) */
    vmovdqa %ymm0, %ymm1
    vpermd $0x39, %ymm0, %ymm2           /* indices per lane: swap 3<->4 -> 0x39 = 00 11 10 01 */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vpermd $0x39, %ymm3, %ymm0, %ymm0
    
    /* Store back */
    vmovdqu %ymm0, (%rsi)
    
    /* Next chunk */
    addq $32, %rsi        /* advance by 8*4=32 bytes (8 elements * 8 bytes) */
    decq %rcx
    jnz .Lchunk_loop
    
.Lend:
    ret

.size sort8, .-sort8
