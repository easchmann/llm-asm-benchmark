/* jacobi1d.s - x86-64 assembly implementation of jacobi1d */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* Constant:  1/3  as scalar and as a vector of 4 doubles */
    .section .rodata
    .align 8
.Lone_third:
    .double 0.3333333333333333
    .align 32
.Lvec_one_third:
    .double 0.3333333333333333, 0.3333333333333333
    .double 0.3333333333333333, 0.3333333333333333

    .text

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi1d:
    /* save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Precompute interior size: n-2 */
    leaq    -2(%rsi), %r8      /* r8 = n-2 */
    /* Vector count = floor((n-2)/4)  */
    movq    %r8, %r9
    shrq    $2, %r9            /* r9 = vector_count */
    /* Tail count = (n-2) % 4  */
    movq    %r8, %r10
    andq    $3, %r10           /* r10 = tail_count */

    /* Load vector 1/3 constant into ymm3 */
    vmovupd .Lvec_one_third(%rip), %ymm3

.Ltstep_loop:
    /* ---------- 1. Update B[1..n-2] from A ---------- */

    /* vectorized part of B update */
    testq   %r9, %r9
    jz      .Lb_tail
    movq    $1, %r12          /* i = 1 */
    movq    %r9, %r13         /* remaining vector blocks */
.Lb_vector_loop:
    /* load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    leaq    -8(%rdx, %r12,8), %r14   /* A + (i-1)*8 */
    vmovupd (%r14), %ymm0
    leaq    (%rdx, %r12,8), %r14     /* A + i*8   */
    vmovupd (%r14), %ymm1
    leaq    8(%rdx, %r12,8), %r14    /* A + (i+1)*8 */
    vmovupd (%r14), %ymm2

    /* ymm0 = (A[i-1]+A[i]+A[i+1]) * (1/3) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0

    /* store to B[i..i+3] */
    leaq    (%rcx, %r12,8), %r14
    vmovupd %ymm0, (%r14)

    addq    $4, %r12
    decq    %r13
    jnz     .Lb_vector_loop
.Lb_tail:
    /* scalar part of B update */
    movq    %r10, %r13
    testq   %r13, %r13
    jz      .Lb_tail_end
    /* r12 currently = 1 + 4*vector_count (or 1 if no vectors) */
.Lb_tail_loop:
    /* B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3) */
    leaq    -8(%rdx, %r12,8), %r14
    vmovsd  (%r14), %xmm0
    leaq    (%rdx, %r12,8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    leaq    8(%rdx, %r12,8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    vmovsd  .Lone_third(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    leaq    (%rcx, %r12,8), %r14
    vmovsd  %xmm0, (%r14)

    incq    %r12
    decq    %r13
    jnz     .Lb_tail_loop
.Lb_tail_end:

    /* ---------- 2. Update A[1..n-2] from updated B ---------- */

    /* reset i to 1 for the A update */
    movq    $1, %r12

    /* vectorized part of A update */
    testq   %r9, %r9
    jz      .La_tail
    movq    %r9, %r13
.La_vector_loop:
    /* load B[i-1..i+2], B[i..i+3], B[i+1..i+4] */
    leaq    -8(%rcx, %r12,8), %r14   /* B + (i-1)*8 */
    vmovupd (%r14), %ymm0
    leaq    (%rcx, %r12,8), %r14     /* B + i*8   */
    vmovupd (%r14), %ymm1
    leaq    8(%rcx, %r12,8), %r14    /* B + (i+1)*8 */
    vmovupd (%r14), %ymm2

    /* ymm0 = (B[i-1]+B[i]+B[i+1]) * (1/3) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0

    /* store to A[i..i+3] */
    leaq    (%rdx, %r12,8), %r14
    vmovupd %ymm0, (%r14)

    addq    $4, %r12
    decq    %r13
    jnz     .La_vector_loop
.La_tail:
    /* scalar part of A update */
    movq    %r10, %r13
    testq   %r13, %r13
    jz      .La_tail_end
.La_tail_loop:
    /* A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3) */
    leaq    -8(%rcx, %r12,8), %r14
    vmovsd  (%r14), %xmm0
    leaq    (%rcx, %r12,8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    leaq    8(%rcx, %r12,8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    vmovsd  .Lone_third(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    leaq    (%rdx, %r12,8), %r14
    vmovsd  %xmm0, (%r14)

    incq    %r12
    decq    %r13
    jnz     .La_tail_loop
.La_tail_end:

    /* next tstep */
    decq    %rdi
    jnz     .Ltstep_loop

    /* epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi1d, .-jacobi1d
