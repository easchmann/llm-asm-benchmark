    .text
    .globl spark_cfldt
    .p2align 4
    .type   spark_cfldt, @function
spark_cfldt:
    # System V AMD64 ABI:
    #   %rdi = n
    #   %rsi = q
    #   %xmm0 = dx
    #   %xmm1 = cfl
    # Return in %xmm0

    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save dx and cfl to local XMMs
    movsd   %xmm0, %xmm2      # dx
    movsd   %xmm1, %xmm3      # cfl

    # Compute inv_dx = 1.0 / dx
    movsd   $1.0, %xmm0
    divsd   %xmm2, %xmm0      # xmm0 = inv_dx

    # Sign mask for absolute value: 0x8000000000000000
    movabsq $0x8000000000000000, %r15
    movq    %r15, %xmm1       # xmm1 = sign_mask

    # n and q pointer
    movq    %rdi, %r12        # r12 = n (loop counter, will decrement)
    movq    %rsi, %r13        # r13 = q

    # max_rate = 0.0
    xorpd   %xmm4             # xmm4 = max_rate

    # If n == 0, we'd skip, but n >= 1 per spec.

.Lloop:
    testq   %r12, %r12
    jz      .Lend_loop

    # i = r12 - 1
    decq    %r12              # r12 = i (0-based, from n-1 down to 0)

    # Compute q + i * 56
    imulq   $7, %r12, %r14    # r14 = i * 7
    shlq    $3, %r14           # r14 = i * 56
    leaq    (%r13,%r14), %r14  # r14 = q + i*56

    # Load:
    #   rho   = q[7*i+0]  offset 0
    #   vx    = q[7*i+1]  offset 8
    #   P     = q[7*i+4]  offset 32
    #   gamma = q[7*i+5]  offset 40
    movsd   (%r14), %xmm5       # xmm5 = rho
    movsd   8(%r14), %xmm6      # xmm6 = vx
    movsd   32(%r14), %xmm7     # xmm7 = P
    movsd   40(%r14), %xmm8     # xmm8 = gamma

    # abs(vx) = vx & ~sign_mask
    # sign_mask = 0x8000000000000000
    # ~sign_mask = 0x7FFFFFFFFFFFFFFF
    # We have sign_mask in xmm1. andnpd xmm1, xmm6 clears the sign bit.
    andnpd  %xmm1, %xmm6        # xmm6 = |vx|

    # sound_speed = sqrt(gamma * P / rho)
    mulsd   %xmm7, %xmm8        # xmm8 = gamma * P
    divsd   %xmm5, %xmm8        # xmm8 = (gamma*P)/rho
    sqrtsd  %xmm8, %xmm8        # xmm8 = sound_speed

    # rate = (|vx| + sound_speed) * inv_dx
    addsd   %xmm8, %xmm6        # xmm6 = |vx| + sound_speed
    mulsd   %xmm0, %xmm6        # xmm6 = rate

    # max_rate = max(max_rate, rate)
    maxsd   %xmm6, %xmm4        # xmm4 = max(xmm4, xmm6)

    jmp     .Lloop

.Lend_loop:
    # xmm4 = max_rate
    # If max_rate == 0 (or < 0, but it should be >= 0), return DBL_MAX
    # Else return cfl / max_rate

    ucomisd $0.0, %xmm4
    jp      .Lreturn_dbl_max   # NaN case (shouldn't happen with valid inputs)
    jz      .Lreturn_dbl_max   # max_rate == 0

    # result = cfl / max_rate
    divsd   %xmm4, %xmm3       # xmm3 = cfl / max_rate
    movsd   %xmm3, %xmm0
    jmp     .Lexit

.Lreturn_dbl_max:
    movabsq $0x7FEFFFFFFFFFFFFF, %r15
    movq    %r15, %xmm0

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size   spark_cfldt, .-spark_cfldt
