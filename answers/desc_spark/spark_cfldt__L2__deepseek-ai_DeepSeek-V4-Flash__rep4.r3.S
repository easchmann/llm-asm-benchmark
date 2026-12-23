    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   xmm0 = dx
    #   xmm1 = cfl
    #
    # Registers:
    #   rcx = loop counter
    #   r8  = q pointer
    #   xmm2 = cfl / dx
    #   xmm3 = running max of cfl/dx * s
    #   xmm4 = 0.0 / absolute value mask
    #   xmm5, xmm6, xmm7 = temporaries

    push   %rbx
    mov    %rdi, %rcx           # rcx = n
    mov    %rsi, %r8            # r8 = q

    # Compute cfl / dx
    vdivsd %xmm0, %xmm1, %xmm2  # xmm2 = cfl / dx

    vxorpd %xmm3, %xmm3, %xmm3  # R* = 0.0

    test   %rcx, %rcx
    jle    .Ldone

    # Load absolute value mask (0x7FFFFFFFFFFFFFFF)
    movabs $0x7FFFFFFFFFFFFFFF, %rax
    movq   %rax, %xmm4

.Lloop:
    # Load density, u, pressure, gamma
    movsd  (%r8), %xmm5         # rho
    movsd  8(%r8), %xmm6        # u
    movsd  32(%r8), %xmm7       # p
    movsd  40(%r8), %xmm0       # gamma

    # a^2 = gamma * p / rho
    vmulsd %xmm7, %xmm0, %xmm0  # gamma * p
    vdivsd %xmm5, %xmm0, %xmm0  # a^2
    vsqrtsd %xmm0, %xmm0, %xmm0 # a

    # s = |u| + a
    vandpd %xmm4, %xmm6, %xmm6  # |u|
    vaddsd %xmm0, %xmm6, %xmm0  # s

    # Multiply s by (cfl / dx)
    vmulsd %xmm2, %xmm0, %xmm0

    # Update max (max of existing and new)
    vmaxsd %xmm0, %xmm3, %xmm3

    # Next cell
    add    $56, %r8
    dec    %rcx
    jnz    .Lloop

.Ldone:
    # If max == 0, return DBL_MAX
    vxorpd %xmm4, %xmm4, %xmm4  # zero
    vucomisd %xmm4, %xmm3       # compare max with zero
    jp     .Lreturn_cfl         # if NaN (shouldn't happen), treat as non-zero
    je     .Lreturn_max         # if equal, max is zero

.Lreturn_cfl:
    # Return cfl / max
    vdivsd %xmm3, %xmm1, %xmm0  # xmm0 = cfl / max
    pop    %rbx
    ret

.Lreturn_max:
    # Return DBL_MAX (largest finite double)
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq   %rax, %xmm0
    pop    %rbx
    ret

.size spark_cfldt, .-spark_cfldt
