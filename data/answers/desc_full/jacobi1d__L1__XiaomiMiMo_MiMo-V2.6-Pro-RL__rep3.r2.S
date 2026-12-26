/*
 *  void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *  repeat tsteps times:
 *      for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *      for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 *  System V AMD64 ABI:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 *  Inner loops vectorised with AVX (4 doubles per chunk).
 *  A chunk writing indices i..i+3 reads A[i-1 .. i+4] (three ymm loads
 *  at base, base+8, base+16).  It is taken only while i+3 <= n-2, hence
 *  i+4 <= n-1: no element outside [0, n-1] is ever read, and only
 *  indices 1..n-2 are ever written.  Elementwise order
 *  ((a+b)+c)/3.0 matches the scalar C expression exactly; VDIVPD/VDIVSD
 *  give the identical rounding.
 *
 *  Only caller-saved registers are used, so nothing is saved/restored.
 */

        .text

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $3, %rsi
        jl      .Lreturn

        vbroadcastsd .Lthree(%rip), %ymm15   /* ymm15 = 3.0 3.0 3.0 3.0 */
        leaq    -2(%rsi), %r11               /* r11 = n-2 = #updated elements */

        .p2align 4
.Ltsteps:
        /* -------- phase 1:  B[i] <- (A[i-1] + A[i] + A[i+1]) / 3 -------- */
        movq    %r11, %r8                    /* remaining elements */
        movq    %rdx, %r9                    /* p = &A[0]  (A[i-1]) */
        leaq    8(%rcx), %r10                /* q = &B[1]  (B[i])   */

        cmpq    $4, %r8
        jb      .Lp1_scalar
        .p2align 4
.Lp1_vec:
        vmovupd (%r9), %ymm0                 /* A[i-1 .. i+2] */
        vmovupd 8(%r9), %ymm1                /* A[i   .. i+3] */
        vmovupd 16(%r9), %ymm2               /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)                /* B[i .. i+3] */
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lp1_vec

.Lp1_scalar:
        testq   %r8, %r8
        jz      .Lphase2
        .p2align 4
.Lp1_sca:
        vmovsd  (%r9), %xmm0                 /* A[i-1] */
        vmovsd  8(%r9), %xmm1                /* A[i]   */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  16(%r9), %xmm1               /* A[i+1] */
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        subq    $1, %r8
        jnz     .Lp1_sca

.Lphase2:
        /* -------- phase 2:  A[i] <- (B[i-1] + B[i] + B[i+1]) / 3 -------- */
        movq    %r11, %r8
        movq    %rcx, %r9                    /* p = &B[0]  (B[i-1]) */
        leaq    8(%rdx), %r10                /* q = &A[1]  (A[i])   */

        cmpq    $4, %r8
        jb      .Lp2_scalar
        .p2align 4
.Lp2_vec:
        vmovupd (%r9), %ymm0
        vmovupd 8(%r9), %ymm1
        vmovupd 16(%r9), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)                /* A[i .. i+3] */
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lp2_vec

.Lp2_scalar:
        testq   %r8, %r8
        jz      .Lstep_done
        .p2align 4
.Lp2_sca:
        vmovsd  (%r9), %xmm0
        vmovsd  8(%r9), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  16(%r9), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        subq    $1, %r8
        jnz     .Lp2_sca

.Lstep_done:
        subq    $1, %rdi
        jnz     .Ltsteps

        vzeroupper
.Lreturn:
        ret
        .size   jacobi1d, .-jacobi1d


        .section        .rodata
        .align  8
.Lthree:
        .double 3.0

        .section        .note.GNU-stack,"",@progbits
