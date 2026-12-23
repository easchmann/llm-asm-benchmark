/*
 *  void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *  System V AMD64 arguments:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  repeat tsteps times:
 *      B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0    for i = 1 .. n-2
 *      A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0    for i = 1 .. n-2
 *
 *  Only the interior elements 1 .. n-2 are written; the boundary elements
 *  0 and n-1 of both arrays are left untouched.  A and B do not overlap.
 */

/*
 *  SWEEP(SRC, DST)  --  DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0,
 *                       for i = 1 .. n-2
 *
 *  Walks both arrays with pointers (%r8 = &SRC[i-1], %r9 = &DST[i]) so that
 *  a vector iteration needs 3 unaligned loads and 1 unaligned store.
 *  A full vector iteration covering i0 .. i0+3 reads up to SRC[i0+4]; because
 *  i0+3 <= n-2 we have i0+4 <= n-1, i.e. it never reads past the array.
 *  Clobbers rax, r8, r9, ymm0-2, xmm0; leaves SRC, DST, rdi, rsi intact.
 */
        .macro  SWEEP   SRC, DST

        leaq    8(\DST), %r9            /* r9 -> DST[1]                       */
        movq    \SRC, %r8               /* r8 -> SRC[0]  (== SRC[i-1], i = 1) */
        movq    %rsi, %rax
        subq    $2, %rax                /* rax = n-2 = #interior elements     */
        cmpq    $4, %rax
        jl      .Ltail\@

        .p2align 4
.Lvec\@:
        vmovupd (%r8), %ymm0            /* SRC[i-1 .. i+2]                    */
        vmovupd 8(%r8), %ymm1           /* SRC[i   .. i+3]                    */
        vmovupd 16(%r8), %ymm2          /* SRC[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (SRC[i-1] + SRC[i]) + ...          */
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  .Lc3(%rip), %ymm0, %ymm0
        vmovupd %ymm0, (%r9)            /* DST[i .. i+3]                      */
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rax
        cmpq    $4, %rax
        jge     .Lvec\@

.Ltail\@:
        testq   %rax, %rax
        jle     .Ldone\@
.Lsloop\@:
        vmovsd  (%r8), %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vaddsd  16(%r8), %xmm0, %xmm0
        vdivsd  .Ld3(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     .Lsloop\@

.Ldone\@:
        .endm


        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        cmpq    $1, %rdi                /* tsteps >= 1 in the contract, but   */
        jl      .Lexit                  /* be graceful for tsteps <= 0        */

.Ltstep:
        SWEEP   %rdx, %rcx              /* B <- f(A)                          */
        SWEEP   %rcx, %rdx              /* A <- f(B)                          */
        subq    $1, %rdi
        jnz     .Ltstep

.Lexit:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d


        .section        .rodata
        .p2align 5
.Lc3:
        .double 3.0, 3.0, 3.0, 3.0
        .p2align 3
.Ld3:
        .double 3.0

        .section        .note.GNU-stack,"",@progbits
