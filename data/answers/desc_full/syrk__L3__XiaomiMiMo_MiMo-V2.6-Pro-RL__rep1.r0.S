/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C(i,j) = alpha * sum_{k=0..m-1} A(i,k)*A(j,k) + beta * C(i,j),  j <= i
 * The upper triangle of C (j > i) is left untouched.
 *
 * System V AMD64 ABI:
 *   n -> rdi,  m -> rsi,  alpha -> xmm0 (scalar),  beta -> xmm1 (scalar)
 *   C -> rdx,  A -> rcx
 *
 * Register usage
 *   r12 = n                      r13 = m
 *   r14 = A base                 r15 = C base
 *   rbx = i  (outer)             rbp = &A[i][0]
 *   rax = &C[i][0]               r10 = &C[i][j]
 *   r11 = &A[j][0]               rcx = remaining j count (i+1 .. 1)
 *   mm xmm12 = alpha             xmm13 = beta
 *   kernel scratch: rsi, rdi, rdx  /  ymm2..ymm9, xmm10
 *
 * Only VEX-encoded instructions are used; ymm4-15 are unused as sources of
 * scalar data, and the routine ends with vzeroupper.
 */

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 5
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n                     */
    movq    %rsi, %r13              /* m                     */
    movq    %rcx, %r14              /* A                     */
    movq    %rdx, %r15              /* C                     */
    vmovsd  %xmm0, %xmm12           /* alpha                 */
    vmovsd  %xmm1, %xmm13           /* beta                  */

    testq   %r12, %r12              /* n <= 0 : nothing to do */
    jle     .Ldone

    xorl    %ebx, %ebx              /* i = 0                 */
    movq    %r14, %rbp              /* &A[i][0]  (stride 8*m) */
    movq    %r15, %rax              /* &C[i][0]  (stride 8*n) */

    .p2align 4
.Li_loop:
    movq    %rax, %r10              /* &C[i][0]              */
    movq    %r14, %r11              /* &A[0][0]              */
    leaq    1(%rbx), %rcx           /* j = 0 .. i            */

    .p2align 4
.Lj_loop:
    /* ---------------- dot = sum_k A[i][k]*A[j][k] ---------------- */
    movq    %rbp, %rsi              /* a = &A[i][0]          */
    movq    %r11, %rdi              /* b = &A[j][0]          */

    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %xmm10, %xmm10, %xmm10  /* scalar tail accumulator */

    movq    %r13, %rdx              /* remaining elements    */
    cmpq    $16, %rdx
    jb      .Lk_tail

    .p2align 5
.Lk_main:                           /* 16 doubles per pass   */
    vmovupd 0(%rsi),   %ymm2
    vmovupd 32(%rsi),  %ymm3
    vmovupd 64(%rsi),  %ymm4
    vmovupd 96(%rsi),  %ymm5
    vmulpd  0(%rdi),   %ymm2, %ymm2
    vmulpd  32(%rdi),  %ymm3, %ymm3
    vmulpd  64(%rdi),  %ymm4, %ymm4
    vmulpd  96(%rdi),  %ymm5, %ymm5
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm9, %ymm9
    addq    $128, %rsi
    addq    $128, %rdi
    subq    $16, %rdx
    cmpq    $16, %rdx
    jae     .Lk_main

.Lk_tail:
    testq   %rdx, %rdx
    jz      .Lk_sum
    cmpq    $4, %rdx
    jb      .Lk_scalar

.Lk_tail4:                          /* 4 doubles per pass    */
    vmovupd 0(%rsi), %ymm2
    vmulpd  0(%rdi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lk_tail4
    testq   %rdx, %rdx
    jz      .Lk_sum

.Lk_scalar:                         /* 1 double per pass     */
    vmovsd  0(%rsi), %xmm2
    vmulsd  0(%rdi), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm10, %xmm10
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .Lk_scalar

.Lk_sum:                            /* horizontal sum of 16 values */
    vaddpd      %ymm8, %ymm6, %ymm6
    vaddpd      %ymm9, %ymm7, %ymm7
    vaddpd      %ymm7, %ymm6, %ymm6        /* 4 partials z0..z3      */
    vextractf128 $1, %ymm6, %xmm7
    vaddpd      %xmm7, %xmm6, %xmm6        /* 2 partials             */
    vpermilpd   $1, %xmm6, %xmm7
    vaddpd      %xmm7, %xmm6, %xmm6        /* lane 0 = total         */
    vaddsd      %xmm10, %xmm6, %xmm6       /* + scalar tail          */

    /* ---------------- C[i][j] = alpha*dot + beta*C[i][j] ---------- */
    vmulsd  %xmm12, %xmm6, %xmm6           /* alpha * dot            */
    vmulsd  0(%r10), %xmm13, %xmm7         /* beta * C[i][j]         */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, 0(%r10)

    /* next (i,j) pair: next column of C, next row of A              */
    addq    $8, %r10
    leaq    (%r11,%r13,8), %r11            /* &A[j+1][0]             */
    decq    %rcx
    jnz     .Lj_loop

    /* next i: advance to the next rows                              */
    leaq    (%rbp,%r13,8), %rbp            /* &A[i+1][0]             */
    leaq    (%rax,%r12,8), %rax            /* &C[i+1][0]             */
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Li_loop

.Ldone:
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
