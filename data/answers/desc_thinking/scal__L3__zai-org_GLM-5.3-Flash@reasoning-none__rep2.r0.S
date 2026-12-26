/*
 * void scal(long n, double a, double *x)
 *
 * Multiply every element of x by a, in place.
 *
 * System V AMD64 calling convention (GNU as, AT&T syntax, Linux/ELF):
 *   %rdi  = n        (n >= 1)
 *   %xmm0 = a
 *   %rsi  = x        (pointer to n packed doubles, may be unaligned)
 *
 * Implementation notes:
 *   - Uses only SSE2/AVX encodings (no AVX-512, no instructions that
 *     require AVX2), therefore it runs on any AVX-capable CPU.
 *   - All accesses use unaligned forms (vmovupd/vmovsd), so no
 *     alignment assumptions are made about x.
 *   - Processes 8 doubles per iteration with two 256-bit blocks,
 *     then a leftover block of 4, then the last (n % 4) doubles
 *     with scalar SSE-style operations (AVX-encoded to avoid
 *     SSE/AVX transition stalls).  Fully handles any runtime n.
 *   - Leaf function: no calls, no stack frame, red zone untouched.
 */

    .text
    .p2align 4
    .globl scal
    .type scal, @function

scal:
    /* Build ymm0 = { a, a, a, a } using only AVX instructions.     */
    vpermilpd   $0, %xmm0, %xmm0         /* xmm0 = { a, a }         */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = { a, a, a, a }   */

    movq    %rdi, %rcx                   /* rcx = n                 */
    shrq    $3, %rcx                     /* rcx = number of 8-blocks */
    jz      .Lblock4

    /* ---- main loop: 8 doubles per iteration ---------------------- */
.Lloop8:
    vmovupd (%rsi), %ymm1                /* load x[i..i+3]          */
    vmulpd  %ymm0, %ymm1, %ymm1          /* x[i..i+3] *= a          */
    vmovupd %ymm1, (%rsi)                /* store back              */
    vmovupd 32(%rsi), %ymm2              /* load x[i+4..i+7]        */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, 32(%rsi)
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lloop8

.Lblock4:
    /* ---- leftover block of 4 doubles (if n % 8 >= 4) ------------- */
    testq   $4, %rdi                     /* bit 2 of n (rdi intact) */
    jz      .Ltail
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi

.Ltail:
    /* ---- scalar loop for the final n % 4 doubles ----------------- */
    andq    $3, %rdi                     /* tail count = n % 4      */
    jz      .Ldone
.Lloop1:
    vmovsd  (%rsi), %xmm1                /* load one double         */
    vmulsd  %xmm0, %xmm1, %xmm1          /* *= a                    */
    vmovsd  %xmm1, (%rsi)                /* store back              */
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop1

.Ldone:
    vzeroupper                           /* clear dirty upper ymm   */
    ret

    .size scal, .-scal

/* Mark stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
