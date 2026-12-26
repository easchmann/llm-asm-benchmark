    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y

    movq    %rdi, %r8           # r8 = n (preserve for later use)

    # Initialize 4 accumulators (process 16 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0  # sum0
    vxorpd  %ymm1, %ymm1, %ymm1  # sum1
    vxorpd  %ymm2, %ymm2, %ymm2  # sum2
    vxorpd  %ymm3, %ymm3, %ymm3  # sum3

    movq    %rdi, %rcx          # rcx = n
    shrq    $4, %rcx            # rcx = n / 16 (number of full 16-wide blocks)
    jz      .L_tail_start       # if n < 16, skip vector loop entirely

.L_loop:
    # Load 16 doubles from x
    vmovupd (%rsi), %ymm8         # x[i..i+3]
    vmovupd 32(%rsi), %ymm9       # x[i+4..i+7]
    vmovupd 64(%rsi), %ymm10      # x[i+8..i+11]
    vmovupd 96(%rsi), %ymm11      # x[i+12..i+15]

    # Load 16 doubles from y and accumulate
    vfmadd231pd (%rdx), %ymm8, %ymm0
    vfmadd231pd 32(%rdx), %ymm9, %ymm1
    vfmadd231pd 64(%rdx), %ymm10, %ymm2
    vfmadd231pd 96(%rdx), %ymm11, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .L_loop

.L_tail_start:
    # Combine vector accumulators: sum0 += sum1 + sum2 + sum3
    vaddpd  %ymm1, %ymm0, %ymm0    # sum0 += sum1
    vaddpd  %ymm3, %ymm2, %ymm2    # sum2 += sum3
    vaddpd  %ymm2, %ymm0, %ymm0    # sum0 (now 4 lanes)

    # Horizontal reduction of ymm0 → xmm result
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits of ymm0
    vaddpd   %xmm1, %xmm0, %xmm0    # add high + low
    # xmm0 now has [a0+a2, a1+a3] (roughly) in 2 doubles
    movhlps  %xmm0, %xmm1           # xmm1 = high double of xmm0
    addsd    %xmm1, %xmm0           # xmm0[0] = full sum so far

    # Process remaining elements (n % 16 of them)
    andq    $15, %r8               # r8 = n % 16
    jz      .L_done

.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vfmadd231sd (%rdx), %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .L_scalar_loop

.L_done:
    vzeroupper
    ret
