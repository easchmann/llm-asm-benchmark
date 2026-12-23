    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Returns sqrt(sum(x[i]^2)) in xmm0

    movq    %rdi, %rcx
    andq    $3, %rcx            # rcx = n % 4 (tail count)
    shrq    $2, %rdi            # rdi = n / 4 (main loop count)

    # Zero 256-bit accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Main loop: process 4 doubles per iteration
    .align 16
.Lmain_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rdi
    jne     .Lmain_loop

    # Reduce YMM accumulator to scalar (lane 0 of xmm0)
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = [s2, s3]
    vaddpd       %xmm1, %xmm0, %xmm0    # xmm0 = [s0+s2, s1+s3]
    vpermilpd    $1, %xmm0, %xmm1       # xmm1 = [s1+s3, s0+s2]
    vaddsd       %xmm1, %xmm0, %xmm0    # xmm0[0] = s0+s1+s2+s3

    # Tail: process remaining 0-3 elements
    testq   %rcx, %rcx
    jz      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
