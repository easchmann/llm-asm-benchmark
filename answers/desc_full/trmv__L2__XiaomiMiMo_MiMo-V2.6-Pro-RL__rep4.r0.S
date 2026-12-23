/*
 * trmv -- y = L * x, where L is an n x n lower triangular matrix stored
 *         row-major (element (i,j) lives at index i*n + j, and only the
 *         entries with j <= i are referenced).
 *
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * System V AMD64 ABI:  rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses AVX only (no AVX-512), never calls another routine, never touches
 * memory outside the L, x and y arrays.
 *
 * Algorithm, per row i (row length r9 = i+1):
 *      y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 * The row is split into a multiple of 16 leading elements that are summed
 * with 4 x vmulpd/vaddpd accumulators (16 partial sums) and a tail of at
 * most 15 elements summed in scalar code; the partial sums are combined and
 * the final result is stored to y[i].
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .align  16
trmv:
        movq    %rdi, %r8               /* r8 = n                                */
        shlq    $3, %r8                 /* r8 = n*8 : byte stride between rows   */
        leaq    (%rcx,%r8), %rdi        /* rdi = one past the last element of y  */
        movq    $1, %r9                 /* r9 = i+1 : #elements of current row   */

.Lrow_loop:
        cmpq    %rdi, %rcx              /* all rows done?                        */
        jae     .Lexit

        /* ---- accumulators for the current row ------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator              */

        movq    %rsi, %r10              /* r10 = walking pointer through L row   */
        movq    %rdx, %r11              /* r11 = walking pointer through x       */

        movq    %r9, %rax
        andq    $-16, %rax              /* #elements handled by the AVX loop     */
        leaq    (%rsi,%rax,8), %rax     /* rax = end of the AVX part (in L)      */
        cmpq    %rax, %r10
        jae     .Lavx_done

        .align  16
.Lavx_loop:
        vmovupd (%r10),     %ymm4       /* 16 products per iteration             */
        vmovupd 32(%r10),   %ymm5
        vmovupd 64(%r10),   %ymm6
        vmovupd 96(%r10),   %ymm7
        vmulpd  (%r11),     %ymm4, %ymm4
        vmulpd  32(%r11),   %ymm5, %ymm5
        vmulpd  64(%r11),   %ymm6, %ymm6
        vmulpd  96(%r11),   %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        cmpq    %rax, %r10
        jb      .Lavx_loop

.Lavx_done:
        /* ---- scalar tail: r9 & 15 remaining elements ------------------ */
        leaq    (%rsi,%r9,8), %rax      /* rax = end of the row (in L)           */
.Ltail_loop:
        cmpq    %rax, %r10
        jae     .Ltail_done
        vmovsd  (%r10), %xmm4
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Ltail_loop

.Ltail_done:
        /* ---- combine the partial sums --------------------------------- */
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0   /* 4 partial sums in lanes     */
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0   /* 2 partial sums              */
        vpermilpd       $1, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0   /* one partial sum             */
        vaddsd          %xmm8, %xmm0, %xmm0   /* plus the scalar tail        */
        vmovsd          %xmm0, (%rcx)         /* y[i] = sum                  */

        /* ---- next row ------------------------------------------------- */
        addq    %r8, %rsi               /* advance one full row in L            */
        addq    $8, %rcx                /* next y element                       */
        incq    %r9                     /* row length grows by one              */
        jmp     .Lrow_loop

.Lexit:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section        .note.GNU-stack,"",@progbits
