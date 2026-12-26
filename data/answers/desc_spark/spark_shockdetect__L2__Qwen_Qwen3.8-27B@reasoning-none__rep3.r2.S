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
    movsd   %xmm0, %xmm14 # tiny
    movq    %rcx, %r15    # shock
    movq    %rdx, %rdx    # (tiny is in %rdx as double*)

    # n is at least 1, but let's check just in case
    cmpq    $0, %r12
    jle     .Ldone

    # Constants
    # 0.5
    movq    $0x3FE0000000000000, %r8
    movsd   %r8, %xmm15
    # 0.1
    movq    $0x3FB999999999999A, %r8
    movsd   %r8, %xmm13
    # 0.5 for D and G computations (already in xmm15)

    # Loop index i = 0
    xorq    %r11, %r11    # i

.Lloop:
    # i is in r11
    # Base address of q[i-1]: q + 7*((i-1)+1) = q + 7*i = q + 56*i
    # Base address of q[i]:   q + 7*(i+1) = q + 56*(i+1)
    # Base address of q[i+1]: q + 7*(i+2) = q + 56*(i+2)

    # Compute base = q + 56*i
    leaq    56(%r13,%r11,56), %r10  # r10 = &q[7*i] which is cell i-1 base
    # Wait, let me reconsider. Cell k base is q + 7*(k+1)
    # So cell i-1 base = q + 7*i
    #    cell i   base = q + 7*(i+1)
    #    cell i+1 base = q + 7*(i+2)

    # r10 = base of cell i-1 = q + 56*i
    # r9  = base of cell i   = q + 56*(i+1) = r10 + 56
    # r8  = base of cell i+1 = q + 56*(i+2) = r9 + 56

    leaq    56(%r10), %r9    # r9 = &cell[i]
    leaq    56(%r9), %r8     # r8 = &cell[i+1]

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
    subsd   %xmm2, %xmm12       # Wait, xmm2 is now p_min, not p_{i-1}
    # I need to recompute. Let me reload p_{i-1} and p_{i+1}
    movsd   32(%r10), %xmm5     # p_{i-1}
    movsd   32(%r8), %xmm6      # p_{i+1}
    subsd   %xmm5, %xmm6        # p_{i+1} - p_{i-1}
    mulsd   %xmm15, %xmm6       # 0.5 * (p_{i+1} - p_{i-1})
    # Take absolute value
    # If xmm6 is negative, flip sign
    movsd   %xmm6, %xmm13       # save G
    movsd   %xmm13, %xmm13
    # Use sign bit: if negative, flip
    # Simpler: compare with zero
    pxor    %xmm13, %xmm13
    comisd  %xmm13, %xmm6       # compare G with 0
    jae     .Lgpos              # if G >= 0, go to .Lgpos
    # G is negative, flip sign
    movsd   %xmm6, %xmm13
    xorpd   %xmm13, %xmm13
    orpd    %xmm13, %xmm13      # This doesn't work well
    # Let me use a different approach: multiply by -1 if negative
    # Or use fabs
    # Actually, let's just do: if negative, negate
.Lgneg:
    # xmm6 has negative G, negate it
    xorl    $0, %eax
    # Use a mask
    # Simpler: add 0.0 with xor to clear sign? No.
    # Let me use: movmskpd and conditional negate
    comisd  %xmm13, %xmm6
    js      .Lgneg2
    jmp     .Lgpos
.Lgneg2:
    # xmm6 is negative, flip sign by adding 0 with xor
    movq    %xmm6, %r8
    orq     $0x8000000000000000, %r8
    # Wait, that sets sign bit to 1. If already negative, sign bit is 1. We want to clear it.
    # If G < 0, sign bit is 1. To make positive, clear bit 63.
    andq    $~0x8000000000000000, %r8
    movq    %r8, %xmm6
    jmp     .Lgpos
.Lgpos:
    # xmm6 has G_i (non-negative)

    # Condition 1: G_i >= 0.5 * p_min
    mulsd   %xmm2, %xmm15       # 0.5 * p_min in xmm15
    comisd  %xmm15, %xmm6       # compare G with 0.5*p_min
    jb      .Lnoship            # if G < 0.5*p_min, no shock

    # Condition 2: D_i <= -0.1 * c_min
    mulsd   %xmm3, %xmm13       # 0.1 * c_min in xmm13
    # Need to negate: -0.1 * c_min
    xorpd   %xmm13, %xmm13      # flip sign
    comisd  %xmm13, %xmm11      # compare D with -0.1*c_min
    ja      .Lnoship            # if D > -0.1*c_min, no shock

    # Both conditions met: shock[i] = 1
    movq    $1, %rax
    movq    %rax, 8(%r15,%r11,8)
    jmp     .Lnext
.Lnoship:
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
