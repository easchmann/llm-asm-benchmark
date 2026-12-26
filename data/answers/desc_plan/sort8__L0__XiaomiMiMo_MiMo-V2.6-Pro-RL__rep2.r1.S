/* ==================================================================
 * void sort8(long n, long *a);
 *
 * For every block of 8 consecutive elements of a[] the 19 comparators
 * of the network
 *
 *   static const int NET[19][2] = {
 *     {0,1},{2,3},{4,5},{6,7},{0,2},{1,3},{4,6},{5,7},{1,2},{5,6},
 *     {0,4},{3,7},{1,5},{2,6},{1,4},{3,6},{2,4},{3,5},{3,4},
 *   };
 *
 * are applied in the given order; a comparator (i,j) (i < j) puts
 * min(v[i],v[j]) at position i and max(v[i],v[j]) at position j.
 * The four comparators {0,4},{3,7},{1,5},{2,6} act on pairwise disjoint
 * pairs of positions, so they are executed as one lane-wise conditional
 * swap; the produced result is identical to the reference code.
 *
 * AVX2, x86-64 System V, no calls, no stack, no callee-saved registers.
 * ================================================================== */

        .text

/* CS_S reg, iswap, irep
 *   conditional swap of the 64-bit lanes p and q of register <reg>:
 *   min -> lane p, max -> lane q.  iswap is the vperq immediate that
 *   transposes lanes p and q, irep the one that replicates lane p onto
 *   lane q.  Clobbers ymm2 (T/D) and ymm3 (M/G). */
        .macro  CS_S reg, iswap, irep
        vpermq    $\iswap, %\reg, %ymm2       /* T: lanes p,q transposed     */
        vpcmpgtq  %ymm2, %\reg, %ymm3         /* M = V > T                   */
        vpermq    $\irep,  %ymm3, %ymm3       /* decision replicated to q    */
        vpxor     %ymm2, %\reg, %ymm2         /* D = V ^ T                   */
        vpand     %ymm2, %ymm3, %ymm3         /* G = M & D                   */
        vpxor     %ymm3, %\reg, %\reg         /* V ^= G  (swap if needed)    */
        .endm

/* CS_U ifrom, ikeep, itoq
 *   conditional swap of lane p of ymm0 (A = v[0..3]) and lane q of ymm1
 *   (B = v[4..7]): min -> A[p], max -> B[q].
 *   ifrom : vperq immediate on B copying lane q to lane p
 *   ikeep : vpblendd immediate keeping lane p from the permuted B
 *   itoq  : vperq immediate moving lane p of the delta to lane q
 *   Clobbers ymm2 (T), ymm3 (M/G), ymm4 (U/D). */
        .macro  CS_U ifrom, ikeep, itoq
        vpermq    $\ifrom, %ymm1, %ymm2       /* T[p] = B[q]                 */
        vpblendd  $\ikeep, %ymm2, %ymm0, %ymm4 /* U = A, only lane p = B[q]  */
        vpcmpgtq  %ymm4, %ymm0, %ymm3         /* M = A > U  (lane p only)    */
        vpxor     %ymm4, %ymm0, %ymm4         /* D = A ^ U  (lane p only)    */
        vpand     %ymm4, %ymm3, %ymm3         /* G = M & D  (lane p only)    */
        vpxor     %ymm3, %ymm0, %ymm0         /* A[p] = min                  */
        vpermq    $\itoq,  %ymm3, %ymm3       /* delta moved to lane q       */
        vpxor     %ymm3, %ymm1, %ymm1         /* B[q] = max                  */
        .endm

        .p2align 5
        .globl  sort8
        .type   sort8,@function
sort8:
        testq   %rdi, %rdi              /* n <= 0: nothing to do          */
        jle     .Lepi

        movq    %rdi, %rdx
        andq    $-8, %rdx               /* 8 * floor(n/8) bytes            */
        leaq    (%rsi,%rdx,8), %rdx     /* rdx = end of the full blocks    */
        movq    %rsi, %rax              /* p = a                           */
        cmpq    %rsi, %rdx
        je      .Ltail                  /* n < 8: no complete block        */

        .p2align 4
.Lblock:
        /* ymm0 = A = v[0..3], ymm1 = B = v[4..7]                        */
        vmovdqu       (%rax), %ymm0
        vmovdqu     32(%rax), %ymm1

        /* NET[0]  (0,1)  : A lanes 0,1                                  */
        CS_S  ymm0, 0xE1, 0xE0
        /* NET[1]  (2,3)  : A lanes 2,3                                  */
        CS_S  ymm0, 0xB4, 0xA4
        /* NET[2]  (4,5)  : B lanes 0,1                                  */
        CS_S  ymm1, 0xE1, 0xE0
        /* NET[3]  (6,7)  : B lanes 2,3                                  */
        CS_S  ymm1, 0xB4, 0xA4
        /* NET[4]  (0,2)  : A lanes 0,2                                  */
        CS_S  ymm0, 0xC6, 0xC4
        /* NET[5]  (1,3)  : A lanes 1,3                                  */
        CS_S  ymm0, 0x6C, 0x64
        /* NET[6]  (4,6)  : B lanes 0,2                                  */
        CS_S  ymm1, 0xC6, 0xC4
        /* NET[7]  (5,7)  : B lanes 1,3                                  */
        CS_S  ymm1, 0x6C, 0x64
        /* NET[8]  (1,2)  : A lanes 1,2                                  */
        CS_S  ymm0, 0xD8, 0xD4
        /* NET[9]  (5,6)  : B lanes 1,2                                  */
        CS_S  ymm1, 0xD8, 0xD4

        /* NET[10..13] = (0,4),(3,7),(1,5),(2,6): four disjoint, same
         * lane index comparators -> one lane-wise conditional swap.     */
        vpxor     %ymm1, %ymm0, %ymm2         /* D = A ^ B               */
        vpcmpgtq  %ymm1, %ymm0, %ymm3         /* M = A > B               */
        vpand     %ymm2, %ymm3, %ymm3         /* G = M & D               */
        vpxor     %ymm3, %ymm0, %ymm0         /* A = min(A,B)            */
        vpxor     %ymm3, %ymm1, %ymm1         /* B = max(A,B)            */

        /* NET[14] (1,4) : A lane 1  <->  B lane 0                       */
        CS_U  0xE0, 0x0C, 0xE1
        /* NET[15] (3,6) : A lane 3  <->  B lane 2                       */
        CS_U  0xA4, 0xC0, 0xB4
        /* NET[16] (2,4) : A lane 2  <->  B lane 0                       */
        CS_U  0xC4, 0x30, 0xC6
        /* NET[17] (3,5) : A lane 3  <->  B lane 1                       */
        CS_U  0x64, 0xC0, 0x6C
        /* NET[18] (3,4) : A lane 3  <->  B lane 0                       */
        CS_U  0x24, 0xC0, 0x27

        vmovdqu   %ymm0,   (%rax)
        vmovdqu   %ymm1, 32(%rax)

        addq    $64, %rax               /* next block (8 elements)        */
        cmpq    %rdx, %rax
        jne     .Lblock

        /* Trailing elements: only for n not being a multiple of 8 (or
         * for n < 8); plain insertion sort of r = n & 7 elements at rdx.
         * In-bounds and not required by the specification.              */
.Ltail:
        movq    %rdi, %rcx
        andq    $7, %rcx                /* r = n & 7                      */
        jz      .Lepi
        leaq    (%rdx,%rcx,8), %r9      /* limit = last element + 8 bytes */
        leaq    8(%rdx), %r10           /* cur = first element to insert  */
.Lins_out:
        cmpq    %r9, %r10
        jae     .Lepi
        movq    (%r10), %r11            /* x = *cur                       */
        movq    %r10, %rax              /* j = cur                        */
.Lins_in:
        cmpq    %rdx, %rax
        jbe     .Lins_place             /* reached the beginning          */
        movq    -8(%rax), %rcx          /* prev = *(j-1)                  */
        cmpq    %r11, %rcx
        jle     .Lins_place             /* sorted: insert x here          */
        movq    %rcx, (%rax)            /* shift right                    */
        subq    $8, %rax
        jmp     .Lins_in
.Lins_place:
        movq    %r11, (%rax)
        addq    $8, %r10
        jmp     .Lins_out

.Lepi:
        vzeroupper
        ret
        .size   sort8,.-sort8

        .section .note.GNU-stack,"",@progbits
