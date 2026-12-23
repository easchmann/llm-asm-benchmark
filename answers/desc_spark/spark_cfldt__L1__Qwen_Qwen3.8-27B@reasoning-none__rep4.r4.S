    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl

    # Check if n is 0 (though problem says n >= 1)
    testq %rdi, %rdi
    je .Lno_cells

    # Initialize maxrate to 0
    xorpd %xmm2, %xmm2
    # xmm2 = maxrate

    # Set up loop
    movq %rdi, %rcx        # rcx = loop counter
    movq %rsi, %r10        # r10 = current pointer to q

    # Preload dx into xmm3 for reuse
    movsd %xmm0, %xmm3     # xmm3 = dx

    # Load 0.5 for sqrt trick
    # We need to compute sqrt(gamma * p / rho)
    # Use: sqrt(a) = 1/sqrt(1/a) is not simpler
    # Let's just use sqrtsd

    # Start of loop
.Lloop:
    # Load 7 doubles from current cell
    # density:    [r10+0]
    # x-velocity: [r10+8]
    # y-velocity: [r10+16]
    # z-velocity: [r10+24]
    # pressure:   [r10+32]
    # gamma:      [r10+40]
    # internal:   [r10+48]

    movsd 0(%r10), %xmm4       # density (rho)
    movsd 8(%r10), %xmm5       # x-velocity (u)
    movsd 32(%r10), %xmm6      # pressure (p)
    movsd 40(%r10), %xmm7      # gamma

    # Compute |u|
    # Use andpd with sign mask to get absolute value
    movsd %xmm5, %xmm8
    movl $0x7FFFFFFF, %eax
    movq %rax, %xmm9
    andpd %xmm9, %xmm8         # mask sign bit to get |u|

    # Compute sqrt(gamma * p / rho)
    # First: gamma * p
    mulsd %xmm6, %xmm7         # xmm7 = gamma * p
    # Then: / rho
    divsd %xmm4, %xmm7         # xmm7 = gamma * p / rho
    # Then: sqrt
    sqrtsd %xmm7, %xmm7       # xmm7 = sqrt(gamma * p / rho)

    # Sum: |u| + sqrt(...)
    addsd %xmm7, %xmm8         # xmm8 = |u| + sqrt(gamma*p/rho)

    # Multiply by (1/dx)
    # rate = (|u| + sqrt(...)) * (1/dx)
    # Let's do: xmm8 / dx
    divsd %xmm3, %xmm8         # xmm8 = rate for this cell

    # Compare with maxrate
    # If xmm8 > xmm2, update maxrate
    ucomisd %xmm2, %xmm8
    ja .Lupdate_max
    jmp .Lnext_cell

.Lupdate_max:
    movsd %xmm8, %xmm2         # xmm2 = xmm8 (new maxrate)

.Lnext_cell:
    addq $56, %r10             # advance to next cell (7 * 8 bytes)
    decq %rcx
    jnz .Lloop

    # After loop, xmm2 = maxrate
    # Check if maxrate == 0
    # Compare xmm2 with 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm2       # compare xmm2 with 0
    # If xmm2 == 0, ZF=1
    jz .Lmaxrate_zero

    # maxrate != 0, return cfl / maxrate
    # cfl is in xmm1
    divsd %xmm2, %xmm1         # xmm1 = cfl / maxrate
    # Result in xmm0
    movsd %xmm1, %xmm0
    ret

.Lmaxrate_zero:
    # Return DBL_MAX
    # Load from .rodata constant
    leaq .Ldbl_max(%rip), %r10
    movsd (%r10), %xmm0
    ret

.Lno_cells:
    # n == 0, but problem says n >= 1
    # Return DBL_MAX for safety
    leaq .Ldbl_max(%rip), %r10
    movsd (%r10), %xmm0
    ret

    .section .rodata
    .align 8
.Ldbl_max:
    .double 1.79769313486231570816e+308
    .previous

    .size spark_cfldt, .-spark_cfldt
