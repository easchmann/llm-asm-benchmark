    .section .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # System V calling convention:
    # %rdi = n
    # %rsi = q
    # %xmm0 = dx
    # %xmm1 = cfl

    # Save callee-saved registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q pointer
    movsd %xmm0, %xmm14   # dx
    movsd %xmm1, %xmm15   # cfl

    # Initialize maxrate = 0.0
    xorpd %xmm0, %xmm0    # xmm0 = 0.0 (maxrate)

    # Check if n <= 0 (spec says n >= 1, but be safe)
    test %r12, %r12
    jle .Ldone_check

    # Initialize loop counter
    xor %r14, %r14        # r14 = i (cell index)

.Lloop:
    # offset = i * 56 (7 doubles per cell)
    mov %r14, %rax
    imull $56, %eax, %eax # offset = i * 56
    lea (%r13, %rax), %rbx  # pointer to start of cell i

    # Load density, u_x, p, gamma
    # q[7*i+0] = density, q[7*i+1] = u_x, q[7*i+4] = p, q[7*i+5] = gamma
    movsd (%rbx), %xmm2       # density
    movsd 8(%rbx), %xmm3      # u_x
    movsd 32(%rbx), %xmm4     # p
    movsd 40(%rbx), %xmm5     # gamma

    # Compute |u_x|
    # AND with mask 0x7FFFFFFFFFFFFFFF to clear sign bit
    movabs $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm3        # xmm3 = |u_x|

    # Compute gamma * p / density
    # xmm5 = gamma * p
    mulpd %xmm4, %xmm5        # xmm5 = gamma * p
    # xmm5 = (gamma * p) / density
    divpd %xmm2, %xmm5        # xmm5 = gamma * p / density

    # Compute sqrt(gamma * p / density)
    sqrtsd %xmm5, %xmm5       # xmm5 = sqrt(gamma * p / density)

    # rate = (|u_x| + sqrt(...)) * (1/dx)
    addsd %xmm3, %xmm5        # xmm5 = |u_x| + sqrt(...)

    # Need 1/dx
    # dx is in xmm14
    movsd $1.0, %xmm6
    divsd %xmm14, %xmm6       # xmm6 = 1/dx
    mulsd %xmm6, %xmm5        # xmm5 = rate

    # Compare: if rate > maxrate, maxrate = rate
    # xmm5 = rate, xmm0 = maxrate
    # comisd src, dst: compares dst with src
    # comisd %xmm5, %xmm0: compares xmm0 (maxrate) with xmm5 (rate)
    # If maxrate < rate, then CF=0, ZF=0
    # We want to update if rate > maxrate, i.e., maxrate < rate
    comisd %xmm5, %xmm0
    jb .Lupdate_max           # Jump if maxrate < rate (CF=1 means maxrate < rate? Let me check)

    # Actually, comisd %xmm5, %xmm0:
    # dst = xmm0 (maxrate), src = xmm5 (rate)
    # If dst < src (maxrate < rate): CF=1, ZF=0
    # If dst == src: CF=0, ZF=1
    # If dst > src: CF=0, ZF=0
    # So jb (jump if below, CF=1) jumps when maxrate < rate
    jmp .Lnext_cell

.Lupdate_max:
    movsd %xmm5, %xmm0        # maxrate = rate

.Lnext_cell:
    inc %r14
    cmp %r12, %r14
    jl .Lloop

.Ldone_check:
    # Check if maxrate == 0
    # If maxrate is 0.0, return DBL_MAX
    # Otherwise return cfl / maxrate

    # Compare with zero
    xorpd %xmm6, %xmm6        # xmm6 = 0.0
    ucomisd %xmm6, %xmm0
    # If xmm0 == 0, ZF=1, CF=0, PF=0
    # If xmm0 > 0, ZF=0, CF=0, PF=0
    # If unordered, PF=1
    jp .Lreturn_dblmax        # If unordered, treat as DBL_MAX (shouldn't happen)
    jz .Lreturn_dblmax        # If equal to zero, return DBL_MAX
    # Otherwise, maxrate > 0, compute cfl / maxrate

.Lnot_zero:
    # return cfl / maxrate
    # cfl is in xmm15, maxrate is in xmm0
    movsd %xmm15, %xmm2
    divsd %xmm0, %xmm2        # xmm2 = cfl / maxrate
    movsd %xmm2, %xmm0
    jmp .Lepilogue

.Lreturn_dblmax:
    # Return DBL_MAX = 1.7976931348623157e+308
    # IEEE 754: 0x7FEFFFFFFFFFFFFF
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0

.Lepilogue:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_cfldt, .-spark_cfldt
