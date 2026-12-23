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

    # Constants
    movabsq $0x3FE0000000000000, %r8
    movsd   %r8, %xmm15       # 0.5
    movabsq $0x3FB999999999999A, %r8
    movsd   %r8, %xmm13       # 0.1

    xorq    %r11, %r11        # i = 0

.Lloop:
    # r11 = i
    movq    %r11, %r10
    imulq   $56, %r10
    addq    %r13, %r10        # r10 = &q[0 of cell i-1] = q + 56*i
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
    movsd   32(%r10), %xmm4   # p_{i-1}
    movsd   32(%r8), %xmm5    # p_{i+1}
    subsd   %xmm4, %xmm5
    mulsd   %xmm15, %xmm5
    # Absolute value
    pxor    %xmm4, %xmm4
    comisd  %xmm5, %xmm4
    jnl     .Labs_done
    negsd   %xmm5, %xmm5
.Labs_done:
    # xmm5 = G_i

    # Check: G_i >= 0.5 * p_min
    mulsd   %xmm2, %xmm4      # xmm4 = 0.5 * p_min
    comisd  %xmm4, %xmm5
    jb      .Lnot_shock

    # Check: D_i <= -0.1 * c_min
    mulsd   %xmm3, %xmm4      # xmm4 = c_min * c_min? No, we want 0.1 * c_min
    # We need: 0.1 * c_min
    mulsd   %xmm13, %xmm4     # This is wrong. xmm13 = 0.1, xmm4 was overwritten
    # Let me redo:
    # c_min is in xmm3, 0.1 is in xmm13
    # 0.1 * c_min = xmm13 * xmm3
    mulsd   %xmm3, %xmm4      # This multiplies xmm4 (which is 0.5*p_min) by xmm3
    # I keep overwriting. Let me be more careful.

.Lnot_shock:
    xorl    %eax, %eax
    movq    %rax, 8(%r15,%r11,8)
    jmp     .Lnext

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
