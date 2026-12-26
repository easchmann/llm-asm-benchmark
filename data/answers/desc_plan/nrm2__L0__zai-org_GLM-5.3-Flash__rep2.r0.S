# double nrm2(long n, const double *x)
# System V AMD64, GNU assembler, AT&T syntax.
# n in %rdi (>= 1), x in %rsi. Returns sqrt(sum x[i]^2) in %xmm0.
# Uses AVX (YMM) for the main loop plus SSE2 scalar for tail. No AVX-512, no FMA
# (uses vmulpd/vaddpd, which are plain AVX encodings).

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # Accumulators: 4 x YMM, each holding 4 lane sums. Zero them once; the
    # reduction is deferred to the end, so the lanes stay independent.
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # ---------------- main loop: 16 doubles per iteration ----------------
.Lmain:
    cmpq    $16, %rdi
    jb      .Ltail4
    vmovupd    (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4      # x*x
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0      # acc0 += x*x
    vaddpd  %ymm5, %ymm1, %ymm1      # acc1 += x*x
    vaddpd  %ymm6, %ymm2, %ymm2      # acc2 += x*x
    vaddpd  %ymm7, %ymm3, %ymm3      # acc3 += x*x
    addq    $128, %rsi               # advance pointer by 16 doubles
    subq    $16, %rdi                # 16 elements consumed
    jmp     .Lmain

    # ---------------- tail loop: 4 doubles per iteration ----------------
.Ltail4:
    cmpq    $4, %rdi
    jb      .Ltail1
    vmovupd    (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Ltail4

    # ---------------- scalar tail: 1 double per iteration ----------------
.Ltail1:
    testq   %rdi, %rdi
    je      .Lreduce
    movsd      (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rsi
    subq    $1, %rdi
    jmp     .Ltail1

    # ---------------- reduction and sqrt ----------------
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0      # fold accumulators, lane-wise
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1    # upper 128 bits of the 256-bit sum
    vaddpd  %xmm1, %xmm0, %xmm0      # now lanes: (0+2), (1+3)
    vpermilpd $1, %xmm0, %xmm1       # get high lane into low position
    vaddsd  %xmm1, %xmm0, %xmm0      # total scalar sum s
    sqrtsd  %xmm0, %xmm0             # sqrt(s)
    vzeroupper                       # clear upper YMM halves before returning
    ret
    .size nrm2, .-nrm2
