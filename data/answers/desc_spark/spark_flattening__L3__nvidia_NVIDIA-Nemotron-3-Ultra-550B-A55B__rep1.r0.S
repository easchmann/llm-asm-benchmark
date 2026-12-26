.section .rodata
.align 16
abs_mask:    .quad 0x7fffffffffffffff
const_1e_99: .double 1e-99
const_0_85:  .double 0.85
const_0_75:  .double 0.75
const_0_10:  .double 0.1
const_0_50:  .double 0.5
const_1_0:   .double 1.0
const_0_0:   .double 0.0

.section .text
.global spark_flattening
.type spark_flattening, @function
.align 16
spark_flattening:
    mov     rcx, rdi            # rcx = n
    test    rcx, rcx
    jz      .Lend               # n >= 1 per spec, but safe

    lea     rsi, [rsi + 168]    # rsi = q + 7*3*8 = q_base (cell 0 base)
    mov     r8, rsi             # r8 = cur_base (will advance by 56 each iteration)

.Lloop:
    # Load 5 pressures: p[i-2] .. p[i+2]
    movsd   xmm0, [r8 - 80]     # p[i-2]
    movsd   xmm1, [r8 - 24]     # p[i-1]
    movsd   xmm2, [r8 + 32]     # p[i]
    movsd   xmm3, [r8 + 88]     # p[i+1]
    movsd   xmm4, [r8 + 144]    # p[i+2]

    # Load 5 x-velocities: xvel[i-2] .. xvel[i+2]
    movsd   xmm5, [r8 - 104]    # xvel[i-2]
    movsd   xmm6, [r8 - 48]     # xvel[i-1]
    movsd   xmm7, [r8 + 8]      # xvel[i]
    movsd   xmm8, [r8 + 64]     # xvel[i+1]
    movsd   xmm9, [r8 + 120]    # xvel[i+2]

    # Load 3 gammas: gamma[i-1], gamma[i], gamma[i+1]
    movsd   xmm10, [r8 - 16]    # gamma[i-1]
    movsd   xmm11, [r8 + 40]    # gamma[i]
    movsd   xmm12, [r8 + 96]    # gamma[i+1]

    # ========== val0 for j = i-1 (result in xmm13) ==========
    ucomisd xmm7, xmm5          # xvel[i] vs xvel[i-2]
    jae     .Lval0_else
    # d = fabs(p[i] - p[i-2])
    movsd   xmm13, xmm2
    subsd   xmm13, xmm0
    andpd   xmm13, [abs_mask]
    # denom_beta = fabs(p[i+1] - p[i-3])
    movsd   xmm14, xmm3
    subsd   xmm14, [r8 - 136]
    andpd   xmm14, [abs_mask]
    maxsd   xmm14, [const_1e_99]
    # beta = d / denom_beta
    movsd   xmm15, xmm13
    divsd   xmm15, xmm14
    # term1 = (0.85 - beta) / 0.1
    movsd   xmm14, [const_0_85]
    subsd   xmm14, xmm15
    divsd   xmm14, [const_0_10]
    maxsd   xmm14, [const_0_0]
    minsd   xmm14, [const_1_0]
    # z = d / (gamma[i-1] * p[i-1])
    movsd   xmm15, xmm10
    mulsd   xmm15, xmm1
    divsd   xmm13, xmm15
    # term2 = (0.75 - z) / 0.5
    movsd   xmm15, [const_0_75]
    subsd   xmm15, xmm13
    divsd   xmm15, [const_0_50]
    minsd   xmm15, [const_1_0]
    # val = max(term1, term2)
    maxsd   xmm14, xmm15
    movsd   xmm13, xmm14
    jmp     .Lval0_done
.Lval0_else:
    movsd   xmm13, [const_1_0]
.Lval0_done:

    # ========== val1 for j = i (result in xmm14) ==========
    ucomisd xmm8, xmm6          # xvel[i+1] vs xvel[i-1]
    jae     .Lval1_else
    # d = fabs(p[i+1] - p[i-1])
    movsd   xmm14, xmm3
    subsd   xmm14, xmm1
    andpd   xmm14, [abs_mask]
    # denom_beta = fabs(p[i+2] - p[i-2])
    movsd   xmm15, xmm4
    subsd   xmm15, xmm0
    andpd   xmm15, [abs_mask]
    maxsd   xmm15, [const_1e_99]
    # beta = d / denom_beta
    movsd   xmm10, xmm14
    divsd   xmm10, xmm15
    # term1 = (0.85 - beta) / 0.1
    movsd   xmm15, [const_0_85]
    subsd   xmm15, xmm10
    divsd   xmm15, [const_0_10]
    maxsd   xmm15, [const_0_0]
    minsd   xmm15, [const_1_0]
    # z = d / (gamma[i] * p[i])
    mulsd   xmm11, xmm2         # xmm11 = gamma[i] * p[i]
    divsd   xmm14, xmm11        # xmm14 = z
    # term2 = (0.75 - z) / 0.5
    movsd   xmm11, [const_0_75]
    subsd   xmm11, xmm14
    divsd   xmm11, [const_0_50]
    minsd   xmm11, [const_1_0]
    # val = max(term1, term2)
    maxsd   xmm15, xmm11
    movsd   xmm14, xmm15
    jmp     .Lval1_done
.Lval1_else:
    movsd   xmm14, [const_1_0]
.Lval1_done:

    # ========== val2 for j = i+1 (result in xmm15) ==========
    ucomisd xmm9, xmm7          # xvel[i+2] vs xvel[i]
    jae     .Lval2_else
    # d = fabs(p[i+2] - p[i])
    movsd   xmm15, xmm4
    subsd   xmm15, xmm2
    andpd   xmm15, [abs_mask]
    # denom_beta = fabs(p[i+3] - p[i-1])
    movsd   xmm11, [r8 + 200]
    subsd   xmm11, xmm1
    andpd   xmm11, [abs_mask]
    maxsd   xmm11, [const_1e_99]
    # beta = d / denom_beta
    movsd   xmm10, xmm15
    divsd   xmm10, xmm11
    # term1 = (0.85 - beta) / 0.1
    movsd   xmm11, [const_0_85]
    subsd   xmm11, xmm10
    divsd   xmm11, [const_0_10]
    maxsd   xmm11, [const_0_0]
    minsd   xmm11, [const_1_0]
    # z = d / (gamma[i+1] * p[i+1])
    mulsd   xmm12, xmm3         # xmm12 = gamma[i+1] * p[i+1]
    divsd   xmm15, xmm12        # xmm15 = z
    # term2 = (0.75 - z) / 0.5
    movsd   xmm12, [const_0_75]
    subsd   xmm12, xmm15
    divsd   xmm12, [const_0_50]
    minsd   xmm12, [const_1_0]
    # val = max(term1, term2)
    maxsd   xmm11, xmm12
    movsd   xmm15, xmm11
    jmp     .Lval2_done
.Lval2_else:
    movsd   xmm15, [const_1_0]
.Lval2_done:

    # flat[i] = min(val0, val1, val2)
    minsd   xmm13, xmm14
    minsd   xmm13, xmm15
    movsd   [rdx], xmm13

    # Advance to next cell
    add     r8, 56              # cur_base += 56
    add     rdx, 8              # flat++
    dec     rcx
    jnz     .Lloop

.Lend:
    ret
.size spark_flattening, .-spark_flattening
