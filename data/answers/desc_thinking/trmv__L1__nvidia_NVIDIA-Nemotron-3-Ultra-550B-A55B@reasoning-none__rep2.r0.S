/*
 * x86-64 AT&T assembly implementation of trmv
 * Computes y[i] = sum_{j=0}^{i} L[i][j] * x[j] for i = 0..n-1
 * L is n x n lower triangular matrix stored row-major
 * System V AMD64 ABI calling convention
 * AVX2 implementation
 */

.text
.global trmv
.type trmv, @function
trmv:
    /* Prologue: save callee-saved registers we use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * %rdi = n (long)
     * %rsi = L (const double*)
     * %rdx = x (const double*)
     * %rcx = y (double*)
     */
    movq    %rdi, %r15        /* n */
    movq    %rsi, %r14        /* L */
    movq    %rdx, %r13        /* x */
    movq    %rcx, %r12        /* y */

    testq   %r15, %r15
    jle     .Ldone

    xorl    %eax, %eax        /* i = 0 */

.Louter_loop:
    /* Check if i >= n */
    cmpq    %r15, %rax
    jge     .Ldone

    /* Compute pointers for row i */
    /* L_row = L + i * n * 8 */
    movq    %rax, %rbp
    imulq   %r15, %rbp        /* i * n */
    leaq    (%r14,%rbp,8), %rbp  /* L_row */

    /* Initialize sum = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* j = 0 */
    xorl    %ebx, %ebx

.Linner_loop:
    /* Check if j > i (j <= i means continue while j <= i) */
    cmpq    %rax, %rbx
    jg      .Linner_done

    /* Remaining elements to process: i - j + 1 */
    movq    %rax, %rcx
    subq    %rbx, %rcx
    incq    %rcx              /* rcx = i - j + 1 */

    /* Vectorized loop: process 4 doubles at a time */
    cmpq    $4, %rcx
    jl      .Lscalar_loop

.Lvector_loop:
    /* Load 4 elements from L and x */
    vmovupd (%rbp,%rbx,8), %ymm4
    vmovupd (%r13,%rbx,8), %ymm5

    /* Multiply and accumulate */
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rbx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvector_loop

.Lscalar_loop:
    /* Process remaining 1-3 elements */
    testq   %rcx, %rcx
    jz      .Linner_done

    vmovsd  (%rbp,%rbx,8), %xmm4
    vmovsd  (%r13,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rbx
    decq    %rcx

    testq   %rcx, %rcx
    jz      .Linner_done

    vmovsd  (%rbp,%rbx,8), %xmm4
    vmovsd  (%r13,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rbx
    decq    %rcx

    testq   %rcx, %rcx
    jz      .Linner_done

    vmovsd  (%rbp,%rbx,8), %xmm4
    vmovsd  (%r13,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.Linner_done:
    /* Horizontal sum of %ymm0 (4 doubles) */
    vhaddpd %ymm0, %ymm0, %ymm0       /* [a0+a1, a2+a3, ...] */
    vhaddpd %ymm0, %ymm0, %ymm0       /* [a0+a1+a2+a3, ...] */
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1  /* swap 128-bit lanes */
    vaddsd  %xmm1, %xmm0, %xmm0       /* add high 64 bits to low 64 bits */

    /* Store result */
    vmovsd  %xmm0, (%r12,%rax,8)

    /* Next row */
    incq    %rax
    jmp     .Louter_loop

.Ldone:
    /* Epilogue: restore callee-saved registers */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
