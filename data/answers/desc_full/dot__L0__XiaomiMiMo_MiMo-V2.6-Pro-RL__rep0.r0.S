    .text
    .p2align 4
    .globl  dot
    .type   dot, @function
dot:
    /* System V ABI: rdi = n, rsi = x, rdx = y, returns double in xmm0 */
    /* n >= 1 at runtime; no alignment of x or y is assumed              */

    movq    %rdi, %rcx
    shrq    $4, %rcx            /* number of 16-element blocks           */
    movq    %rdi, %r8
    andq    $15, %r8            /* number of leftover elements (0..15)   */

    /* four independent accumulators, 4 doubles each: hides add latency  */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lloop16:
    vmovupd 0(%rsi),   %ymm4
    vmovupd 32(%rsi),  %ymm5
    vmovupd 64(%rsi),  %ymm6
    vmovupd 96(%rsi),  %ymm7
    vmulpd  0(%rdx),   %ymm4, %ymm4
    vmulpd  32(%rdx),  %ymm5, %ymm5
    vmulpd  64(%rdx),  %ymm6, %ymm6
    vmulpd  96(%rdx),  %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jne     .Lloop16

.Ltail:
    cmpq    $4, %r8
    jl      .Ltail2
.Lloop4:                        /* leftovers in chunks of 4 doubles      */
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8
    cmpq    $4, %r8
    jge     .Lloop4

.Ltail2:
    cmpq    $2, %r8
    jl      .Ltail1
    vmovupd (%rsi), %xmm4       /* 2 leftovers                           */
    vmulpd  (%rdx), %xmm4, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %r8

.Ltail1:
    testq   %r8, %r8
    je      .Lsum
    vmovsd  (%rsi), %xmm4       /* last leftover                         */
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.Lsum:                          /* horizontal reduction of the 4 lanes   */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    vzeroupper
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
