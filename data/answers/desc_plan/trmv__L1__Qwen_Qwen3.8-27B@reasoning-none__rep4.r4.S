/* x86-64 Linux, System V ABI */
/* void trmv(long n, const double *L, const double *x, double *y); */
/*
 * L is an n x n matrix stored row-major.
 * Only the lower triangle (j <= i) is used.
 * y[i] = sum_{j=0}^{i} L[i][j] * x[j]
 */

.text
.globl trmv
.type trmv, @function

trmv:
    /* Arguments:
     *   %rdi = n
     *   %rsi = L (const double *)
     *   %rdx = x (const double *)
     *   %rcx = y (double *)
     */
    
    /* Save callee-saved registers we use: %rbx, %r12, %r13, %r14, %r15 */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Set up base pointers and n */
    movq    %rdi, %r14      /* r14 = n */
    movq    %rsi, %r12      /* r12 = base of L */
    movq    %rdx, %r13      /* r13 = base of x */
    movq    %rcx, %r15      /* r15 = base of y */

    xorl    %r8d, %r8d      /* r8 = i (row index), start at 0 */

.outer_loop:
    /* Check if i >= n */
    cmpq    %r14, %r8
    jge     .end

    /* Compute address of row i of L: L + i * n */
    movq    %r8, %rax
    imulq   %r14, %rax      /* rax = i * n */
    leaq    (%r12, %rax, 8), %r9   /* r9 = &L[i][0] */

    /* Initialize accumulators */
    vxorpd  %ymm3, %ymm3, %ymm3    /* ymm3 = SIMD accumulator (4 doubles) */
    vxorpd  %xmm4, %xmm4, %xmm4    /* xmm4 = scalar tail accumulator */

    xorl    %esi, %esi          /* esi = j, start at 0 */

    /* SIMD loop: process 4 elements at a time while j <= i-3 */
    movq    %r8, %r11
    subq    $3, %r11            /* r11 = i - 3, the condition limit */

    .simd_inner:
    cmpq    %r11, %rsi
    jg      .scalar_tail        /* if j > i-3, jump to scalar tail */

    /* Load 4 doubles from L[i][j..j+3] */
    leaq    (%r9, %rsi, 8), %r10
    vmovupd (%r10), %ymm0

    /* Load 4 doubles from x[j..j+3] */
    leaq    (%r13, %rsi, 8), %r10
    vmovupd (%r10), %ymm1

    /* Multiply and accumulate */
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    addq    $4, %rsi
    jmp     .simd_inner

    .scalar_tail:
    /* Scalar loop for remaining elements: j from esi to i (inclusive) */
    .scalar_loop:
    cmpq    %r8, %rsi
    jg      .horizontal_sum     /* if j > i, done */

    /* Load L[i][j] */
    leaq    (%r9, %rsi, 8), %r10
    movsd   (%r10), %xmm0

    /* Load x[j] */
    leaq    (%r13, %rsi, 8), %r10
    movsd   (%r10), %xmm1

    /* Multiply and add to scalar accumulator */
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    addq    $1, %rsi
    jmp     .scalar_loop

    .horizontal_sum:
    /* Horizontal sum of ymm3 (4 doubles) into a scalar */
    /* xmm0 = low 128 bits of ymm3: [a, b] */
    vextractf128 $0, %ymm3, %xmm0
    /* xmm1 = high 128 bits of ymm3: [c, d] */
    vextractf128 $1, %ymm3, %xmm1
    /* xmm0 = [a+c, b+d] */
    vaddpd   %xmm1, %xmm0, %xmm0
    /* Now sum the two doubles in xmm0: use haddpd */
    vhaddpd  %xmm0, %xmm0, %xmm0   /* xmm0 = [(a+c)+(b+d), (a+c)+(b+d)] */

    /* Add the scalar tail accumulator */
    vaddsd   %xmm4, %xmm0, %xmm0

    /* Store result to y[i] */
    leaq    (%r15, %r8, 8), %r10
    movsd   %xmm0, (%r10)

    /* Advance to next row */
    addq    $1, %r8
    jmp     .outer_loop

    .end:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
