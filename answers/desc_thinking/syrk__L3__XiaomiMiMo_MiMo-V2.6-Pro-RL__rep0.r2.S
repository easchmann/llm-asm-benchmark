/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V AMD64: rdi = n, rsi = m,
 *                 xmm0 = alpha, xmm1 = beta,
 *                 rdx  = C,     rcx  = A
 *
 * C is n x n, A is n x m, both row major.
 *
 *   for (i = 0; i < n; ++i)
 *       for (j = 0; j <= i; ++j)
 *           C(i,j) = alpha * sum_k A(i,k)*A(j,k) + beta * C(i,j);
 *
 *   entries with j > i are left untouched.
 *
 * The inner sum is computed with 256-bit AVX loads (4 doubles at a time,
 * two independent accumulators) plus a scalar remainder.
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r8               /* r8  = n                      */
        movq    %rsi, %r9               /* r9  = m                      */
        movq    %rdx, %r10              /* r10 = C                      */
        movq    %rcx, %r11              /* r11 = A                      */
        vmovapd %xmm0, %xmm6            /* xmm6 = alpha                 */
        vmovapd %xmm1, %xmm7            /* xmm7 = beta                  */

        movq    %r9, %r12
        shlq    $3, %r12                /* r12 = 8*m = A row stride     */
        movq    %r8, %rbp
        shlq    $3, %rbp                /* rbp = 8*n = C row stride     */

        xorq    %rbx, %rbx              /* rbx = i = 0                  */
        movq    %r11, %r14              /* r14 = &A(i,0)                */
        movq    %r10, %r15              /* r15 = &C(i,0)                */

.Lrow:
        movq    %r11, %rcx              /* rcx = &A(j,0) with j = 0     */
        xorq    %r13, %r13              /* r13 = j                      */
        leaq    1(%rbx), %rdx           /* rdx = i+1 columns per row    */

.Lcol:
        /* ---------- dot = sum_{k} A(i,k) * A(j,k) ---------- */
        movq    %r14, %rsi              /* rsi = cursor on row i        */
        movq    %rcx, %rdi              /* rdi = cursor on row j        */
        movq    %r9, %rax               /* rax = m                      */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar remainder accumulator */

        cmpq    $8, %rax
        jb      .Ldot4
.Ldot8:
        vmovupd (%rsi), %ymm2
        vmovupd (%rdi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm2
        vmovupd 32(%rdi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Ldot8

.Ldot4:
        cmpq    $4, %rax
        jb      .Ldotsc
        vmovupd (%rsi), %ymm2
        vmovupd (%rdi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax

.Ldotsc:
        testq   %rax, %rax
        jz      .Ldotend
.Ldot1:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdi), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jne     .Ldot1

.Ldotend:
        /* horizontal reduction of the vector accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0     /* xmm0 = dot                   */

        /* ---------- C(i,j) = alpha*dot + beta*C(i,j) ---------- */
        vmulsd  %xmm6, %xmm0, %xmm0     /* alpha*dot                    */
        vmovsd  (%r15,%r13,8), %xmm2    /* load C(i,j)                  */
        vmulsd  %xmm7, %xmm2, %xmm2     /* beta*C(i,j)                  */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%r13,8)    /* store C(i,j)                 */

        addq    %r12, %rcx              /* advance to row j+1 of A      */
        incq    %r13
        decq    %rdx
        jne     .Lcol

        incq    %rbx
        addq    %r12, %r14              /* advance to row i+1 of A      */
        addq    %rbp, %r15              /* advance to row i+1 of C      */
        cmpq    %r8, %rbx
        jl      .Lrow

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
