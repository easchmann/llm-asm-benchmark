/* jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   repeat tsteps times:
 *       B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *       A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 * AVX implementation: four doubles per iteration plus scalar remainder.
 * Elements 0 and n-1 of both arrays are never written (fixed boundaries).
 * Only caller-saved registers are used; no calls are made.
 */
    .section .rodata
    .p2align 5
.LCthree4:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0
.LCthree1:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    leaq    -2(%rsi), %r8           /* r8  = n-2: last index written */
    leaq    -5(%rsi), %r9           /* r9  = n-5: max i for a full vector */
    vmovupd .LCthree4(%rip), %ymm4  /* ymm4 = {3.0, 3.0, 3.0, 3.0} */
    vmovsd  .LCthree1(%rip), %xmm5  /* xmm5 = 3.0 */
    xorl    %r10d, %r10d            /* t = 0 */

.Ltstep:
    /* ---- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---- */
    movl    $1, %eax                /* i = 1 */
.Lbvec:
    cmpq    %r9, %rax
    jg      .Lbscal                 /* vector loop while i <= n-5 */
    vmovupd -8(%rdx,%rax,8), %ymm0  /* A[i-1 .. i+2] */
    vaddpd  0(%rdx,%rax,8), %ymm0, %ymm0    /* + A[i .. i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    /* + A[i+1 .. i+4] */
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx,%rax,8)   /* B[i .. i+3] */
    addq    $4, %rax
    jmp     .Lbvec
.Lbscal:
    cmpq    %r8, %rax
    jg      .Lbdone                 /* scalar loop while i <= n-2 */
    vmovsd  -8(%rdx,%rax,8), %xmm0  /* A[i-1] */
    vaddsd  0(%rdx,%rax,8), %xmm0, %xmm0    /* + A[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    /* + A[i+1] */
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx,%rax,8)   /* B[i] */
    addq    $1, %rax
    jmp     .Lbscal
.Lbdone:

    /* ---- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---- */
    movl    $1, %eax                /* i = 1 */
.Lavec:
    cmpq    %r9, %rax
    jg      .Lascal
    vmovupd -8(%rcx,%rax,8), %ymm0  /* B[i-1 .. i+2] */
    vaddpd  0(%rcx,%rax,8), %ymm0, %ymm0    /* + B[i .. i+3] */
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0    /* + B[i+1 .. i+4] */
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rdx,%rax,8)   /* A[i .. i+3] */
    addq    $4, %rax
    jmp     .Lavec
.Lascal:
    cmpq    %r8, %rax
    jg      .Ladone
    vmovsd  -8(%rcx,%rax,8), %xmm0  /* B[i-1] */
    vaddsd  0(%rcx,%rax,8), %xmm0, %xmm0    /* + B[i] */
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0    /* + B[i+1] */
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rdx,%rax,8)   /* A[i] */
    addq    $1, %rax
    jmp     .Lascal
.Ladone:

    addq    $1, %r10                /* t++ */
    cmpq    %rdi, %r10
    jl      .Ltstep                 /* while (t < tsteps) */

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
