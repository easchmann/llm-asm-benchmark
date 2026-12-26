.section .text
.balign 32
.globl jacobi2d
.type jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:
 *   RDI = tsteps
 *   RSI = n
 *   RDX = A
 *   RCX = B
 *
 * A and B are n x n row-major matrices (n >= 3, tsteps >= 1).
 * Only interior points 1..n-2 in both dimensions are updated.
 * Border rows/columns remain unchanged.
 * A and B do not overlap.
 */
jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %r14        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* Precompute constant 0.2 in YMM0 */
    vmovsd  .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = {0.2, 0.2, 0.2, 0.2} */

    /* Main time-step loop */
    testq   %r15, %r15
    jle     .L_end_tsteps

.L_tstep_loop:
    /* ----------------------------------------------------------
     * First kernel: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
     * for i = 1 .. n-2, j = 1 .. n-2
     * ---------------------------------------------------------- */
    movq    $1, %rbx            /* i = 1 */
    movq    %r14, %rax
    subq    $2, %rax            /* n-2 */
    cmpq    %rax, %rbx
    jg      .L_after_first_kernel

.L_i_loop_1:
    /* Compute base pointers for row i-1, i, i+1 in A */
    movq    %rbx, %rax
    imulq   %r14, %rax          /* i * n */
    leaq    (%r12,%rax,8), %r8  /* &A[i][0] */
    leaq    (%r8), %r9          /* copy base */
    subq    $8, %r9             /* &A[i][-1] (for j-1 access) */
    leaq    (%r8), %r10         /* copy base */
    addq    $8, %r10            /* &A[i][1]  (for j+1 access) */

    /* row i-1 and i+1: use base + (i±1)*n*8 */
    movq    %r8, %r11
    imulq   %r14, %rax          /* rax = i * n (already have it) */
    addq    %r14, %rax          /* (i+1) * n */
    leaq    (%r12,%rax,8), %r11 /* &A[i+1][0] */
    subq    %r14, %rax
    subq    %r14, %rax          /* (i-1) * n */
    leaq    (%r12,%rax,8), %rdi /* &A[i-1][0] */

    /* Base pointer for B[i][0] */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r13,%rax,8), %rdx /* &B[i][0] */

    /* j loop: process 4 doubles per iteration (AVX2) */
    movq    $1, %rax            /* j = 1 */
    movq    %r14, %rcx
    subq    $2, %rcx            /* n-2 */
    cmpq    %rcx, %rax
    jg      .L_next_i_1

.L_j_loop_1:
    /* Load A[i][j-1..j+2], A[i][j..j+3], A[i][j+1..j+4] */
    vmovupd (%r9,%rax,8), %ymm2     /* A[i][j-1 .. j+2] */
    vmovupd (%r8,%rax,8), %ymm3     /* A[i][j   .. j+3] */
    vmovupd (%r10,%rax,8), %ymm4    /* A[i][j+1 .. j+4] */

    /* Load A[i-1][j..j+3] and A[i+1][j..j+3] */
    vmovupd (%rdi,%rax,8), %ymm5    /* A[i-1][j..j+3] */
    vmovupd (%r11,%rax,8), %ymm6    /* A[i+1][j..j+3] */

    /* Sum: center + left + right + up + down */
    vaddpd  %ymm3, %ymm2, %ymm7     /* center + left */
    vaddpd  %ymm4, %ymm7, %ymm7     /* + right */
    vaddpd  %ymm5, %ymm7, %ymm7     /* + up */
    vaddpd  %ymm6, %ymm7, %ymm7     /* + down */

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm7, %ymm7

    /* Store to B[i][j..j+3] */
    vmovupd %ymm7, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .L_j_loop_1

.L_next_i_1:
    addq    $1, %rbx
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %rbx
    jle     .L_i_loop_1

.L_after_first_kernel:
    /* ----------------------------------------------------------
     * Second kernel: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
     * ---------------------------------------------------------- */
    movq    $1, %rbx            /* i = 1 */
    movq    %r14, %rax
    subq    $2, %rax            /* n-2 */
    cmpq    %rax, %rbx
    jg      .L_after_second_kernel

.L_i_loop_2:
    /* Base pointers for B rows */
    movq    %rbx, %rax
    imulq   %r14, %rax          /* i * n */
    leaq    (%r13,%rax,8), %r8  /* &B[i][0] */
    leaq    (%r8), %r9          /* copy base */
    subq    $8, %r9             /* &B[i][-1] */
    leaq    (%r8), %r10         /* copy base */
    addq    $8, %r10            /* &B[i][1] */

    /* row i-1 and i+1 */
    movq    %r8, %r11
    imulq   %r14, %rax          /* rax = i * n */
    addq    %r14, %rax          /* (i+1) * n */
    leaq    (%r13,%rax,8), %r11 /* &B[i+1][0] */
    subq    %r14, %rax
    subq    %r14, %rax          /* (i-1) * n */
    leaq    (%r13,%rax,8), %rdi /* &B[i-1][0] */

    /* Base pointer for A[i][0] */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %rdx /* &A[i][0] */

    movq    $1, %rax            /* j = 1 */
    movq    %r14, %rcx
    subq    $2, %rcx            /* n-2 */
    cmpq    %rcx, %rax
    jg      .L_next_i_2

.L_j_loop_2:
    vmovupd (%r9,%rax,8), %ymm2     /* B[i][j-1 .. j+2] */
    vmovupd (%r8,%rax,8), %ymm3     /* B[i][j   .. j+3] */
    vmovupd (%r10,%rax,8), %ymm4    /* B[i][j+1 .. j+4] */

    vmovupd (%rdi,%rax,8), %ymm5    /* B[i-1][j..j+3] */
    vmovupd (%r11,%rax,8), %ymm6    /* B[i+1][j..j+3] */

    vaddpd  %ymm3, %ymm2, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7

    vmulpd  %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .L_j_loop_2

.L_next_i_2:
    addq    $1, %rbx
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %rbx
    jle     .L_i_loop_2

.L_after_second_kernel:
    /* Decrement tsteps and loop */
    decq    %r15
    jne     .L_tstep_loop

.L_end_tsteps:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.balign 8
.LC0:
    .long 0x9999999a
    .long 0x3fc99999

