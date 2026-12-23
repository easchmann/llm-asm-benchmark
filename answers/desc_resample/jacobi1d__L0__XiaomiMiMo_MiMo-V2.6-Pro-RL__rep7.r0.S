/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Interior indices are 1 .. n-2  (there are "count = n-2" of them).
 * Element 0 and n-1 of both arrays are never stored to.
 *
 * Inner loops are vectorised over 4 doubles (AVX, 256 bit).  For a group
 * of 4 consecutive outputs j = i..i+3 the three vectors
 *      A[i-1 .. i+2] , A[i .. i+3] , A[i+1 .. i+4]
 * hold exactly the left, middle and right operands, so no shuffles are
 * needed.  A full group is only formed while i+3 <= n-2, therefore the
 * forwarded loads never leave the arrays (the largest touched index is
 * i+4 <= n-1).  The remaining count%4 elements are done scalar.
 *
 * The sums are evaluated as ((a[i-1]+a[i])+a[i+1]) and divided by 3.0,
 * matching the C expression bit-for-bit (3.0 is exact in binary FP, so
 * "x/3.0" is correctly rounded).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        cmpq    $1, %rdi
        jl      .Lexit
        cmpq    $3, %rsi
        jl      .Lexit

        subq    $2, %rsi                    /* rsi = count = n-2            */
        vbroadcastsd .Lthree(%rip), %ymm15  /* ymm15 = [3,3,3,3]            */

.Ltime:
        /* ---------- phase 1:  B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------- */
        movq    %rsi, %rax
        shrq    $2, %rax                    /* rax = count/4 (vector trips) */
        movq    %rdx, %r10                  /* r10 -> A[i-1]                */
        leaq    8(%rcx), %r11               /* r11 -> B[i]                  */
        testq   %rax, %rax
        jz      .Ls1
.Lv1:
        vmovupd (%r10), %ymm0               /* A[i-1 .. i+2]                */
        vmovupd 8(%r10), %ymm1              /* A[i   .. i+3]                */
        vmovupd 16(%r10), %ymm2             /* A[i+1 .. i+4]                */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)               /* B[i .. i+3]                  */
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Lv1
.Ls1:
        movq    %rsi, %rax
        andq    $3, %rax                    /* scalar remainder             */
        jz      .Lp2
.Lt1:
        vmovsd  (%r10), %xmm0
        vaddsd  8(%r10), %xmm0, %xmm0
        vaddsd  16(%r10), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lt1

.Lp2:
        /* ---------- phase 2:  A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------- */
        movq    %rsi, %rax
        shrq    $2, %rax
        movq    %rcx, %r10                  /* r10 -> B[i-1]                */
        leaq    8(%rdx), %r11               /* r11 -> A[i]                  */
        testq   %rax, %rax
        jz      .Ls2
.Lv2:
        vmovupd (%r10), %ymm0
        vmovupd 8(%r10), %ymm1
        vmovupd 16(%r10), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Lv2
.Ls2:
        movq    %rsi, %rax
        andq    $3, %rax
        jz      .Lnext
.Lt2:
        vmovsd  (%r10), %xmm0
        vaddsd  8(%r10), %xmm0, %xmm0
        vaddsd  16(%r10), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Lt2

.Lnext:
        decq    %rdi                        /* next time step               */
        jnz     .Ltime

.Lexit:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lthree:
        .double 3.0
