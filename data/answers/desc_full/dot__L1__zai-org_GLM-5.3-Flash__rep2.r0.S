/* dot: double dot(long n, const double *x, const double *y)
 * System V AMD64: n = rdi, x = rsi, y = rdx, return in xmm0.
 * Vector body: AVX (non-FMA), remainder: SSE2 scalar.
 */
    .text
    .globl  dot
    .type   dot, @function
dot:
    /* xmm0 = scalar accumulator (for the remainder), initialized to 0 */
    xorpd   %xmm0, %xmm0
    /* ymm4 = vector accumulator (lane-summed later), initialized to 0 */
    vxorpd  %ymm4, %ymm4, %ymm4

    /* number of full 4-element blocks: n / 4 */
    movq    %rdi, %rcx
    shr     $2, %rcx

    .p2align 4
    /* ---- AVX main loop: 4 doubles per iteration ---- */
1:  test    %rcx, %rcx
    je      2f
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jmp     1b

    /* ---- SSE2 scalar tail: 1 double per iteration ---- */
2:  and     $3, %rdi
    jz      4f
    .p2align 4
3:  movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     3b

    /* ---- horizontal reduction of ymm4 ---- */
4:  vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4        /* x[0]+x[2], x[1]+x[3] in low lane */
    vunpckhpd %xmm4, %xmm4, %xmm1      /* high element into low */
    addsd   %xmm1, %xmm4               /* 4-way sum in low dword of ymm4 */
    addsd   %xmm4, %xmm0               /* add tail sum */
    vmovsd  %xmm0, %xmm0               /* result in xmm0 */

    vzeroupper
    ret
    .size   dot, .-dot
