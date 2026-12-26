/* dot.S - double dot(long n, const double *x, const double *y)
 *
 * GNU as, AT&T syntax, x86-64 System V.
 * Uses AVX (no FMA, no AVX-512). Four independent 256-bit accumulators
 * hide add latency, followed by a 4-wide loop, then a horizontal
 * reduction, then a scalar tail added to the final scalar sum.
 *
 * rdi = n, rsi = x, rdx = y. Result returned in xmm0.
 */

    .text
    .globl dot
    .type dot, @function

dot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx              /* rcx = n rounded down to multiple of 16 */
.Lloop16:
    cmpq    %rcx, %rax
    jae     .Lloop16_done
    vmovupd   0(%rsi,%rax,8), %ymm4
    vmovupd  32(%rsi,%rax,8), %ymm5
    vmovupd  64(%rsi,%rax,8), %ymm6
    vmovupd  96(%rsi,%rax,8), %ymm7
    vmulpd    0(%rdx,%rax,8), %ymm4, %ymm4
    vmulpd   32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd   64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd   96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    jmp     .Lloop16
.Lloop16_done:

    /* ---- 4-wide loop ---- */
    movq    %rdi, %rcx
    andq    $-4, %rcx
.Lloop4:
    cmpq    %rcx, %rax
    jae     .Lloop4_done
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lloop4
.Lloop4_done:

    /* ---- horizontal reduction of the vector accumulators ---- */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0     /* ymm0 holds 4 partial sums */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0     /* 2 partial sums */
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0     /* scalar sum in xmm0 */

    /* ---- scalar tail: remaining 0..3 elements ---- */
.Lloop1:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Lloop1

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
