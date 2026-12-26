/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  C : n x n (row major),  A : n x m (row major),  C and A must not overlap.
 *
 *      for (i = 0; i < n; i++) {
 *          for (j = 0;      j <= i; j++) C[i*n + j] *= beta;
 *          for (k = 0; k < m; k++)
 *              for (j = 0;  j <= i; j++)
 *                  C[i*n + j] += alpha * A[i*m + k] * A[j*m + k];
 *      }
 *
 *  Only the lower triangle (j <= i) of C is touched; the upper triangle is
 *  never read or written.  The per-element arithmetic order is identical to
 *  the code above (no fused multiply/add is used):
 *      t = alpha * A[i][k]      (rounded)
 *      C[i][j] += t * A[j][k]   (rounded multiplication, then addition)
 *
 *  System V AMD64 ABI:
 *      rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 *  Note: no floating-point instruction below has a bare memory operand as one
 *  of several operands (memory is first loaded into a register with an
 *  explicit-sized load), so the assembler can always determine operand sizes.
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* -------- constants and strides ------------------------------ */
        leaq    (,%rsi,8), %r12                 /* r12 = sA = 8*m        */
        leaq    (,%rdi,8), %r13                 /* r13 = sC = 8*n        */
        movq    %rcx, %rbx                      /* rbx = A               */
        movq    %rdi, %r15                      /* r15 = rows remaining  */
        movq    %rsi, %r14                      /* r14 = m               */

        vmovddup %xmm0, %xmm0                   /* [alpha, alpha]        */
        vinsertf128 $1, %xmm0, %ymm0, %ymm15    /* ymm15 = alpha x 4     */
        vmovddup %xmm1, %xmm1                   /* [beta, beta]          */
        vinsertf128 $1, %xmm1, %ymm1, %ymm14    /* ymm14 = beta x 4      */
        vmovapd  %xmm1, %xmm13                  /* xmm13 = beta (scalar) */

        testq   %r15, %r15
        jle     .Lreturn

        movq    %rdx, %r10                      /* r10 = &C[i][0]        */
        movq    %rbx, %r11                      /* r11 = &A[i][0]        */
        movl    $1, %eax                        /* rax = i+1 (row length)*/

        /* ======================= row loop (i) ========================= */
.Lrow:

        /* ---- C[i][0 .. i] *= beta -------------------------------- */
        movq    %r10, %r8                       /* row walker            */
        movq    %rax, %rdi                      /* remaining elements    */
        cmpq    $4, %rdi
        jl      .Lscale_tail
.Lscale_4:
        vmovupd (%r8), %ymm2
        vmulpd  %ymm14, %ymm2, %ymm2
        vmovupd %ymm2, (%r8)
        addq    $32, %r8
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lscale_4
.Lscale_tail:
        testq   %rdi, %rdi
        jle     .Lscale_done
.Lscale_1:
        vmovsd  (%r8), %xmm2
        vmulsd  %xmm13, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8)
        addq    $8, %r8
        decq    %rdi
        jg      .Lscale_1
.Lscale_done:

        /* ---- for k = 0 .. m-1:  C[i][0..i] += t * A[0..i][k] ----- */
        xorl    %ecx, %ecx                      /* k = 0                 */
.Lkloop:
        /* t = alpha * A[i][k], broadcast over the vector             */
        vbroadcastsd (%r11, %rcx, 8), %ymm2     /* A[i][k] x 4           */
        vmulpd  %ymm15, %ymm2, %ymm2            /* t x 4                 */

        movq    %r10, %r9                       /* &C[i][0]              */
        leaq    (%rbx, %rcx, 8), %r8            /* &A[0][k]              */
        movq    %rax, %rdi                      /* length = i+1          */

        cmpq    $4, %rdi
        jl      .Lupd_tail
        /* 4 j's at a time: A[*][k] sits one matrix row (sA) apart    */
.Lupd_4:
        leaq    (%r8, %r12), %rdx               /* &A[j+1][k]            */
        vmovsd  (%r8), %xmm3                    /* A[j  ][k]             */
        vmovsd  (%r8, %r12), %xmm4              /* A[j+1][k]             */
        vmovsd  (%rdx, %r12), %xmm5             /* A[j+2][k]             */
        vmovsd  (%rdx, %r12, 2), %xmm6          /* A[j+3][k]             */
        vunpcklpd %xmm4, %xmm3, %xmm3           /* [a0, a1]              */
        vunpcklpd %xmm6, %xmm5, %xmm5           /* [a2, a3]              */
        vinsertf128 $1, %xmm5, %ymm3, %ymm3     /* [a0..a3]              */
        vmulpd  %ymm2, %ymm3, %ymm3             /* t * A[j..j+3][k]      */
        vmovupd (%r9), %ymm5                    /* C[i][j..j+3]          */
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm5, (%r9)
        addq    $32, %r9
        leaq    (%r8, %r12, 4), %r8             /* +4 rows               */
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lupd_4

.Lupd_tail:
        testq   %rdi, %rdi
        jle     .Lknext
.Lupd_1:
        vmovsd  (%r8), %xmm3                    /* A[j][k]               */
        vmulsd  %xmm2, %xmm3, %xmm3             /* t * A[j][k]           */
        vmovsd  (%r9), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)
        addq    %r12, %r8
        addq    $8, %r9
        decq    %rdi
        jg      .Lupd_1

.Lknext:
        incq    %rcx
        cmpq    %r14, %rcx
        jl      .Lkloop

        /* ---- next row -------------------------------------------- */
        addq    %r13, %r10                      /* C row                 */
        addq    %r12, %r11                      /* A row                 */
        incq    %rax                            /* i+1 -> i+2            */
        decq    %r15
        jg      .Lrow

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
