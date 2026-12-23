/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C is an n x n matrix, A an n x m matrix, both row-major.
 *
 *   for j <= i :  C[i][j] = beta * C[i][j] + alpha * sum_{k<m} A[i][k] * A[j][k]
 *   for j >  i :  C[i][j] left untouched
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Registers during the loops:
 *   rdi = n                rsx = m
 *   rbx = m & -4           (vector part length, callee saved)
 *   rcx = &A[0][0]         r8  = &A[i][0]
 *   r9  = &C[i][0]         r10 = &A[j][0]
 *   r11 = j                rdx = i
 *   rax = k                r12 = bound of the 16-element loop (callee saved)
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12

        movq    %rsi, %rbx
        andq    $-4, %rbx              /* rbx = m & -4                        */

        movq    %rdx, %r9              /* r9 = pointer to current row of C    */
        xorl    %edx, %edx             /* i = 0                               */
        movq    %rcx, %r8              /* r8 = pointer to A row i             */

.Lrow:                                 /* for i = 0 .. n-1                    */
        movq    %rcx, %r10             /* r10 = pointer to A row j (j = 0)    */
        xorl    %r11d, %r11d           /* j = 0                               */

.Lcol:                                 /* for j = 0 .. i                      */

        /* ---------- d = A[i] . A[j] over k = 0 .. m-1 ---------- */
        xorl    %eax, %eax             /* k = 0                               */
        cmpq    $4, %rbx
        jb      .Lscalar_only          /* m < 4 : no vector work              */

        vxorpd  %ymm2, %ymm2, %ymm2    /* four accumulators                   */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5

        leaq    -16(%rbx), %r12        /* r12 = rbx - 16                      */
        cmpq    %r12, %rax
        jg      .Lvec4                 /* rbx < 16 : check uses signed compare */

.Lvec16:                               /* 16 elements per turn                */
        vmovupd (%r8,%rax,8),   %ymm6
        vmovupd (%r10,%rax,8),  %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 32(%r8,%rax,8),  %ymm6
        vmovupd 32(%r10,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        vmovupd 64(%r8,%rax,8),  %ymm6
        vmovupd 64(%r10,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        vmovupd 96(%r8,%rax,8),  %ymm6
        vmovupd 96(%r10,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5

        addq    $16, %rax
        cmpq    %r12, %rax
        jle     .Lvec16

.Lvec4:                                /* remaining vector elements, 4 a turn */
        cmpq    %rbx, %rax
        jae     .Lsum
        vmovupd (%r8,%rax,8),  %ymm6
        vmovupd (%r10,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lvec4

.Lsum:                                 /* horizontal sum of the accumulators  */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2    /* xmm2 = vector part of the dot product */
        jmp     .Ltail_check

.Lscalar_only:
        vxorpd  %xmm2, %xmm2, %xmm2

.Ltail_check:
        cmpq    %rsi, %rax
        jge     .Lstore

.Ltail:                                /* scalar tail, k = rax .. m-1         */
        vmovsd  (%r8,%rax,8),  %xmm6
        vmulsd  (%r10,%rax,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Ltail

.Lstore:
        /* C[i][j] = beta * C[i][j] + alpha * d                              */
        vmulsd  %xmm0, %xmm2, %xmm2            /* alpha * d                  */
        vmulsd  (%r9,%r11,8), %xmm1, %xmm6     /* beta  * C[i][j]            */
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9,%r11,8)

        /* next j */
        leaq    (%r10,%rsi,8), %r10            /* advance to A row j+1       */
        incq    %r11
        cmpq    %rdx, %r11
        jbe     .Lcol                          /* j <= i                     */

        /* next i */
        leaq    (%r9,%rdi,8), %r9              /* next row of C              */
        leaq    (%r8,%rsi,8), %r8              /* next row of A              */
        incq    %rdx
        cmpq    %rdi, %rdx
        jb      .Lrow

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
