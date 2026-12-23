    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)
    # return sqrt(sum_{i=0}^{n-1} x[i]*x[i]) in xmm0

    vxorpd  %xmm0, %xmm0, %xmm0        # scalar accumulator s = 0.0

    cmpq    $8, %rdi
    jb      .Ltail                       # n < 8: scalar-only path

    # Vector path: 8 doubles per iteration using two ymm accumulators
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2

    movq    %rdi, %rcx
    shrq    $3, %rcx                     # rcx = n / 8
    andq    $7, %rdi                     # rdi = n % 8 (tail count)

.Lvec_loop:
    vmovupd (%rsi), %ymm3
    vmovupd 32(%rsi), %ymm4

    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm4, %ymm4

    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $64, %rsi
    decq    %rcx
    jnz     .Lvec_loop

    # Full horizontal reduction of ymm1 + ymm2 into a scalar
    vaddpd      %ymm2, %ymm1, %ymm1          # ymm1 = per-lane totals (4 lanes)
    vextractf128 $1, %ymm1, %xmm3             # xmm3 = high 2 lanes
    vaddpd      %xmm3, %xmm1, %xmm1           # xmm1 = [a+c, b+d]
    vunpckhpd   %xmm1, %xmm1, %xmm3           # xmm3 = [b+d, b+d]
    vaddsd      %xmm3, %xmm1, %xmm1           # xmm1[0] = a+b+c+d
    vaddsd      %xmm1, %xmm0, %xmm0           # s += vector sum

    vzeroupper

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

.Lsc_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lsc_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
