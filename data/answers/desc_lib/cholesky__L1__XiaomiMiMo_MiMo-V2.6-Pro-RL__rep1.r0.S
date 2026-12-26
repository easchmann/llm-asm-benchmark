        .file   "cholesky.S"

/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation of the symmetric positive definite matrix
 * A stored row-major (element (i,j) is A[i*n+j]):
 *
 *   for (j = 0; j < n; ++j) {
 *       d = A[j*n+j] - sum_{k<j} A[j*n+k]*A[j*n+k];
 *       if (!(d > 0)) return j + 1;
 *       A[j*n+j] = sqrt(d);
 *       for (i = j + 1; i < n; ++i)
 *           A[i*n+j] = (A[i*n+j] - sum_{k<j} A[i*n+k]*A[j*n+k]) / A[j*n+j];
 *   }
 *   return 0;
 *
 * Only the diagonal and the strictly lower triangle are read or written.
 *
 * System V AMD64 ABI:  n in %rdi, A in %rsi, result in %rax.
 * SIMD used: AVX (256-bit packed double) and AVX2 instructions only,
 * no AVX-512, no calls to other functions.
 */

        .text

/*
 * DOTSUM a, b
 *
 *     %xmm0 = sum_{k = 0}^{%rbx - 1} a[k] * b[k]
 *
 * %rbx holds the length of the partial row (>= 0).
 * Clobbers %rcx, %rdx, %r10 and %ymm0 - %ymm5.
 */
        .macro  DOTSUM a, b
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rbx, %rcx              /* #elements in the wide loop       */
        andq    $-16, %rcx
        leaq    0(,%rcx,8), %r10        /* its end as a byte offset         */
        xorl    %edx, %edx

        testq   %r10, %r10
        jz      2f
1:                                      /* 16 elements per iteration        */
        vmovupd 0(\a, %rdx), %ymm4
        vmovupd 0(\b, %rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(\a, %rdx), %ymm4
        vmovupd 32(\b, %rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(\a, %rdx), %ymm4
        vmovupd 64(\b, %rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(\a, %rdx), %ymm4
        vmovupd 96(\b, %rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rdx
        cmpq    %r10, %rdx
        jb      1b
2:                                      /* 4 elements per iteration         */
        movq    %rbx, %rdx
        andq    $-4, %rdx
3:
        cmpq    %rcx, %rdx
        jle     4f
        vmovupd 0(\a, %rcx,8), %ymm4
        vmovupd 0(\b, %rcx,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $4, %rcx
        jmp     3b
4:                                      /* horizontal reduction             */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        cmpq    %rcx, %rbx              /* scalar tail (< 4 elements)       */
        jle     6f
5:
        vmovsd  0(\a, %rcx,8), %xmm4
        vmulsd  0(\b, %rcx,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $1, %rcx
        cmpq    %rbx, %rcx
        jl      5b
6:
        .endm

        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lret0

        movq    %rsi, %r12              /* r12 = A                          */
        movq    %rdi, %r13              /* r13 = n                          */
        leaq    0(,%rdi,8), %r14        /* r14 = row length in bytes        */
        xorl    %ebx, %ebx              /* rbx = j                          */
        movq    %r12, %r15              /* r15 = pointer to row j           */

.Lj_loop:
        cmpq    %r13, %rbx
        jge     .Lret0

        /* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ----------------------- */
        DOTSUM  %r15, %r15

        leaq    0(,%rbx,8), %r11        /* byte offset of the diagonal     */
        vmovsd  0(%r15,%r11), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1     /* d                               */
        vxorpd  %xmm2, %xmm2, %xmm2
        vucomisd %xmm2, %xmm1           /* compare d with 0                */
        jbe     .Lfail                  /* d <= 0 or d is NaN              */

        vsqrtsd %xmm1, %xmm1, %xmm7
        vmovsd  %xmm7, 0(%r15,%r11)     /* A[j][j] = sqrt(d)               */

        /* ---- rows i = j+1 .. n-1 ------------------------------------- */
        movq    %r13, %r9
        subq    %rbx, %r9
        subq    $1, %r9                 /* r9 = n - j - 1                  */
        jle     .Lnext

        leaq    (%r15,%r14), %r8        /* r8 = pointer to row i           */
.Li_loop:
        DOTSUM  %r8, %r15
        vmovsd  0(%r8,%r11), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1     /* A[i][j] - sum_{k<j} A[i][k]*A[j][k] */
        vdivsd  %xmm7, %xmm1, %xmm1     /* / A[j][j]                       */
        vmovsd  %xmm1, 0(%r8,%r11)      /* A[i][j] = ...                   */
        addq    %r14, %r8
        decq    %r9
        jnz     .Li_loop

.Lnext:
        addq    $1, %rbx
        addq    %r14, %r15
        jmp     .Lj_loop

.Lfail:
        leaq    1(%rbx), %rax
        jmp     .Lexit

.Lret0:
        xorl    %eax, %eax

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
