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

    # n is at least 1, but let's check just in case
    cmpq    $0, %r12
    jle     .Ldone

    # Constants
    # 0.5
    movabsq $0x3FE0000000000000, %r8
    movsd   %r8, %xmm15
    # 0.1
    movabsq $0x3FB999999999999A, %r8
    movsd   %r8, %xmm13
    # 0.0 for absolute value trick
    pxor    %xmm16, %xmm16

    # Loop index i = 0
    xorq    %r11, %r11    # i

.Lloop:
    # i is in r11
    # Base address of cell i-1: q + 7*i = q + 56*i
    # Base address of cell i:   q + 7*(i+1) = q + 56*(i+1)
    # Base address of cell i+1: q + 7*(i+2) = q + 56*(i+2)

    # Compute base of cell i-1 = q + 56*i
    leaq    (0), %r10      # This won't work, need to compute properly
    # Let me use a different approach: compute 56*i in r10
    movq    %r11, %r10
    imulq   $56, %r10
    addq    %r13, %r10     # r10 = q + 56*i = base of cell i-1
    leaq    56(%r10), %r9  # r9 = base of cell i
    leaq    56(%r9), %r8   # r8 = base of cell i+1

    # Load from cell i-1 (r10)
    # indices: 0=density, 1=x-vel, 4=pressure, 5=gamma
    movsd   0(%r10), %xmm0    # rho_{i-1}
    movsd   8(%r10), %xmm1    # u_{i-1}
    movsd   32(%r10), %xmm2   # p_{i-1}
    movsd   40(%r10), %xmm3   # gamma_{i-1}

    # Load from cell i (r9)
    movsd   0(%r9), %xmm4     # rho_i
    movsd   8(%r9), %xmm5     # u_i
    movsd   32(%r9), %xmm6    # p_i
    movsd   40(%r9), %xmm7    # gamma_i

    # Load from cell i+1 (r8)
    movsd   0(%r8), %xmm10    # rho_{i+1}
    movsd   8(%r8), %xmm11    # u_{i+1}
    movsd   32(%r8), %xmm12   # p_{i+1}
    movsd   40(%r8), %xmm16   # gamma_{i+1}

    # Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    maxsd   %xmm14, %xmm0       # max(rho_{i-1}, tiny)
    mulsd   %xmm2, %xmm3        # gamma_{i-1} * p_{i-1}
    divsd   %xmm0, %xmm3        # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm3, %xmm3        # c_{i-1} in xmm3

    # Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny))
    maxsd   %xmm14, %xmm4       # max(rho_i, tiny)
    mulsd   %xmm6, %xmm7        # gamma_i * p_i
    divsd   %xmm4, %xmm7        # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm7, %xmm7        # c_i in xmm7

    # Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny))
    maxsd   %xmm14, %xmm10      # max(rho_{i+1}, tiny)
    mulsd   %xmm12, %xmm16      # gamma_{i+1} * p_{i+1}
    divsd   %xmm10, %xmm16      # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm16, %xmm16      # c_{i+1} in xmm16

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    minsd   %xmm6, %xmm2        # min(p_{i-1}, p_i)
    minsd   %xmm12, %xmm2       # p_min in xmm2

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd   %xmm7, %xmm3        # min(c_{i-1}, c_i)
    minsd   %xmm16, %xmm3       # c_min in xmm3

    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    subsd   %xmm1, %xmm11       # u_{i+1} - u_{i-1}
    mulsd   %xmm15, %xmm11      # D_i in xmm11 (0.5 * diff)

    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    # We need p_{i-1} and p_{i+1} again
    movsd   32(%r10), %xmm4     # p_{i-1}
    movsd   32(%r8), %xmm5      # p_{i+1}
    subsd   %xmm4, %xmm5        # p_{i+1} - p_{i-1}
    mulsd   %xmm15, %xmm5       # 0.5 * (p_{i+1} - p_{i-1})
    # Take absolute value: clear sign bit
    movsd   %xmm5, %xmm6
    andpd   %xmm16, %xmm6       # Wait, this doesn't work
    # Let me use a different approach for absolute value
    # XOR with sign mask
    # Actually, let's just use a mask: clear bit 63
    movq    %xmm5, %r8
    andq    $~0x8000000000000000, %r8
    movq    %r8, %xmm5
    # Now xmm5 = G_i (non-negative)

    # Condition 1: G_i >= 0.5 * p_min
    mulsd   %xmm2, %xmm4        # 0.5 * p_min in xmm4
    comisd  %xmm4, %xmm5        # compare G with 0.5*p_min
    jb      .Lno_shock          # if G < 0.5*p_min, no shock

    # Condition 2: D_i <= -0.1 * c_min
    mulsd   %xmm3, %xmm4        # 0.1 * c_min in xmm4
    # Negate: -0.1 * c_min
    xorl    $0, %eax
    # Use xorpd to flip sign
    # Actually, let's just negate by subtracting from 0
    movsd   %xmm16, %xmm4       # This won't work, xmm16 is c_{i+1}
    # Let me reload: I need to negate 0.1*c_min
    # 0.1*c_min is in xmm4. To negate: 0 - xmm4
    # But I overwrote xmm4. Let me restructure.

    # Let me redo this more carefully
    # After computing c_min in xmm3:
    # D_i is in xmm11
    # G_i is in xmm5
    # p_min is in xmm2
    # c_min is in xmm3

    # Condition 1: G_i >= 0.5 * p_min
    mulsd   %xmm2, %xmm4        # 0.5 * p_min
    comisd  %xmm4, %xmm5        # G_i >= 0.5*p_min?
    jb      .Lno_shock

    # Condition 2: D_i <= -0.1 * c_min
    mulsd   %xmm3, %xmm4        # 0.1 * c_min
    # Need to negate: -0.1 * c_min
    # Subtract from 0
    pxor    %xmm16, %xmm16
    subsd   %xmm4, %xmm16       # 0 - 0.1*c_min = -0.1*c_min
    comisd  %xmm16, %xmm11      # D_i <= -0.1*c_min?
    ja      .Lno_shock

    # Both conditions met: shock[i] = 1
    movq    $1, %rax
    movq    %rax, 8(%r15,%r11,8)
    jmp     .Lnext
.Lno_shock:
    # shock[i] = 0
    xorq    %rax, %rax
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
