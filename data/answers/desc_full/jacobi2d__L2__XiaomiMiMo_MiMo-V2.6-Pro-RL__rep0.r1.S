/*
 * jacobi2d.s  --  void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  tsteps -> %rdi,  n -> %rsi,  A -> %rdx,  B -> %rcx
 *
 * A and B are n x n double matrices in row-major order: element (i,j) lives at
 * base[i*n + j], i.e. at byte offset (i*n + j)*8, so consecutive rows are
 * 8*n bytes apart.
 *
 * For every time step, over the interior points 1 <= i,j <= n-2 only:
 *
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *
 * The two sweeps happen in that order within a time step (the second sweep
 * sees the freshly computed B).  Neither border row/column is ever written.
 *
 * Implementation notes
 * --------------------
 *  - rows i = 1 .. n-2 (never row 0 or row n-1);
 *  - columns j = 1 .. n-2, processed 4 at a time with VEX-encoded AVX
 *    (vmovupd / vaddpd / vmulpd, so alignment of A and B is irrelevant) and
 *    a scalar tail (1..3 columns) with vmovsd/vaddsd/vmulsd;
 *  - the five terms are summed in exactly the order of the formulas above;
 *  - no external calls, no AVX-512.
 */

        .text

        /* ------------------------------------------------------------------
         * One full sweep:  dst[i][j] = f(src[i][j]) for 1 <= i,j <= n-2
         *
         * Passed:  \src = base of source matrix, \dst = base of destination
         * Uses   : %rax, %rcx, %rdx, %rsi, %r8-%r11, %ymm0/%xmm0
         * Keeps  : %rbx (=n), %r12, %r13, %r14, %r15 (=8n), %ymm5 (=0.2)
         * ---------------------------------------------------------------- */
        .macro  SWEEP   src, dst

        leaq    (\src, %r15), %r8        /* &src[1][0]                 */
        leaq    (\dst, %r15), %r9        /* &dst[1][0]                 */
        movq    %r8, %r10
        subq    %r15, %r10               /* &src[0][0]                 */
        leaq    (%r8, %r15), %r11        /* &src[2][0]                 */

        leaq    -16(%r15), %rsi          /* byte offset of column n-2  */
        movq    %rbx, %rax
        subq    $2, %rax                 /* number of interior rows    */

        .p2align 4
.Lrows\@:
        /* ---- column setup for this row ---- */
        movq    %rbx, %rcx
        subq    $2, %rcx                 /* interior columns  n-2      */
        shrq    $2, %rcx                 /* 4-wide chunks              */
        movq    $8, %rdx                 /* offset of column 1         */

        testq   %rcx, %rcx
        jz      .Lsc0\@

        .p2align 4
.Lvec\@:
        vmovupd  (%r8,%rdx), %ymm0        /* src[i][j .. j+3]           */
        vaddpd   -8(%r8,%rdx), %ymm0, %ymm0  /* + src[i][j-1 .. j+2]    */
        vaddpd   8(%r8,%rdx), %ymm0, %ymm0   /* + src[i][j+1 .. j+4]    */
        vaddpd   (%r11,%rdx), %ymm0, %ymm0   /* + src[i+1][j .. j+3]    */
        vaddpd   (%r10,%rdx), %ymm0, %ymm0   /* + src[i-1][j .. j+3]    */
        vmulpd   %ymm5, %ymm0, %ymm0
        vmovupd  %ymm0, (%r9,%rdx)        /* dst[i][j .. j+3]           */
        addq     $32, %rdx
        decq     %rcx
        jnz      .Lvec\@

        /* ---- scalar tail: columns 4*chunks+1 .. n-2 ---- */
.Lsc0\@:
        cmpq     %rsi, %rdx
        jg       .Lrowend\@

        .p2align 4
.Lsc\@:
        vmovsd   (%r8,%rdx), %xmm0
        vaddsd   -8(%r8,%rdx), %xmm0, %xmm0
        vaddsd   8(%r8,%rdx), %xmm0, %xmm0
        vaddsd   (%r11,%rdx), %xmm0, %xmm0
        vaddsd   (%r10,%rdx), %xmm0, %xmm0
        vmulsd   %xmm5, %xmm0, %xmm0
        vmovsd   %xmm0, (%r9,%rdx)
        addq     $8, %rdx
        cmpq     %rsi, %rdx
        jle      .Lsc\@

.Lrowend\@:
        addq     %r15, %r8                /* next row pointers          */
        addq     %r15, %r9
        addq     %r15, %r10
        addq     %r15, %r11
        decq     %rax
        jnz      .Lrows\@

        .endm


        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14               /* tsteps                     */
        movq    %rsi, %rbx               /* n                          */
        movq    %rdx, %r12               /* A                          */
        movq    %rcx, %r13               /* B                          */

        cmpq    $3, %rbx
        jl      .Ldone
        testq   %r14, %r14
        jle     .Ldone

        leaq    (,%rbx,8), %r15          /* row stride in bytes = 8*n  */
        vbroadcastsd .Lc02(%rip), %ymm5  /* 0.2 0.2 0.2 0.2            */

        .p2align 4
.Ltstep:
        SWEEP   %r12, %r13               /* B = f(A)                   */
        SWEEP   %r13, %r12               /* A = f(B)                   */
        decq    %r14
        jnz     .Ltstep

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d


        .section .rodata
        .p2align 3
.Lc02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
