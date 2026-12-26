/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 arguments:
 *      n    -> rdi            A   -> rsi        tmp -> rcx
 *      alpha-> xmm0           B   -> rdx        x   -> r8
 *      beta -> xmm1           ...               y   -> r9
 *
 * A and B are n x n, row major; tmp, x, y have n elements.
 * y is output only (its old contents are never loaded); tmp is only stored.
 *
 * Row i is processed with one fused inner pass over j, in three phases:
 *   phase 1 : 16 doubles / step (4 AVX chunks x 4 doubles), 8 accumulators
 *   phase 2 :  4 doubles / step (leftovers that are a multiple of 4)
 *   phase 3 :  1 double  / step (n mod 4 scalar tail)
 * All loads are unaligned (vmovupd) and no vector load ever runs past the
 * last element of a row, so the implementation is exact and memory safe for
 * every n >= 1.
 *
 * Temporary byte offsets (computed once, they never change):
 *      L   = 8*n                      (bytes per row; phase-3 bound)
 *      L16 = 128*floor(n/16)  = L & -128
 *      L4  =  32*floor(n/4)   = L &  -32
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %r12

        /* n <= 0 : nothing to do (spec guarantees n >= 1) */
        testq   %rdi, %rdi
        jle     .Lexit

        /* keep alpha / beta alive for the whole function */
        vmovapd %xmm0, %xmm12                    /* alpha */
        vmovapd %xmm1, %xmm13                    /* beta  */

        /* per-row byte stride and the two phase bounds */
        leaq    (,%rdi,8), %r12                  /* L   = 8*n              */
        movq    %r12, %r10
        andq    $-128, %r10                      /* L16 = 128*floor(n/16)  */
        movq    %r12, %r11
        andq    $-32, %r11                       /* L4  =  32*floor(n/4)   */

        /* rdi = rows left, rsi = &A[i][0], rdx = &B[i][0],
           rcx = &tmp[i], r9 = &y[i], r8 = &x[0], rax = 8*j   */

        .p2align 4
.Lrow:
        /* zero the ten accumulators for this row */
        vxorpd  %ymm0,  %ymm0,  %ymm0            /* accA0 */
        vxorpd  %ymm1,  %ymm1,  %ymm1            /* accA1 */
        vxorpd  %ymm2,  %ymm2,  %ymm2            /* accA2 */
        vxorpd  %ymm3,  %ymm3,  %ymm3            /* accA3 */
        vxorpd  %ymm4,  %ymm4,  %ymm4            /* accB0 */
        vxorpd  %ymm5,  %ymm5,  %ymm5            /* accB1 */
        vxorpd  %ymm6,  %ymm6,  %ymm6            /* accB2 */
        vxorpd  %ymm7,  %ymm7,  %ymm7            /* accB3 */
        vxorpd  %ymm14, %ymm14, %ymm14           /* accA4 (phase 2) */
        vxorpd  %ymm15, %ymm15, %ymm15           /* accB4 (phase 2) */
        xorl    %eax, %eax                       /* byte offset d = 0 */

        /* ---------------- phase 1 : 16 doubles per iteration -------- */
        .p2align 4
.Lp1:
        cmpq    %r10, %rax
        jae     .Lp2

        /* chunk 0 : elements j+0 .. j+3 */
        vmovupd (%r8,%rax,1),  %ymm8             /* x        */
        vmovupd (%rsi,%rax,1), %ymm9             /* A row    */
        vmulpd  %ymm8, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vmovupd (%rdx,%rax,1), %ymm10            /* B row    */
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4

        /* chunk 1 : elements j+4 .. j+7 */
        vmovupd 32(%r8,%rax,1),  %ymm8
        vmovupd 32(%rsi,%rax,1), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vmovupd 32(%rdx,%rax,1), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5

        /* chunk 2 : elements j+8 .. j+11 */
        vmovupd 64(%r8,%rax,1),  %ymm8
        vmovupd 64(%rsi,%rax,1), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmovupd 64(%rdx,%rax,1), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6

        /* chunk 3 : elements j+12 .. j+15 */
        vmovupd 96(%r8,%rax,1),  %ymm8
        vmovupd 96(%rsi,%rax,1), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd 96(%rdx,%rax,1), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7

        addq    $128, %rax
        jmp     .Lp1

        /* ---------------- phase 2 : 4 doubles per iteration ---------- */
        .p2align 4
.Lp2:
        cmpq    %r11, %rax
        jae     .Lred

        vmovupd (%r8,%rax,1),  %ymm8
        vmovupd (%rsi,%rax,1), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm14, %ymm14
        vmovupd (%rdx,%rax,1), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm15, %ymm15

        addq    $32, %rax
        jmp     .Lp2

        /* ---------------- horizontal reduction ---------------------- */
        .p2align 4
.Lred:
        /* t = sum of A*x products (phase 1 + phase 2), ends in xmm8 */
        vaddpd  %ymm1, %ymm0, %ymm0               /* accA0+accA1 */
        vaddpd  %ymm3, %ymm2, %ymm2               /* accA2+accA3 */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm14, %ymm0, %ymm0              /* + phase 2   */
        vextractf128 $1, %ymm0, %xmm10
        vaddpd  %xmm10, %xmm0, %xmm0              /* 4 -> 2      */
        vpermilpd $1, %xmm0, %xmm10               /* swap halves */
        vaddsd  %xmm10, %xmm0, %xmm8              /* 2 -> 1      */

        /* u = sum of B*x products (phase 1 + phase 2), ends in xmm9 */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm15, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm11
        vaddpd  %xmm11, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm11
        vaddsd  %xmm11, %xmm4, %xmm9

        /* ---------------- phase 3 : scalar tail, n mod 4 elems ------ */
        .p2align 4
.Lp3:
        cmpq    %r12, %rax
        jae     .Lrowend

        vmovsd  (%rsi,%rax,1), %xmm10             /* A[i][j] */
        vmulsd  (%r8,%rax,1), %xmm10, %xmm10      /* * x[j]  */
        vaddsd  %xmm10, %xmm8, %xmm8
        vmovsd  (%rdx,%rax,1), %xmm11             /* B[i][j] */
        vmulsd  (%r8,%rax,1), %xmm11, %xmm11      /* * x[j]  */
        vaddsd  %xmm11, %xmm9, %xmm9

        addq    $8, %rax
        jmp     .Lp3

        /* ---------------- finalize row i ---------------------------- */
        .p2align 4
.Lrowend:
        vmovsd  %xmm8, (%rcx)                     /* tmp[i] = t        */
        vmulsd  %xmm12, %xmm8, %xmm10             /* alpha * t         */
        vmulsd  %xmm13, %xmm9, %xmm11             /* beta  * u         */
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  %xmm10, (%r9)                     /* y[i] = ...        */

        addq    %r12, %rsi                        /* next row of A     */
        addq    %r12, %rdx                        /* next row of B     */
        addq    $8, %rcx                          /* &tmp[i+1]         */
        addq    $8, %r9                           /* &y[i+1]           */
        decq    %rdi
        jnz     .Lrow

.Lexit:
        vzeroupper
        popq    %r12
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
