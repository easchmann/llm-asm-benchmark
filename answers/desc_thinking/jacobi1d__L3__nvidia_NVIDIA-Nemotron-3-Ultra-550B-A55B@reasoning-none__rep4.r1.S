/*
 * jacobi1d - 1D Jacobi iteration with two arrays A and B.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Registers per System V AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Only interior points 1 .. n-2 are updated.
 * n >= 3, tsteps >= 1.
 *
 * AVX2 (256-bit) vectorised kernel: 4 doubles per iteration.
 * Requires CPU with AVX2 (Haswell+).
 */
.file   "jacobi1d.S"
.text
.align  16
.globl  jacobi1d
.type   jacobi1d, @function

jacobi1d:
    /* ------------------------------------------------------------
     * Prologue – save callee-saved registers we will clobber.
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument copy / setup.
     *   rdi = tsteps
     *   rsi = n
     *   rdx = A
     *   rcx = B
     * ---------------------------------------------------------- */
    movq    %rdi, %r15        /* r15 = tsteps                                   */
    movq    %rsi, %r14        /* r14 = n                                        */
    movq    %rdx, %r12        /* r12 = A (base)                                 */
    movq    %rcx, %r13        /* r13 = B (base)                                 */

    /* Number of interior elements = n - 2.  If <=0 nothing to do, but spec
     * guarantees n >= 3.                                                       */
    leaq    -2(%r14), %rax    /* rax = n - 2                                    */
    testq   %rax, %rax
    jle     .Lreturn          /* should not happen                              */

    /* ------------------------------------------------------------
     * Vectorised constants.
     * ---------------------------------------------------------- */
    vmovsd  .LC0(%rip), %xmm0         /* load 0.33333333333333331               */
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = 1/3 in all four lanes           */

    /* ------------------------------------------------------------
     * Main time-step loop.
     * ---------------------------------------------------------- */
.Ltstep_loop:
    /* ---- B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3 ------------------- */
    xorl    %eax, %eax                /* i = 0 (offset in doubles from A[1])  */
    /* Process 4 doubles at a time while (i + 4) <= n-2 */
    movq    %r14, %rbx                /* rbx = n */
    subq    $2, %rbx                  /* rbx = n-2 = interior count           */
    /* Vector loop limit = interior_count & ~3 */
    movq    %rbx, %r8
    andq    $-4, %r8                  /* r8 = vector_loop_limit (multiple of 4) */
    testq   %r8, %r8
    jz      .Lb_scalar                /* no full vectors                      */

.Lb_vector:
    /* Load A[i]   (A+1+rax)      */
    vmovupd 8(%r12,%rax,8), %ymm1      /* A[i]     */
    /* Load A[i-1] (A+rax)        */
    vmovupd (%r12,%rax,8), %ymm2       /* A[i-1]   */
    /* Load A[i+1] (A+2+rax*8)    */
    vmovupd 16(%r12,%rax,8), %ymm3     /* A[i+1]   */

    vaddpd  %ymm2, %ymm1, %ymm1       /* A[i] + A[i-1] */
    vaddpd  %ymm3, %ymm1, %ymm1       /* + A[i+1]      */
    vmulpd  %ymm0, %ymm1, %ymm1       /* * 1/3         */

    vmovupd %ymm1, 8(%r13,%rax,8)     /* store to B[1+i] */

    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lb_vector

    /* ---- Scalar tail for B ------------------------------------------ */
.Lb_scalar:
    cmpq    %rbx, %rax
    jge     .Lb_done
.Lb_scalar_loop:
    /* B[1+rax] = (A[rax] + A[1+rax] + A[2+rax]) / 3 */
    vmovsd  (%r12,%rax,8), %xmm1      /* A[i]     */
    vmovsd  8(%r12,%rax,8), %xmm2     /* A[i+1]   */
    vmovsd  16(%r12,%rax,8), %xmm3    /* A[i+2]   */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r13,%rax,8)     /* B[1+i]   */
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lb_scalar_loop
.Lb_done:

    /* ---- A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3 ------------------- */
    xorl    %eax, %eax                /* reset i                              */
    testq   %r8, %r8
    jz      .La_scalar

.La_vector:
    vmovupd 8(%r13,%rax,8), %ymm1      /* B[i]     */
    vmovupd (%r13,%rax,8), %ymm2       /* B[i-1]   */
    vmovupd 16(%r13,%rax,8), %ymm3     /* B[i+1]   */

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, 8(%r12,%rax,8)     /* store to A[1+i] */

    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .La_vector

.La_scalar:
    cmpq    %rbx, %rax
    jge     .La_done
.La_scalar_loop:
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  8(%r13,%rax,8), %xmm2
    vmovsd  16(%r13,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r12,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .La_scalar_loop
.La_done:

    /* Next time step */
    decq    %r15
    jnz     .Ltstep_loop

.Lreturn:
    /* ------------------------------------------------------------
     * Epilogue – restore callee-saved registers.
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size   jacobi1d, .-jacobi1d

.align  8
.LC0:
    .long   0x55555555
    .long   0x3FD55555      /* 0.33333333333333331 (1/3) */

.section .note.GNU-stack,"",@progbits
