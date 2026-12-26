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
    
    /* Load compare-exchange network indices into registers */
    /* NET[19][2] = {
     * {0,1}, {2,3}, {4,5}, {6,7},  -- stage 1
     * {0,2}, {1,3}, {4,6}, {5,7},  -- stage 2
     * {1,2}, {5,6},              -- stage 3
     * {0,4}, {3,7}, {1,5}, {2,6}, -- stage 4
     * {1,4}, {3,6}, {2,4}, {3,5}, -- stage 5
     * {3,4}                      -- stage 6
     * }
     */
    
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
    
    /* Stage 4: {0,4}, {3,7}, {1,5}, {2,6} - stride 4 */
    vmovdqa %ymm0, %ymm1
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2  /* swap 128-bit lanes: [4,5,6,7,0,1,2,3] */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vperm2i128 $0x01, %ymm3, %ymm0, %ymm0  /* restore */
    
    /* Stage 5: {1,4}, {3,6}, {2,4}, {3,5} */
    /* {1,4}, {3,6} - cross-lane stride 3 and 3 */
    vmovdqa %ymm0, %ymm1
    vpermq $0b01001110, %ymm0, %ymm2  /* [1,4,3,6,5,0,7,2] - approx */
    /* Better: use vpermpd for cross-lane */
    vpermpd $0b01001110, %ymm0, %ymm2  /* indices: 1,4,3,6 in each lane */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vpermpd $0b01001110, %ymm3, %ymm0, %ymm0
    
    /* {2,4}, {3,5} */
    vmovdqa %ymm0, %ymm1
    vpermpd $0b10010011, %ymm0, %ymm2  /* indices: 2,4,3,5 */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vpermpd $0b10010011, %ymm3, %ymm0, %ymm0
    
    /* Stage 6: {3,4} - middle elements */
    vmovdqa %ymm0, %ymm1
    vpermpd $0b00111001, %ymm0, %ymm2  /* swap indices 3 and 4 (cross-lane) */
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm0
    vpermpd $0b00111001, %ymm3, %ymm0, %ymm0
    
    /* Store back */
    vmovdqu %ymm0, (%rsi)
    
    /* Next chunk */
    addq $32, %rsi        /* advance by 8*4=32 bytes */
    decq %rcx
    jnz .Lchunk_loop
    
.Lend:
    ret

.size sort8, .-sort8
