/* axpy: y[i] = a * x[i] + y[i] for i = 0 .. n-1
 *
 * System V AMD64 argument passing:
 *   n (long)   -> rdi
 *   a (double) -> xmm0
 *   x (ptr)    -> rsi
 *   y (ptr)    -> rdx
 * (Note: 'a' is SSE-class and does not consume an integer register slot,
 *  so y arrives in rdx, not rcx.)
 */
    .text
    .globl axpy
    .type  axpy, @function
axpy:
    /* Broadcast a into ymm1: vbroadcastsd with xmm source (AVX2).
     * AT&T syntax: source first, destination last. */
    vbroadcastsd %xmm0, %ymm1

    /* q = n / 4  (number of 4-element vector iterations) */
    movq   %rdi, %r8
    andq   $-4, %r8
    shrq   $2, %r8

    /* t = n & 3 (scalar tail count), kept in rdi */
    andq   $3, %rdi

    /* Phase A: main vector loop, 4 doubles per iteration */
    testq  %r8, %r8
    je     .Ltail
.Lvec_loop:
    vmovupd (%rsi), %ymm2           /* load 4 x elements              */
    vmulpd  %ymm1, %ymm2, %ymm2     /* a * x[i..i+3]                  */
    vmovupd (%rdx), %ymm3           /* load 4 y elements              */
    vaddpd  %ymm2, %ymm3, %ymm3     /* a*x + y (matches C rounding)   */
    vmovupd %ymm3, (%rdx)           /* store 4 y elements             */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r8
    jne     .Lvec_loop

.Ltail:
    /* Phase B: scalar tail loop, t = 0..3 iterations */
    testq  %rdi, %rdi
    je     .Ldone
.Ls_loop:
    vmovsd  (%rsi), %xmm2           /* load x[i]                      */
    vmulsd  %xmm0, %xmm2, %xmm2     /* a * x[i]                       */
    vmovsd  (%rdx), %xmm3           /* load y[i]                      */
    vaddsd  %xmm2, %xmm3, %xmm3     /* a*x[i] + y[i]                  */
    vmovsd  %xmm3, (%rdx)           /* store y[i]                     */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ls_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
