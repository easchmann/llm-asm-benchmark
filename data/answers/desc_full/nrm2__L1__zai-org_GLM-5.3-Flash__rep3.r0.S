# double nrm2(long n, const double *x)
# Computes sqrt(sum(x[i]^2)) using AVX (4 doubles per iteration),
# with a scalar tail loop for the remaining n % 4 elements.

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    vxorpd  %ymm1, %ymm1, %ymm1        # acc = 0 (4-wide accumulator)

    # --- vector main loop: 4 doubles per iteration ---
    cmpq    $4, %rdi
    jb      .Lscalar_setup

.Lvec_loop:
    vmovupd (%rsi), %ymm0              # load 4 doubles (unaligned OK)
    vmulpd  %ymm0, %ymm0, %ymm0        # square them
    vaddpd  %ymm0, %ymm1, %ymm1        # acc += squares
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvec_loop

.Lscalar_setup:
    testq   %rdi, %rdi
    je      .Lreduce

    # --- scalar tail loop: remaining 1..3 elements ---
    vmovsd  (%rsi), %xmm0              # clear upper garbage safely each iter
.Ltail_loop:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0        # x*x
    vaddsd  %xmm0, %xmm1, %xmm1        # acc(_lane0) += x*x
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltail_loop

.Lreduce:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm1, %xmm2      # xmm2 = high two lanes
    vaddpd  %xmm2, %xmm1, %xmm1        # lane0 = (a0+a1) + (a2+a3)
    vhaddpd %xmm1, %xmm1, %xmm1        # lane0 = full sum

    # square root
    vsqrtsd %xmm1, %xmm1, %xmm0        # xmm0 = sqrt(sum of squares)

    vzeroupper
    ret

    .size   nrm2, .-nrm2
