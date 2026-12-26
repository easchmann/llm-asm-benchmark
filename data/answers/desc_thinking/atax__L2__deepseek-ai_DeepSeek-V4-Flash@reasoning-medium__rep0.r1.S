.text
.globl atax
.type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * y = A^T * (A * x)
 * tmp is used for A * x.
 * AT&T syntax, x86-64 Linux, System V calling convention.
 * Uses SSE2/AVX/AVX2, no AVX-512.
 */
atax:
    /* preserve callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* move arguments to stable registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* x */
    /* y is r8, tmp is r9 */

    /* ================================ */
    /* Part 1: tmp[i] = sum_j A[i*n+j] * x[j] */
    /* ================================ */
    xorq    %r11, %r11          /* i = 0 */
.Ltmp_outer:
    /* compute pA = A + i*n*8 */
    movq    %r13, %rax
    imulq   %r11, %rax          /* i * n */
    shlq    $3, %rax            /* * 8 */
    addq    %r14, %rax          /* pA = A + i*n*8 */

    movq    %r15, %rbx          /* pX = x */

    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0 */

    /* vector loop for n / 4 */
    movq    %r13, %rcx
    shrq    $2, %rcx            /* vcount = n / 4 */
    testq   %rcx, %rcx
    jz      .Ltmp_scalar

.Ltmp_vector:
    vmovupd (%rax), %ymm1
    vmovupd (%rbx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rax
    addq    $32, %rbx
    decq    %rcx
    jnz     .Ltmp_vector

.Ltmp_scalar:
    /* remainder n % 4 */
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Ltmp_reduce

.Ltmp_scalar_loop:
    movsd   (%rax), %xmm1
    movsd   (%rbx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rax
    addq    $8, %rbx
    decq    %rcx
    jnz     .Ltmp_scalar_loop

.Ltmp_reduce:
    /* horizontal sum of ymm0 into xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    movsd   %xmm0, (%r9,%r11,8) /* tmp[i] = sum */

    incq    %r11
    cmpq    %r12, %r11
    jl      .Ltmp_outer

    /* ================================ */
    /* Part 2: y = A^T * tmp */
    /* ================================ */
    /* zero y */
    xorq    %r11, %r11
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero_y:
    movsd   %xmm0, (%r8,%r11,8)
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lzero_y

    /* accumulate y[j] += A[i*n+j] * tmp[i] */
    xorq    %r11, %r11          /* i = 0 */
.Ly_outer:
    /* load t = tmp[i] and broadcast to ymm1 */
    movsd   (%r9,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    /* pA = A + i*n*8 */
    movq    %r13, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    addq    %r14, %rax          /* pA = A + i*n*8 */
    movq    %r8, %rbx           /* py = y */

    movq    %r13, %rcx
    shrq    $2, %rcx            /* vcount = n / 4 */
    testq   %rcx, %rcx
    jz      .Ly_scalar

.Ly_vector:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2 /* A * t */
    vmovupd (%rbx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)

    addq    $32, %rax
    addq    $32, %rbx
    decq    %rcx
    jnz     .Ly_vector

.Ly_scalar:
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Ly_next_i

.Ly_scalar_loop:
    movsd   (%rax), %xmm2
    mulsd   %xmm0, %xmm2        /* A * t */
    movsd   (%rbx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rbx)

    addq    $8, %rax
    addq    $8, %rbx
    decq    %rcx
    jnz     .Ly_scalar_loop

.Ly_next_i:
    incq    %r11
    cmpq    %r12, %r11
    jl      .Ly_outer

    /* clean up */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   atax, .-atax
.section .note.GNU-stack,"",@progbits
