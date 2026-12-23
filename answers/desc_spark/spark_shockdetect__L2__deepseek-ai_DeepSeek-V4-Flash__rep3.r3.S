    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = tiny (double)
    #   rdx = shock (long*)

    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Keep n in r12, pointers in r13 (q), rbx (shock)
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # q
    movq    %rdx, %rbx          # shock

    # Loop over cells i = 0 .. n-1
    xorl    %r14d, %r14d        # i = 0
.Lloop:
    cmpq    %r12, %r14
    jge     .Ldone

    # Compute pointer for cell i-1
    # Cell j base offset = 56*(j+1) from q
    movq    %r14, %rax
    subq    $1, %rax            # j = i-1
    incq    %rax                # j+1 = i
    imulq   $56, %rax
    addq    %r13, %rax          # base pointer for cell i-1

    # Load density, x-velocity, pressure, gamma for cell i-1
    vmovsd  0(%rax), %xmm0      # rho_{i-1}
    vmovsd  8(%rax), %xmm1      # u_{i-1}
    vmovsd  32(%rax), %xmm2     # p_{i-1}
    movsd   40(%rax), %xmm3     # gamma_{i-1}

    # Cell i: base = 56*(i+1)
    movq    %r14, %rax
    incq    %rax                # i+1
    imulq   $56, %rax
    addq    %r13, %rax
    vmovsd  0(%rax), %xmm4      # rho_i
    vmovsd  8(%rax), %xmm5      # u_i
    vmovsd  32(%rax), %xmm6     # p_i
    movsd   40(%rax), %xmm7     # gamma_i

    # Cell i+1: base = 56*(i+2)
    movq    %r14, %rax
    addq    $2, %rax            # i+2
    imulq   $56, %rax
    addq    %r13, %rax
    vmovsd  0(%rax), %xmm8      # rho_{i+1}
    vmovsd  8(%rax), %xmm9      # u_{i+1}
    vmovsd  32(%rax), %xmm10    # p_{i+1}
    movsd   40(%rax), %xmm11    # gamma_{i+1}

    # Compute p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd   %xmm2, %xmm12       # p_min = p_{i-1}
    ucomisd %xmm6, %xmm12
    jbe     .Lp1_ok
    movsd   %xmm6, %xmm12
.Lp1_ok:
    ucomisd %xmm10, %xmm12
    jbe     .Lp2_ok
    movsd   %xmm10, %xmm12
.Lp2_ok:

    # Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    # xmm14 contains tiny (loaded from xmm0 which is tiny)
    movsd   %xmm0, %xmm14       # tiny
    movsd   %xmm0, %xmm13       # save tiny separately
    vmaxsd  %xmm14, %xmm0, %xmm0  # max(rho_{i-1}, tiny) – but note xmm0 is tiny, not rho
    # Actually we need: max(rho_{i-1}, tiny) = max(xmm0, xmm14) where xmm0 originally rho
    # So better:
    movsd   %xmm0, %xmm15       # save rho_{i-1}
    maxsd   %xmm14, %xmm15      # max(rho_{i-1}, tiny)
    mulsd   %xmm3, %xmm2        # gamma_{i-1} * p_{i-1}
    divsd   %xmm15, %xmm2
    sqrtsd  %xmm2, %xmm2        # c_{i-1}

    # c_i
    movsd   %xmm4, %xmm15       # rho_i
    maxsd   %xmm14, %xmm15      # max(rho_i, tiny)
    mulsd   %xmm7, %xmm6        # gamma_i * p_i
    divsd   %xmm15, %xmm6
    sqrtsd  %xmm6, %xmm6        # c_i

    # c_{i+1}
    movsd   %xmm8, %xmm15       # rho_{i+1}
    maxsd   %xmm14, %xmm15      # max(rho_{i+1}, tiny)
    mulsd   %xmm11, %xmm10      # gamma_{i+1} * p_{i+1}
    divsd   %xmm15, %xmm10
    sqrtsd  %xmm10, %xmm10      # c_{i+1}

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movsd   %xmm2, %xmm15
    ucomisd %xmm6, %xmm15
    jbe     .Lc1_ok
    movsd   %xmm6, %xmm15
.Lc1_ok:
    ucomisd %xmm10, %xmm15
    jbe     .Lc2_ok
    movsd   %xmm10, %xmm15
.Lc2_ok:

    # Compute D_i = 0.5 * (u_{i+1} - u_{i-1})
    movsd   %xmm9, %xmm0
    subsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0   # D_i

    # Compute G_i = |0.5 * (p_{i+1} - p_{i-1})|
    # Reload p_{i+1} and p_{i-1} since we clobbered them
    movq    %r14, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm1    # p_{i+1}
    movq    %r14, %rax
    incq    %rax               # (i-1)+1 = i
    imulq   $56, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm2    # p_{i-1}

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   .Lhalf(%rip), %xmm3
    # Absolute value: clear sign bit
    movq    .Labsmask(%rip), %rax
    movq    %rax, %xmm4        # load mask
    andpd   %xmm4, %xmm3       # G (absolute value)

    # Check conditions:
    # G >= 0.5 * p_min ?
    movsd   %xmm12, %xmm4
    mulsd   .Lhalf(%rip), %xmm4    # 0.5 * p_min
    ucomisd %xmm4, %xmm3
    jb      .Lno_shock             # if G < 0.5*p_min -> no shock

    # D <= -0.1 * c_min ?
    movsd   .Lneg01(%rip), %xmm4
    mulsd   %xmm15, %xmm4           # -0.1 * c_min
    ucomisd %xmm4, %xmm0
    ja      .Lno_shock              # if D > -0.1*c_min -> no shock

    # Shock detected
    movq    $1, (%rbx, %r14, 8)
    jmp     .Lnext

.Lno_shock:
    movq    $0, (%rbx, %r14, 8)

.Lnext:
    incq    %r14
    jmp     .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1
.Labsmask:
    .quad 0x7fffffffffffffff
    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
