.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save tiny
    movsd   %xmm0, -8(%rsp)

    # Constants: 0.5 and 0.1
    movq    $0x3FE0000000000000, -16(%rsp)   # 0.5
    movq    $0x3FB999999999999A, -24(%rsp)   # 0.1

    # Parameters
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # q
    movq    %rdx, %r14    # tiny (double*)
    movq    %rcx, %r15    # shock

    cmpq    $0, %r12
    jle     .Ldone

.Lloop:
    # r15 = i (current cell index)
    # Compute pointers to cells i-1, i, i+1
    # q + 7*(i) for cell i-1: q + 56*i
    # q + 7*(i+1) for cell i:  q + 56*(i+1)
    # q + 7*(i+2) for cell i+1: q + 56*(i+2)

    movq    %r15, %rcx
    imulq   $56, %rcx
    addq    %r13, %rcx    # rcx = &cell[i-1]  (base for i-1)

    leaq    7(%rcx), %r8  # r8 = &cell[i-1] + 56 = &cell[i]
    leaq    7(%r8), %r9   # r9 = &cell[i] + 56 = &cell[i+1]

    # Now:
    # r8 = pointer to cell i-1 (first 7 doubles: indices 0-6)
    # r9 = pointer to cell i
    # r10 = pointer to cell i+1

    leaq    56(%rcx), %r10  # r10 = &cell[i]
    leaq    56(%r10), %r11  # r11 = &cell[i+1]

    # Load values from cell i-1 (r8)
    movsd   0(%r8), %xmm0    # rho_{i-1}
    movsd   8(%r8), %xmm1    # u_{i-1}
    movsd   32(%r8), %xmm2   # p_{i-1}
    movsd   40(%r8), %xmm3   # gamma_{i-1}

    # Load values from cell i (r10)
    movsd   0(%r10), %xmm4   # rho_i
    movsd   8(%r10), %xmm5   # u_i
    movsd   32(%r10), %xmm6  # p_i
    movsd   40(%r10), %xmm7  # gamma_i

    # Load values from cell i+1 (r11)
    movsd   0(%r11), %xmm8   # rho_{i+1}
    movsd   8(%r11), %xmm9   # u_{i+1}
    movsd   32(%r11), %xmm10 # p_{i+1}
    movsd   40(%r11), %xmm11 # gamma_{i+1}

    # Load tiny
    movsd   -8(%rsp), %xmm12 # tiny

    # Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    maxsd   %xmm12, %xmm0       # max(rho_{i-1}, tiny)
    mulsd   %xmm2, %xmm3        # gamma_{i-1} * p_{i-1}
    divsd   %xmm0, %xmm3        # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm3, %xmm3        # c_{i-1}

    # Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny))
    maxsd   %xmm12, %xmm4       # max(rho_i, tiny)
    mulsd   %xmm6, %xmm7        # gamma_i * p_i
    divsd   %xmm4, %xmm7        # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm7, %xmm7        # c_i

    # Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny))
    maxsd   %xmm12, %xmm8       # max(rho_{i+1}, tiny)
    mulsd   %xmm10, %xmm11      # gamma_{i+1} * p_{i+1}
    divsd   %xmm8, %xmm11       # (gamma*p) / max(rho,tiny)
    sqrtsd  %xmm11, %xmm11      # c_{i+1}

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    minsd   %xmm6, %xmm2        # min(p_{i-1}, p_i)
    minsd   %xmm10, %xmm2       # min(min(p_{i-1},p_i), p_{i+1})

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd   %xmm7, %xmm3        # min(c_{i-1}, c_i)
    minsd   %xmm11, %xmm3       # min(min(c_{i-1},c_i), c_{i+1})

    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    subsd   %xmm1, %xmm9        # u_{i+1} - u_{i-1}
    movsd   -16(%rsp), %xmm13
    mulsd   %xmm9, %xmm13       # 0.5 * (u_{i+1} - u_{i-1}) = D_i

    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    subsd   %xmm2, %xmm10       # p_{i+1} - p_{i-1}  (xmm2 still has p_min? No, xmm2 was modified)
    # Wait, xmm2 was used for p_min. Let me re-load or save.
    # Actually, I overwrote xmm2. Let me recompute p_{i-1} and p_{i+1} difference.
    movsd   32(%r8), %xmm14     # p_{i-1}
    movsd   32(%r11), %xmm15    # p_{i+1}
    subsd   %xmm14, %xmm15      # p_{i+1} - p_{i-1}
    movsd   -16(%rsp), %xmm13
    mulsd   %xmm15, %xmm13      # 0.5 * (p_{i+1} - p_{i-1})
    # Take absolute value
    comisd  %xmm13, %xmm13
    js      .LnegG
    jmp     .LposG
.LnegG:
    xorps   %xmm13, %xmm13
    xorps   0x80000000, %xmm13  # Set sign bit to flip sign (multiply by -1)
    # Actually, simpler: add 0x80000000 to flip sign
    # Let me use a different approach
.LposG:
    # This is getting messy. Let me restart the G computation.

    # Let me restructure. I'll save p_min and c_min to stack first.
.Ldone_temp:
    # This code is getting complicated. Let me rewrite more carefully.

.Ldone:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

.size spark_shockdetect, .-spark_shockdetect
