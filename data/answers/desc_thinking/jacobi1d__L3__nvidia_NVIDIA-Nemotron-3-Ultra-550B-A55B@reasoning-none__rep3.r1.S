/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Perform 1-D Jacobi iterations with SSE2/AVX2.
 * Interior elements only (1 .. n-2). Boundaries stay unchanged.
 * Compatible with System V AMD64 ABI.
 */
    .text
    .globl  jacobi1d
    .type   jacobi1d,@function
    .align  16
jacobi1d:
    /* ---------- prologue ---------- */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- argument register save ---------- */
    movq    %rdi, %rbx            /* tsteps */
    movq    %rsi, %r12            /* n */
    movq    %rdx, %r13            /* A */
    movq    %rcx, %r14            /* B */

    /* pre-load 1/3 constant in xmm15 */
    vmovsd  .LC_one_third(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15   /* ymm15 = {1/3, 1/3, 1/3, 1/3} */

.L_outer_loop:
    testq   %rbx, %rbx
    jle     .L_outer_done

    /* ---------- B[i] = (A[i-1]+A[i]+A[i+1])/3  (i = 1 .. n-2) ---------- */
    xorl    %eax, %eax            /* i = 1 */
    incl    %eax
    leaq    8(%r13), %r8          /* &A[1]  */
    leaq    8(%r14), %r9          /* &B[1]  */
    leaq    (%r13,%r12,8), %r10   /* &A[n]  (sentinel) */
    subq    $16, %r10             /* &A[n-2] last store address */

    /* vector loop: 4 doubles per iteration */
.L_B_vec:
    vmovupd -8(%r8,%rax,8), %ymm0   /* A[i-1 .. i+2] */
    vmovupd   (%r8,%rax,8), %ymm1
    vmovupd  8(%r8,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %r9
    jb      .L_B_vec

    /* scalar tail */
    leaq    (%r13,%rax,8), %r8
    leaq    (%r14,%rax,8), %r9
    leaq    -8(%r13,%r12,8), %r10   /* &A[n-2] */
.L_B_scalar:
    cmpq    %r10, %r8
    ja      .L_B_done
    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    jmp     .L_B_scalar
.L_B_done:

    /* ---------- A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------- */
    xorl    %eax, %eax
    incl    %eax
    leaq    8(%r14), %r8          /* &B[1] */
    leaq    8(%r13), %r9          /* &A[1] */
    leaq    (%r14,%r12,8), %r10
    subq    $16, %r10
.L_A_vec:
    vmovupd -8(%r8,%rax,8), %ymm0
    vmovupd   (%r8,%rax,8), %ymm1
    vmovupd  8(%r8,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %r9
    jb      .L_A_vec

    leaq    (%r14,%rax,8), %r8
    leaq    (%r13,%rax,8), %r9
    leaq    -8(%r14,%r12,8), %r10
.L_A_scalar:
    cmpq    %r10, %r8
    ja      .L_A_done
    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    jmp     .L_A_scalar
.L_A_done:

    decq    %rbx
    jmp     .L_outer_loop

.L_outer_done:
    /* ---------- epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata.cst8,"aM",@progbits,8
    .align  8
.LC_one_third:
    .long   0x55555555
    .long   0x3FD55555            /* double 1.0/3.0 */

    .size   jacobi1d, .-jacobi1d

