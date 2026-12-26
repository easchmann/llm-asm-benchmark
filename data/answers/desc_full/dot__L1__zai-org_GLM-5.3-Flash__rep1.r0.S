# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0
# Uses AVX (256-bit) vector loop, then AVX 128-bit, then scalar SSE2 tail.

    .text
    .globl  dot
    .type   dot, @function

dot:
    # ---- zero accumulators (VEX-128/256 form zeroes full register) ----
    vxorpd  %ymm0, %ymm0, %ymm0         # ymm0 : accumulator 0 (result)
    vxorpd  %ymm5, %ymm5, %ymm5         # ymm5 : accumulator 1

    # ---- main loop: 8 doubles (2 x 256-bit) per iteration ----
    cmp     $8, %rdi
    jb      .Lrem4

.Lloop8:
    vmovupd  (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd  (%rdx), %ymm3
    vmovupd 32(%rdx), %ymm4
    vmulpd   %ymm3, %ymm1, %ymm1        # x * y
    vmulpd   %ymm4, %ymm2, %ymm2
    vaddpd   %ymm1, %ymm0, %ymm0        # accumulate
    vaddpd   %ymm2, %ymm5, %ymm5
    add      $64, %rsi
    add      $64, %rdx
    sub      $8, %rdi
    cmp      $8, %rdi
    jae      .Lloop8

    # merge accumulator 1 into accumulator 0
    vaddpd   %ymm5, %ymm0, %ymm0
    vxorpd   %ymm5, %ymm5, %ymm5

    # ---- secondary loop: 4 doubles (1 x 256-bit) per iteration ----
.Lrem4:
    cmp     $4, %rdi
    jb      .Lscalar

.Lloop4:
    vmovupd  (%rsi), %ymm1
    vmovupd  (%rdx), %ymm2
    vmulpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    add      $32, %rsi
    add      $32, %rdx
    sub      $4, %rdi
    cmp      $4, %rdi
    jae      .Lloop4

    # ---- scalar tail: one double per iteration (SSE2) ----
.Lscalar:
    test    %rdi, %rdi
    jz      .Ldone

.Lloop1:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop1

.Ldone:
    # xmm0 already holds the result (upper ymm bits were zeroed at start)
    vzeroupper
    ret

    .size   dot, .-dot
