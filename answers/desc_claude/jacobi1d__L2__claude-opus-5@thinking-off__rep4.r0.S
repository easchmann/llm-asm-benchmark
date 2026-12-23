    .text
    .globl jacobi1d
    .type jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for t in 0..tsteps-1:
 *     for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
 *     for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
 *
 * Only interior elements are written. 1/3 is applied as a multiply by the
 * nearest double to 1/3 would change results, so we divide by 3.0 instead
 * to match the C semantics of "/ 3" exactly.
 */

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret                   /* tsteps <= 0: nothing to do */

    movq    %rsi, %r8
    subq    $2, %r8                 /* r8 = number of interior points */
    jle     .Lret                   /* n <= 2: nothing to do */

    vbroadcastsd .Lthree(%rip), %ymm3    /* 3.0 broadcast */

    /* r9 = count - 4 (signed); used as vector loop bound */
    movq    %r8, %r9
    subq    $4, %r9

.Ltstep:
    /* ================= pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ========= */
    xorl    %eax, %eax              /* j = 0, maps to i = j+1 */
    cmpq    $0, %r9
    jl      .Lp1_scalar

.Lp1_vec:
    vmovupd (%rdx,%rax,8),   %ymm0  /* A[i-1] .. */
    vmovupd 8(%rdx,%rax,8),  %ymm1  /* A[i]   .. */
    vmovupd 16(%rdx,%rax,8), %ymm2  /* A[i+1] .. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%rax,8)   /* B[i] */
    addq    $4, %rax
    cmpq    %r9, %rax
    jle     .Lp1_vec

.Lp1_scalar:
    cmpq    %r8, %rax
    jge     .Lp1_end
.Lp1_scalar_loop:
    vmovsd  (%rdx,%rax,8), %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Lp1_scalar_loop
.Lp1_end:

    /* ================= pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ========= */
    xorl    %eax, %eax
    cmpq    $0, %r9
    jl      .Lp2_scalar

.Lp2_vec:
    vmovupd (%rcx,%rax,8),   %ymm0  /* B[i-1] .. */
    vmovupd 8(%rcx,%rax,8),  %ymm1  /* B[i]   .. */
    vmovupd 16(%rcx,%rax,8), %ymm2  /* B[i+1] .. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%rax,8)   /* A[i] */
    addq    $4, %rax
    cmpq    %r9, %rax
    jle     .Lp2_vec

.Lp2_scalar:
    cmpq    %r8, %rax
    jge     .Lp2_end
.Lp2_scalar_loop:
    vmovsd  (%rcx,%rax,8), %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Lp2_scalar_loop
.Lp2_end:

    subq    $1, %rdi
    jne     .Ltstep

    vzeroupper
.Lret:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
