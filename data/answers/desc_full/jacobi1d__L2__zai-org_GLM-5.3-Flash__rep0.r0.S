/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Performs tsteps iterations of a 3-point Jacobi stencil over the
 * interior points 1 <= i <= n-2. Every timestep consists of two
 * half-steps:
 *   1) B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   2) A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 * Boundary elements 0 and n-1 of both arrays are never written.
 *
 * GNU assembler, AT&T syntax, System V x86-64 ABI. Uses AVX (256-bit)
 * for the bulk of the array and scalar SSE for the tail remainder.
 */
    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %rbp          /* rbp = n                             */
    movq    %rdx, %r12          /* r12 = A                             */
    movq    %rcx, %r13          /* r13 = B                             */
    movq    %rdi, %rbx          /* rbx = tsteps loop counter           */

    /* Interior point count: M = n - 2  (1 <= r10 count handled below) */
    leaq    -2(%rsi), %r10      /* r10 = M = n-2                       */
    movq    %r10, %r14
    shrq    $2, %r14            /* r14 = M/4 full ymm vector blocks    */
    shlq    $5, %r14            /* r14 = (M/4)*32 vector byte width    */
    andq    $3, %r10            /* r10 = scalar tail iterations        */

    /* ymm15 = { 3.0, 3.0, 3.0, 3.0 } */
    vmovddup .LC0(%rip), %ymm15

.Lstep:
    /* ---------------------------------------------------------------
     * Half 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3 , i in [1, n-2]
     * Vector part: lane j handles i = 4k+1+j, so we load
     * A[4k..4k+3], A[4k+1..4k+4], A[4k+2..4k+5] and store B[4k+1..4k+4].
     * --------------------------------------------------------------- */
    xorl    %eax, %eax
.Lvec1:
    vmovupd (%r12,%rax), %ymm0      /* A[i-1 .. i+2] */
    vmovupd 8(%r12,%rax), %ymm1     /* A[i   .. i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 16(%r12,%rax), %ymm1    /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r13,%rax)     /* B[i .. i+3]   */
    addq    $32, %rax
    cmpq    %r14, %rax
    jb      .Lvec1

    /* Scalar tail: i = 4q+1 .. n-2 */
    testq   %r10, %r10
    jz      .Lnotail1
    movq    %r10, %rsi
    leaq    (%r12,%r14), %r8        /* &A[4q]        */
    leaq    8(%r13,%r14), %r9       /* &B[4q+1]      */
.Ltail1:
    vmovsd  (%r8), %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vdivsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rsi
    jnz     .Ltail1
.Lnotail1:

    /* ---------------------------------------------------------------
     * Half 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
     * (A and B swap roles)
     * --------------------------------------------------------------- */
    xorl    %eax, %eax
.Lvec2:
    vmovupd (%r13,%rax), %ymm0      /* B[i-1 .. i+2] */
    vmovupd 8(%r13,%rax), %ymm1     /* B[i   .. i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 16(%r13,%rax), %ymm1    /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r12,%rax)     /* A[i .. i+3]   */
    addq    $32, %rax
    cmpq    %r14, %rax
    jb      .Lvec2

    /* Scalar tail */
    testq   %r10, %r10
    jz      .Lnotail2
    movq    %r10, %rsi
    leaq    (%r13,%r14), %r8        /* &B[4q]        */
    leaq    8(%r12,%r14), %r9       /* &A[4q+1]      */
.Ltail2:
    vmovsd  (%r8), %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vdivsd  .LC0(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rsi
    jnz     .Ltail2
.Lnotail2:

    decq    %rbx
    jnz     .Lstep

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   jacobi1d, .-jacobi1d

    .section  .rodata
    .align  8
.LC0:
    .double 3.0
