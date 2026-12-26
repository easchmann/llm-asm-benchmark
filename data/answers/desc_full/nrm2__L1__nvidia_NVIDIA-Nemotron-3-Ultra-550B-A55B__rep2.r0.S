.section .text
.global nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)
    # Returns double in xmm0

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    movq    %rdi, %rcx                # rcx = element counter
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator 0 (low)
    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator 1 (high)

    cmpq    $8, %rcx
    jl      .Lremainder

.Lvector_loop:
    # Load 8 doubles (64 bytes) via two 256-bit loads
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3

    # Square and accumulate
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $64, %rsi                 # advance pointer by 8 doubles
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .Lvector_loop

    # Horizontal reduction of the two YMM accumulators into xmm0
    vextractf128 $1, %ymm0, %xmm2     # high 128 bits of ymm0
    vaddpd       %xmm2, %xmm0, %xmm0  # xmm0 = sum(ymm0)

    vextractf128 $1, %ymm1, %xmm2     # high 128 bits of ymm1
    vaddpd       %xmm2, %xmm1, %xmm1  # xmm1 = sum(ymm1)

    vaddpd       %xmm1, %xmm0, %xmm0  # xmm0 = total sum so far

    # Final horizontal add within xmm0: [a,b,c,d] -> [a+b+c+d, ...]
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

.Lremainder:
    testq   %rcx, %rcx
    jz      .Lsqrt

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq   $8, %rsi
    decq   %rcx
    jnz    .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
