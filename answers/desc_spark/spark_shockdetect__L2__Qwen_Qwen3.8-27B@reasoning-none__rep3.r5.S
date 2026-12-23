.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save parameters
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # q
    movq    %rcx, %r15    # shock
    movsd   %xmm0, %xmm14 # tiny

    cmpq    $0, %r12
    jle     .Ldone

    # Constants: 0.5 and 0.1
    movabsq $0x3FE0000000000000, %r8   # 0.5
    movq    %r8, -40(%rsp)
    movsd   -40(%rsp), %xmm15
    movabsq $0x3FB999999999999A, %r8   # 0.1
    movq    %r8, -40(%rsp)
    movsd   -40(%rsp), %xmm13

    xorq    %r11, %r11        # i = 0

.Lloop:
    # r11 = i
    # Compute base addresses for cells i-1, i, i+1
    # Cell j starts at q + 7*(j+1)*8 = q + 56*(j+1)
    # Cell i-1: q + 56*i
    # Cell i:   q + 56*(i+1)
    # Cell i+1: q + 56*(i+2)

    movq    %r11, %r10
    imulq   $56, %r10
    addq    %r13, %r10        # r10 = &q[0 of cell i-1]

    leaq    56(%r10), %r9     # r9 = &q[0 of cell i]
    leaq    56(%r9), %r8      # r8 = &q[0 of cell i+1]

    # Load cell i-1
    movsd   0(%r10), %xmm0    # rho_{i-1}
    movsd   8(%r10), %xmm1    # u_{i-1}
    movsd   32(%r10), %xmm2   # p_{i-1}
    movsd   40(%r10), %xmm3   # gamma_{i-1}

    # Load cell i
    movsd   0(%r9), %xmm4     # rho_i
    movsd   8(%r9), %xmm5     # u_i (not needed)
    movsd   32(%r9), %xmm6    # p_i
    movsd   40(%r9), %xmm7    # gamma_i

    # Load cell i+1
    movsd   0(%r8), %xmm10    # rho_{i+1}
    movsd   8(%r8), %xmm11    # u_{i+1}
    movsd   32(%r8), %xmm12   # p_{i+1}
    movsd   40(%r8), %xmm16   # gamma_{i+1}

    # c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    maxsd   %xmm14, %xmm0
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3      # c_{i-1} in xmm3

    # c_i = sqrt(gamma_i * p_i / max(rho_i, tiny))
    maxsd   %xmm14, %xmm4
    mulsd   %xmm6, %xmm7
    divsd   %xmm4, %xmm7
    sqrtsd  %xmm7, %xmm7      # c_i in xmm7

    # c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny))
    maxsd   %xmm14, %xmm10
    mulsd   %xmm12, %xmm16
    divsd   %xmm10, %xmm16
    sqrtsd  %xmm16, %xmm16    # c_{i+1} in xmm16

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    minsd   %xmm6, %xmm2
    minsd   %xmm12, %xmm2     # p_min in xmm2

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd   %xmm7, %xmm3
    minsd   %xmm16, %xmm3     # c_min in xmm3

    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    subsd   %xmm1, %xmm11
    mulsd   %xmm15, %xmm11    # D_i in xmm11

    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    # Re-load p_{i-1} and p_{i+1} since xmm2 was overwritten
    movsd   32(%r10), %xmm4   # p_{i-1}
    movsd   32(%r8), %xmm5    # p_{i+1}
    subsd   %xmm4, %xmm5
    mulsd   %xmm15, %xmm5
    # Absolute value: clear sign bit
    movq    %xmm5, %r14
    andq    $-9223372036854775808, %r14  # Clear sign bit (0x7FFFFFFFFFFFFFFF)
    movq    %r14, %xmm5
    # xmm5 = G_i

    # Check: G_i >= 0.5 * p_min
    movsd   %xmm2, %xmm4      # xmm4 = p_min
    mulsd   %xmm15, %xmm4     # xmm4 = 0.5 * p_min
    comisd  %xmm4, %xmm5
    jb      .Lnot_shock

    # Check: D_i <= -0.1 * c_min
    # Compute -0.1 * c_min
    mulsd   %xmm13, %xmm3     # xmm3 = 0.1 * c_min
    # Negate it: flip sign bit
    movq    %xmm3, %r14
    orq     $-9223372036854775808, %r14  # Set sign bit
    movq    %r14, %xmm3     # xmm3 = -0.1 * c_min
    # Check D_i <= -0.1 * c_min
    comisd  %xmm3, %xmm11
    ja      .Lnot_shock

    # Both conditions met: shock
    movl    $1, %eax
    jmp     .Lstore

.Lnot_shock:
    xorl    %eax, %eax

.Lstore:
    movq    %rax, 8(%r15,%r11,8)

.Lnext:
    incq    %r11
    cmpq    %r12, %r11
    jb      .Lloop

.Ldone:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size spark_shockdetect, .-spark_shockdetect
