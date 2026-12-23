/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n   (at least 1)
 *   rsi = x
 *   rdx = y
 *   return value in xmm0
 *
 * Uses AVX (256-bit) for the bulk of the loop, SSE-width (128-bit)
 * vectors for multiples of 4, and scalar double arithmetic for the
 * remainder. No FMA3, no AVX-512, no external calls.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* Zero the two 256-bit accumulators. */
    vxorpd  %ymm0, %ymm0, %ymm0         /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1         /* acc1 */
    movq    %rdi, %rax                  /* remaining element count */

    /* ---- main loop: 8 doubles per iteration (two ymm chunks) ---- */
    .p2align 4
.L8:
    cmpq    $8, %rax
    jb      .L4
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm2
    vmulpd  32(%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rax
    jnz     .L8                         /* if 0 fall through (cmp fails -> .L4 path) */

    /* ---- medium loop: 4 doubles per iteration (one xmm chunk) ---- */
.L4:
    cmpq    $4, %rax
    jb      .Ltail
    vmovupd (%rsi), %xmm2
    vmulpd  (%rdx), %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .L4

    /* ---- tail loop: 1 double per iteration ---- */
.Ltail:
    testq   %rax, %rax
    jz      .Ldone
.Ltailloop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltailloop

    /* ---- horizontal reduction of the four accumulator lanes ---- */
.Ldone:
    vaddpd  %ymm1, %ymm0, %ymm0         /* combine acc1 into acc0 */
    vextractf128 $1, %ymm0, %xmm1       /* xmm1 = lanes 2,3 */
    vaddpd  %xmm1, %xmm0, %xmm0         /* lane0 = s0+s2, lane1 = s1+s3 */
    vhaddpd %xmm0, %xmm0, %xmm0         /* lane0 = total sum */
    ret

    .size   dot, .-dot
