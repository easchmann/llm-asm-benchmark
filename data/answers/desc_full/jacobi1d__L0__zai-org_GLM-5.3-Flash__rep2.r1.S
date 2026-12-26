/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B.
 *
 * for t in 0..tsteps-1:
 *   B[i] = (A[i-1]+A[i]+A[i+1])/3.0  for 1 <= i <= n-2
 *   A[i] = (B[i-1]+B[i]+B[i+1])/3.0  for 1 <= i <= n-2
 *
 * Interior run (n-2 elements) is processed with 4-wide AVX vectors,
 * remainder handled scalar. Elements 0 and n-1 of both arrays are
 * never written.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux. AVX/AVX2 only (no AVX-512).
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    /* Build constant 3.0 broadcast in %ymm8. */
    movq        $3, %rax
    vcvtsi2sdq  %rax, %xmm9, %xmm9
    vbroadcastsd %xmm9, %ymm8          /* %ymm8 = {3.0, 3.0, 3.0, 3.0} */

.Ltime_loop:
    /* ================= PASS 1: A -> B ================= */
    movq        %rsi, %r8
    subq        $2, %r8                /* %r8 = n - 2 (interior count) */
    shrq        $2, %r8                /* number of full 4-wide vectors */
    leaq        8(%rdx), %r9           /* %r9 = &A[1]  (source) */
    leaq        8(%rcx), %r10          /* %r10 = &B[1] (destination) */

    testq       %r8, %r8
    je          .LtailB
.LvecB:
    /* B[i..i+3] = (A[i-1..i+2] + A[i..i+3] + A[i+1..i+4]) / 3.0 */
    vmovupd     -8(%r9), %ymm0
    vmovupd     (%r9), %ymm1
    vmovupd     8(%r9), %ymm2
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vdivpd      %ymm8, %ymm0, %ymm0
    vmovupd     %ymm0, (%r10)
    addq        $32, %r9
    addq        $32, %r10
    decq        %r8
    jne         .LvecB
.LtailB:
    /* Scalar remainder: (n - 2) mod 4 elements. */
    movq        %rsi, %r11
    subq        $2, %r11
    andq        $3, %r11
    je          .Lpass2
.LsclB:
    vmovsd      -8(%r9), %xmm0
    vmovsd      (%r9), %xmm1
    vmovsd      8(%r9), %xmm2
    vaddsd      %xmm1, %xmm0, %xmm0
    vaddsd      %xmm2, %xmm0, %xmm0
    vdivsd      %xmm8, %xmm0, %xmm0
    vmovsd      %xmm0, (%r10)
    addq        $8, %r9
    addq        $8, %r10
    decq        %r11
    jne         .LsclB

    /* ================= PASS 2: B -> A ================= */
.Lpass2:
    movq        %rsi, %r8
    subq        $2, %r8
    shrq        $2, %r8
    leaq        8(%rcx), %r9           /* %r9 = &B[1]  (source) */
    leaq        8(%rdx), %r10          /* %r10 = &A[1] (destination) */

    testq       %r8, %r8
    je          .LtailA
.LvecA:
    vmovupd     -8(%r9), %ymm0
    vmovupd     (%r9), %ymm1
    vmovupd     8(%r9), %ymm2
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vdivpd      %ymm8, %ymm0, %ymm0
    vmovupd     %ymm0, (%r10)
    addq        $32, %r9
    addq        $32, %r10
    decq        %r8
    jne         .LvecA
.LtailA:
    movq        %rsi, %r11
    subq        $2, %r11
    andq        $3, %r11
    je          .Lnext
.LsclA:
    vmovsd      -8(%r9), %xmm0
    vmovsd      (%r9), %xmm1
    vmovsd      8(%r9), %xmm2
    vaddsd      %xmm1, %xmm0, %xmm0
    vaddsd      %xmm2, %xmm0, %xmm0
    vdivsd      %xmm8, %xmm0, %xmm0
    vmovsd      %xmm0, (%r10)
    addq        $8, %r9
    addq        $8, %r10
    decq        %r11
    jne         .LsclA

.Lnext:
    decq        %rdi
    jne         .Ltime_loop

    vzeroupper
    ret

    .size   jacobi1d, . - jacobi1d
