# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx; result (double) in xmm0.
# AVX implementation: 8 vector accumulators of 4 doubles each (32 doubles/iter),
# then tail handling for 8-wide, 4-wide and scalar leftovers, then horizontal sum.

    .text
    .globl dot
    .type  dot, @function
dot:
    # Zero the eight vector accumulators (ymm0..ymm7)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    # Zero the tail accumulator (ymm8 low lane will accumulate remainder)
    vxorpd  %ymm8, %ymm8, %ymm8

    cmp     $32, %rdi
    jb      .Ltail8

.Lmain_loop:
    vmovupd    0(%rsi),  %ymm9
    vmulpd     0(%rdx),  %ymm9,  %ymm9
    vaddpd     %ymm9,    %ymm0,  %ymm0

    vmovupd    32(%rsi), %ymm9
    vmulpd     32(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,    %ymm1,  %ymm1

    vmovupd    64(%rsi), %ymm9
    vmulpd     64(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,    %ymm2,  %ymm2

    vmovupd    96(%rsi), %ymm9
    vmulpd     96(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,    %ymm3,  %ymm3

    vmovupd    128(%rsi), %ymm9
    vmulpd     128(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,     %ymm4,  %ymm4

    vmovupd    160(%rsi), %ymm9
    vmulpd     160(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,     %ymm5,  %ymm5

    vmovupd    192(%rsi), %ymm9
    vmulpd     192(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,     %ymm6,  %ymm6

    vmovupd    224(%rsi), %ymm9
    vmulpd     224(%rdx), %ymm9,  %ymm9
    vaddpd     %ymm9,     %ymm7,  %ymm7

    add     $256, %rsi
    add     $256, %rdx
    sub     $32,  %rdi
    cmp     $32,  %rdi
    jae     .Lmain_loop

.Ltail8:
    cmp     $8, %rdi
    jb      .Ltail4
    vmovupd (%rsi), %ymm9
    vmulpd  (%rdx), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    add     $64, %rsi
    add     $64, %rdx
    sub     $8,  %rdi
    jmp     .Ltail8

.Ltail4:
    cmp     $4, %rdi
    jb      .Ltail1
    vmovupd (%rsi), %xmm9
    vmulpd  (%rdx), %xmm9, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    add     $32, %rsi
    add     $32, %rdx
    sub     $4,  %rdi

.Ltail1:
    test    %rdi, %rdi
    jz      .Lhsum
.Ltail1_loop:
    vmovsd  (%rsi), %xmm9
    vmulsd  (%rdx), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail1_loop

.Lhsum:
    # Pairwise combine the eight accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Reduce the 4 doubles in ymm0 to a single scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = high double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add the scalar tail sum
    vaddsd  %xmm8, %xmm0, %xmm0

    vzeroupper
    ret
.Lend_dot:
    .size dot, .Lend_dot-dot
