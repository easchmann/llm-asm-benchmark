/*
 * axpy: y = a*x + y
 * System V AMD64 ABI:
 *   RDI = n (long)
 *   XMM0 = a (double)
 *   RSI = x (const double *)
 *   RDX = y (double *)
 * Returns: void
 *
 * Uses AVX2 (256-bit YMM) for the vectorized loop,
 * falls back to SSE2 (128-bit XMM) for the tail.
 */
.section .text
.global axpy
.type axpy, @function
.align 16

axpy:
    /* Quick exit if n <= 0 */
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Broadcast scalar 'a' to all lanes of XMM0 and YMM0 */
    vbroadcastsd    %xmm0, %xmm0    /* Broadcast to low 64 bits of XMM0, zero upper */
    vbroadcastsd    %xmm0, %ymm0    /* Broadcast XMM0 to all 4 lanes of YMM0 */

    /* Number of elements processed per AVX2 iteration = 4 */
    movq    %rdi, %rax
    shrq    $2, %rax          /* rax = n / 4 */
    testq   %rax, %rax
    je      .Ltail_sse        /* n < 4, skip AVX2 loop */

.Lvec_loop:
    vmovupd (%rsi), %ymm1          /* load 4 x[i] */
    vfmadd231pd  (%rdx), %ymm0, %ymm1  /* ymm1 = a*x + y */
    vmovupd %ymm1, (%rdx)          /* store 4 y[i] */

    addq    $32, %rsi              /* x += 4*8 */
    addq    $32, %rdx              /* y += 4*8 */
    decq    %rax
    jne     .Lvec_loop

    /* Remainder elements (n % 4) */
    andq    $3, %rdi
    jz      .Lreturn

.Ltail_sse:
    /* Process up to 2 elements with SSE (128-bit) */
    cmpq    $2, %rdi
    jb      .Ltail_scalar

    vmovupd (%rsi), %xmm1          /* load 2 x[i] */
    vfmadd231pd  (%rdx), %xmm0, %xmm1  /* xmm1 = a*x + y */
    vmovupd %xmm1, (%rdx)          /* store 2 y[i] */

    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi

.Ltail_scalar:
    /* Process final single element if needed */
    testq   %rdi, %rdi
    jz      .Lreturn

    vmovsd  (%rsi), %xmm1          /* load x[i] */
    vfmadd231sd (%rdx), %xmm0, %xmm1   /* xmm1 = a*x + y */
    vmovsd  %xmm1, (%rdx)          /* store y[i] */

.Lreturn:
    vzeroupper                     /* clean upper YMM state for ABI */
    ret

.size axpy, .-axpy
