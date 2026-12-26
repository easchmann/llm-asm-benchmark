    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator 1
    movq    %rdi, %rcx              # element counter

    # ---- main loop: 8 doubles per iteration ----
    cmpq    $8, %rcx
    jb      .Ltail4
.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2     # squares
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     .Lloop8

    # ---- tail: one 4-wide step if at least 4 remain ----
.Ltail4:
    cmpq    $4, %rcx
    jb      .Ltail1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rcx

    # ---- tail: remaining 0..3 scalars ----
.Ltail1:
    testq   %rcx, %rcx
    jz      .Lreduce
.Lloop1:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # accumulate in low lane
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lloop1

    # ---- horizontal reduction of ymm0+ymm1 -> xmm0 (low) ----
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 low lanes hold the two partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # total sum of squares in xmm0 low lane
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt -> return value in xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
