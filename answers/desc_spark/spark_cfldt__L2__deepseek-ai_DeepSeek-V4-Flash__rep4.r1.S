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
    #   xmm4 = 1.0 (not used)
    #   xmm5, xmm6, xmm7 = temporaries

    push   %rbx
    mov    %rdi, %rcx           # rcx = n
    mov    %rsi, %r8            # r8 = q

    # Compute cfl / dx
    vdivsd %xmm0, %xmm1, %xmm2  # xmm2 = cfl / dx

    vxorpd %xmm3, %xmm3, %xmm3  # R* = 0.0

    test   %rcx, %rcx
    jle    .Ldone

.Lloop:
    # Load density, u, pressure, gamma
    vmovsd (%r8), %xmm5         # rho
    vmovsd 8(%r8), %xmm6        # u
    vmovsd 32(%r8), %xmm7       # p
    vmovsd 40(%r8), %xmm0       # gamma

    # a^2 = gamma * p / rho
    vmulsd %xmm7, %xmm0, %xmm0  # gamma * p
    vdivsd %xmm5, %xmm0, %xmm0  # a^2
    vsqrtsd %xmm0, %xmm0, %xmm0 # a

    # s = |u| + a
    vandpd .Labs_mask(%rip), %xmm6, %xmm6   # |u|
    vaddsd %xmm0, %xmm6, %xmm0  # s

    # Multiply s by (cfl / dx)
    vmulsd %xmm2, %xmm0, %xmm0

    # Update max
    vmaxsd %xmm0, %xmm3, %xmm3

    # Next cell
    add    $56, %r8
    dec    %rcx
    jnz    .Lloop

.Ldone:
    # If max == 0, return DBL_MAX
    vxorpd %xmm4, %xmm4, %xmm4
    vucomisd %xmm4, %xmm3
    jp     .Lreturn_cfl          # if NaN, fall through
    je     .Lreturn_max
    jmp    .Lreturn_cfl

.Lreturn_max:
    # Return DBL_MAX
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq   %rax, %xmm0
    pop    %rbx
    ret

.Lreturn_cfl:
    # Return cfl / max
    vmovsd %xmm1, %xmm0
    vdivsd %xmm3, %xmm0, %xmm0
    pop    %rbx
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .size spark_cfldt, .-spark_cfldt
