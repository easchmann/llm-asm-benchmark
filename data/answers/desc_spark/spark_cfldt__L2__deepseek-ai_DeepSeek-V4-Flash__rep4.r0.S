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
    # Registers we will use:
    #   rcx = loop counter
    #   r8  = pointer to current cell
    #   xmm2 = cfl * dx (stored as scalar)
    #   xmm3 = running max of cfl * R_i
    #   xmm4 = 1.0 (constant)
    #   xmm5 = temporary
    #   xmm6 = temporary
    #   xmm7 = temporary
    #   xmm8 = cfl (saved)
    #   xmm9 = dx (saved)

    push   %rbx
    mov    %rdi, %rcx           # rcx = n
    mov    %rsi, %r8            # r8 = q
    vmovsd %xmm0, %xmm9         # save dx
    vmovsd %xmm1, %xmm8         # save cfl

    # Compute cfl * (1/dx) = cfl / dx once, but we actually need cfl * R_i = cfl * s_i / dx.
    # We'll compute cfl / dx first.
    vmovsd %xmm9, %xmm0
    vmovsd %xmm8, %xmm1
    vdivsd %xmm9, %xmm8, %xmm2  # xmm2 = cfl / dx
    vmovsd %xmm2, %xmm10        # keep cfl/dx in xmm10

    vxorpd %xmm3, %xmm3, %xmm3  # R* = 0.0

    test   %rcx, %rcx
    jle    .Ldone               # if n <= 0 (should not happen) return 0

.Lloop:
    # q layout for cell i: density(0), u(1), v(2), w(3), p(4), gamma(5), internal(6)
    # We need: a^2 = gamma * p / rho, s = |u| + sqrt(a^2), R_i = s / dx
    # Then cfl * R_i = cfl * s / dx = (cfl / dx) * s
    # We compare (cfl / dx) * s with current max.

    # Load density: q[0]
    vmovsd (%r8), %xmm4         # rho
    # Load u: q[1]
    vmovsd 8(%r8), %xmm5        # u
    # Load p: q[4]
    vmovsd 32(%r8), %xmm6       # p
    # Load gamma: q[5]
    vmovsd 40(%r8), %xmm7       # gamma

    # a^2 = gamma * p / rho
    vmulsd %xmm6, %xmm7, %xmm0  # gamma * p
    vdivsd %xmm4, %xmm0, %xmm0  # a^2
    vsqrtsd %xmm0, %xmm0, %xmm0 # sqrt(a^2) -> a

    # s = |u| + a
    vandpd .Labs_mask(%rip), %xmm5, %xmm5   # |u|
    vaddsd %xmm0, %xmm5, %xmm0  # s

    # Multiply s by (cfl / dx) to get cfl * R_i
    vmulsd %xmm10, %xmm0, %xmm0

    # Update max: if xmm0 > xmm3 then xmm3 = xmm0
    vmaxsd %xmm0, %xmm3, %xmm3

    # Next cell: q += 7*8
    add    $56, %r8
    dec    %rcx
    jnz    .Lloop

.Ldone:
    # If max == 0, return DBL_MAX
    vxorpd %xmm4, %xmm4, %xmm4
    vucomisd %xmm4, %xmm3
    jp     .Lcheck_zero          # handle NaN (unlikely)
    je     .Lreturn_max
    jmp    .Lreturn_cfl

.Lcheck_zero:
    # Check if max == 0 (we already compared equality above)
    jmp    .Lreturn_cfl          # if NaN, just return cfl/max (but won't happen)

.Lreturn_max:
    # Return DBL_MAX
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq   %rax, %xmm0
    pop    %rbx
    ret

.Lreturn_cfl:
    # Return cfl / max
    vmovsd %xmm8, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    pop    %rbx
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .size spark_cfldt, .-spark_cfldt
