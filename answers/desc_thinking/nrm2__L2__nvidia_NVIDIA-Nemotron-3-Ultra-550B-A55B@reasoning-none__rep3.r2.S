    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # n in %rdi, x in %rsi
    # Return double in %xmm0

    vxorpd  %ymm0, %ymm0, %ymm0          # zero accumulator
    vxorpd  %ymm1, %ymm1, %ymm1          # zero accumulator

    testq   %rdi, %rdi
    jle     .Ldone                        # n <= 0 (should not happen per spec, but safe)

    movq    %rdi, %rcx
    shrq    $3, %rcx                      # rcx = n / 8 (number of 8-double chunks)
    jz      .Ltail_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm2                 # load 4 doubles
    vfmadd231pd %ymm2, %ymm2, %ymm0       # acc0 += x*x
    vmovupd 32(%rsi), %ymm3               # load next 4 doubles
    vfmadd231pd %ymm3, %ymm3, %ymm1       # acc1 += x*x
    addq    $64, %rsi                     # advance pointer by 8 doubles * 8 bytes = 64 bytes
    decq    %rcx
    jnz     .Lvector_loop

    vaddpd  %ymm1, %ymm0, %ymm0           # combine two accumulators

.Ltail_loop:
    # process remaining elements (0 to 7) using scalar code
    # remaining count = n % 8
    movq    %rdi, %rcx
    andq    $7, %rcx
    jz      .Lhorizontal_sum

    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  8(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  16(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  24(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  32(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  40(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  48(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    decq    %rcx
    jz      .Lhorizontal_sum

    vmovsd  56(%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lhorizontal_sum:
    # Sum all 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0           # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0           # horizontal add within 128-bit
    vsqrtsd %xmm0, %xmm0, %xmm0           # sqrt
    ret

.Ldone:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
