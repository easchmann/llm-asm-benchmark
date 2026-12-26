    .text
    .globl jacobi1d
    .type jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *   Only interior elements (1..n-2) are updated, boundaries remain fixed.
 *   A and B are updated alternately, tsteps times.
 */

.section .rodata
    .align 32
.Lrecip3:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.text
jacobi1d:
    /* Save callee-saved registers we will use (r12-r15). */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Store parameters in callee-saved registers. */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* B */
    movq    %rsi, %r14          /* n */
    movq    %rdi, %r15          /* tsteps */

    /* Compute vector count and remainder for inner loops. */
    movq    %r14, %rax
    subq    $2, %rax            /* interior = n-2 */
    movq    $4, %rcx
    xorl    %edx, %edx
    divq    %rcx                 /* rax = vec_cnt, rdx = remainder */
    movq    %rax, %r10          /* vec_cnt */
    movq    %rdx, %r11          /* remainder */

    /* Main iteration loop (tsteps times). */
.Ltsteps_loop:
    /* ============ Update B from A ============ */
    /* Vector part: process 4 elements per iteration. */
    movq    $1, %r8             /* i = 1 */
    movq    %r10, %r9           /* counter = vec_cnt */
    cmpq    $0, %r9
    je      .B_vec_done
.B_vec_loop:
    leaq    (%r12,%r8,8), %rax  /* &A[i] */
    vmovupd -8(%rax), %ymm0     /* A[i-1 .. i+2] */
    vmovupd (%rax), %ymm1       /* A[i   .. i+3] */
    vmovupd 8(%rax), %ymm2      /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .Lrecip3(%rip), %ymm0, %ymm0  /* multiply by 1/3 */
    leaq    (%r13,%r8,8), %rax  /* &B[i] */
    vmovupd %ymm0, (%rax)
    addq    $4, %r8
    decq    %r9
    jnz     .B_vec_loop
.B_vec_done:

    /* Scalar part for remaining elements (remainder < 4). */
    movq    %r10, %r9
    shlq    $2, %r9             /* vec_cnt*4 */
    addq    $1, %r9             /* start index i = vec_cnt*4 + 1 */
    movq    %r9, %r8            /* i */
    movq    %r14, %r9
    subq    $1, %r9             /* limit = n-1 (exclusive) */
.B_scalar_loop:
    cmpq    %r9, %r8
    jge     .B_scalar_done
    leaq    (%r12,%r8,8), %rax  /* &A[i] */
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    mulsd   .Lrecip3(%rip), %xmm0
    leaq    (%r13,%r8,8), %rax  /* &B[i] */
    movsd   %xmm0, (%rax)
    incq    %r8
    jmp     .B_scalar_loop
.B_scalar_done:

    /* ============ Update A from B ============ */
    /* Vector part. */
    movq    $1, %r8             /* i = 1 */
    movq    %r10, %r9
    cmpq    $0, %r9
    je      .A_vec_done
.A_vec_loop:
    leaq    (%r13,%r8,8), %rax  /* &B[i] */
    vmovupd -8(%rax), %ymm0     /* B[i-1 .. i+2] */
    vmovupd (%rax), %ymm1       /* B[i   .. i+3] */
    vmovupd 8(%rax), %ymm2      /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .Lrecip3(%rip), %ymm0, %ymm0
    leaq    (%r12,%r8,8), %rax  /* &A[i] */
    vmovupd %ymm0, (%rax)
    addq    $4, %r8
    decq    %r9
    jnz     .A_vec_loop
.A_vec_done:

    /* Scalar part for A. */
    movq    %r10, %r9
    shlq    $2, %r9
    addq    $1, %r9
    movq    %r9, %r8
    movq    %r14, %r9
    subq    $1, %r9
.A_scalar_loop:
    cmpq    %r9, %r8
    jge     .A_scalar_done
    leaq    (%r13,%r8,8), %rax  /* &B[i] */
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    mulsd   .Lrecip3(%rip), %xmm0
    leaq    (%r12,%r8,8), %rax  /* &A[i] */
    movsd   %xmm0, (%rax)
    incq    %r8
    jmp     .A_scalar_loop
.A_scalar_done:

    /* Decrement tsteps and loop. */
    decq    %r15
    jnz     .Ltsteps_loop

    /* Restore callee-saved registers. */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size jacobi1d, .-jacobi1d
