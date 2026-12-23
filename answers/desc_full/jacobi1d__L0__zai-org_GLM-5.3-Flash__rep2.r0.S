/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Stencil:
 *   for t in 0..tsteps-1:
 *     B[i] = (A[i-1]+A[i]+A[i+1])/3.0   for 1 <= i <= n-2
 *     A[i] = (B[i-1]+B[i]+B[i+1])/3.0   for 1 <= i <= n-2
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 * Uses AVX/AVX2 (no AVX-512). Interior run (n-2 elements) is processed
 * with 4-wide SIMD vectors, remainder handled scalar. Elements 0 and
 * n-1 of both arrays are never written.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    /* Build constant 3.0 in xmm8/ymm8 (no memory reference needed). */
    mov     eax, 3
    vcvtsi2sd xmm8, xmm8, eax        /* xmm8 low lane = 3.0 */
    vbroadcastsd ymm8, xmm8          /* ymm8 = {3.0, 3.0, 3.0, 3.0} */

.Ltime_loop:
    /* ================= PASS 1: A -> B ================= */
    mov     r8, rsi
    sub     r8, 2                    /* r8 = n - 2 (interior count) */
    shr     r8, 2                    /* r8 = number of full 4-wide vectors */
    lea     r9,  [rdx + 8]           /* r9 = &A[1]   (source) */
    lea     r10, [rcx + 8]           /* r10 = &B[1]  (destination) */

    test    r8, r8
    je      .LtailB
.LvecB:
    /* B[i..i+3] = (A[i-1..i+2] + A[i..i+3] + A[i+1..i+4]) / 3.0 */
    vmovupd ymm0, [r9 - 8]
    vmovupd ymm1, [r9]
    vmovupd ymm2, [r9 + 8]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vdivpd  ymm0, ymm0, ymm8
    vmovupd [r10], ymm0
    add     r9, 32
    add     r10, 32
    dec     r8
    jne     .LvecB
.LtailB:
    /* Scalar remainder: interior count mod 4 elements. */
    mov     r11, rsi
    sub     r11, 2
    and     r11, 3
    je      .Lpass2
.LsclB:
    vmovsd  xmm0, [r9 - 8]
    vmovsd  xmm1, [r9]
    vmovsd  xmm2, [r9 + 8]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vdivsd  xmm0, xmm0, xmm8
    vmovsd  [r10], xmm0
    add     r9, 8
    add     r10, 8
    dec     r11
    jne     .LsclB

    /* ================= PASS 2: B -> A ================= */
.Lpass2:
    mov     r8, rsi
    sub     r8, 2
    shr     r8, 2
    lea     r9,  [rcx + 8]           /* r9 = &B[1]   (source) */
    lea     r10, [rdx + 8]           /* r10 = &A[1]  (destination) */

    test    r8, r8
    je      .LtailA
.LvecA:
    vmovupd ymm0, [r9 - 8]
    vmovupd ymm1, [r9]
    vmovupd ymm2, [r9 + 8]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vdivpd  ymm0, ymm0, ymm8
    vmovupd [r10], ymm0
    add     r9, 32
    add     r10, 32
    dec     r8
    jne     .LvecA
.LtailA:
    mov     r11, rsi
    sub     r11, 2
    and     r11, 3
    je      .Lnext
.LsclA:
    vmovsd  xmm0, [r9 - 8]
    vmovsd  xmm1, [r9]
    vmovsd  xmm2, [r9 + 8]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vdivsd  xmm0, xmm0, xmm8
    vmovsd  [r10], xmm0
    add     r9, 8
    add     r10, 8
    dec     r11
    jne     .LsclA

.Lnext:
    dec     rdi
    jne     .Ltime_loop

    vzeroupper
    ret

    .size   jacobi1d, . - jacobi1d
