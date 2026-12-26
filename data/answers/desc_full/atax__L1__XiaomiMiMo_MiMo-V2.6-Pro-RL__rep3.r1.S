/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64 ABI:
 *   m   : %rdi      n  : %rsi      A   : %rdx
 *   x   : %rcx      y  : %r8       tmp : %r9
 *
 * Register conventions inside the loops (no callee-saved register is
 * touched, no stack frame, no calls):
 *   %rdi : remaining row count
 *   %rsi : n  (constant)
 *   %rdx : current row of A, advanced by n doubles per row
 *   %rcx : x  (constant)
 *   %r8  : y  (constant base pointer - never advanced)
 *   %r9  : pointer to the current tmp[i], advanced 1 double per row
 *   %rax : inner loop counter
 *   %r10,%r11 : element pointers (resets at the start of each inner loop)
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:

/* --------------------------------------------------------------------
 * 1) y[0 .. n-1] = 0
 * -------------------------------------------------------------------- */
        movq    %rsi, %rax              /* rax = n                        */
        movq    %r8,  %r10              /* r10 = y                        */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0.0                     */

        cmpq    $4, %rax
        jb      .Lzero2
.Lzero4:                                /* 4 doubles per iteration        */
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero4
.Lzero2:
        cmpq    $2, %rax
        jb      .Lzero1
        vmovupd %xmm0, (%r10)           /* 2 more doubles                 */
        addq    $16, %r10
        subq    $2, %rax
.Lzero1:
        testq   %rax, %rax
        jz      .Lzero_done
        vmovsd  %xmm0, (%r10)           /* last double                    */
.Lzero_done:

/* --------------------------------------------------------------------
 * 2) for each row i of A
 * -------------------------------------------------------------------- */
        .p2align 4
.Lrow:

/* ---- (a) tmp[i] = sum_j A[i][j] * x[j] ---- */

        vpxor   %ymm0, %ymm0, %ymm0     /* accumulator 0                  */
        vpxor   %ymm1, %ymm1, %ymm1     /* accumulator 1                  */
        movq    %rsi, %rax              /* rax = n                        */
        movq    %rdx, %r11              /* pA  = current row of A         */
        movq    %rcx, %r10              /* px  = x                        */

        cmpq    $8, %rax
        jb      .Ldot4
        .p2align 4
.Ldot8:                                 /* 8 doubles per iteration        */
        vmovupd (%r11),   %ymm2
        vmovupd 32(%r11), %ymm3
        vmovupd (%r10),   %ymm4
        vmovupd 32(%r10), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r11
        addq    $64, %r10
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Ldot8

.Ldot4:                                 /* one 4-wide block if enough     */
        cmpq    $4, %rax
        jb      .Ldot_reduce
        vmovupd (%r11), %ymm2
        vmovupd (%r10), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rax

.Ldot_reduce:                           /* horizontal sum of the vectors  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits           */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [p , q]                        */
        vpermilpd $1, %xmm0, %xmm1      /* xmm1[0] = q                    */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = p + q                */

        testq   %rax, %rax
        jz      .Ldot_done
.Ldot_sloop:                            /* up to 3 remaining elements     */
        vmovsd  (%r11), %xmm1
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    $8, %r10
        subq    $1, %rax
        jnz     .Ldot_sloop
.Ldot_done:
        vmovsd  %xmm0, (%r9)            /* tmp[i] = sum                   */

/* ---- (b) y[j] += A[i][j] * tmp[i]  (each j independent) ---- */

        vbroadcastsd (%r9), %ymm2       /* ymm2 = [t,t,t,t]               */
        movq    %rsi, %rax              /* rax = n                        */
        movq    %rdx, %r11              /* pA  = current row of A         */
        movq    %r8,  %r10              /* py  = y  (fresh every row!)    */

        cmpq    $4, %rax
        jb      .Laxpy2
        .p2align 4
.Laxpy4:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1     /* A * t                          */
        vaddpd  %ymm1, %ymm0, %ymm0     /* + y                            */
        vmovupd %ymm0, (%r10)
        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Laxpy4

.Laxpy2:
        cmpq    $2, %rax
        jb      .Laxpy_s
        vmovupd (%r10), %xmm0           /* low half of ymm2 = [t,t]       */
        vmovupd (%r11), %xmm1
        vmulpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%r10)
        addq    $16, %r11
        addq    $16, %r10
        subq    $2, %rax

.Laxpy_s:
        testq   %rax, %rax
        jz      .Laxpy_done
.Laxpy_sloop:
        vmovsd  (%r10), %xmm0
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r11
        addq    $8, %r10
        subq    $1, %rax
        jnz     .Laxpy_sloop
.Laxpy_done:

/* ---- next row: only A and tmp move; x and y are fixed ---- */
        leaq    (%rdx,%rsi,8), %rdx     /* A   += n doubles               */
        addq    $8, %r9                 /* tmp += 1 double                */
        subq    $1, %rdi                /* --m                            */
        jnz     .Lrow

        vzeroupper
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
