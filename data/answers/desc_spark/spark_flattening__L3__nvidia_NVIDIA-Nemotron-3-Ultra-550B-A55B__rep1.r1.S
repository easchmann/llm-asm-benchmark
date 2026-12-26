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
.globl spark_flattening
.type spark_flattening, @function
.align 16
spark_flattening:
    mov    %rdi, %rcx            # rcx = n
    test   %rcx, %rcx
    jz     .Lend                 # n >= 1 per spec, but safe

    lea    168(%rsi), %rsi       # rsi = q + 7*3*8 = q_base (cell 0 base)
    mov    %rsi, %r8             # r8 = cur_base (will advance by 56 each iteration)

.Lloop:
    # Load 5 pressures: p[i-2] .. p[i+2]
    movsd  -80(%r8), %xmm0       # p[i-2]
    movsd  -24(%r8), %xmm1       # p[i-1]
    movsd  32(%r8), %xmm2        # p[i]
    movsd  88(%r8), %xmm3        # p[i+1]
    movsd  144(%r8), %xmm4       # p[i+2]

    # Load 5 x-velocities: xvel[i-2] .. xvel[i+2]
    movsd  -104(%r8), %xmm5      # xvel[i-2]
    movsd  -48(%r8), %xmm6       # xvel[i-1]
    movsd  8(%r8), %xmm7         # xvel[i]
    movsd  64(%r8), %xmm8        # xvel[i+1]
    movsd  120(%r8), %xmm9       # xvel[i+2]

    # Load 3 gammas: gamma[i-1], gamma[i], gamma[i+1]
    movsd  -16(%r8), %xmm10      # gamma[i-1]
    movsd  40(%r8), %xmm11       # gamma[i]
    movsd  96(%r8), %xmm12       # gamma[i+1]

    # ========== val0 for j = i-1 (result in xmm13) ==========
    ucomisd %xmm5, %xmm7         # xvel[i] vs xvel[i-2]
    jae    .Lval0_else
    # d = fabs(p[i] - p[i-2])
    movsd  %xmm2, %xmm13
    subsd  %xmm0, %xmm13
    andpd  abs_mask(%rip), %xmm13
    # denom_beta = fabs(p[i+1] - p[i-3])
    movsd  %xmm3, %xmm14
    subsd  -136(%r8), %xmm14
    andpd  abs_mask(%rip), %xmm14
    maxsd  const_1e_99(%rip), %xmm14
    # beta = d / denom_beta
    movsd  %xmm13, %xmm15
    divsd  %xmm14, %xmm15
    # term1 = (0.85 - beta) / 0.1
    movsd  const_0_85(%rip), %xmm14
    subsd  %xmm15, %xmm14
    divsd  const_0_10(%rip), %xmm14
    maxsd  const_0_0(%rip), %xmm14
    minsd  const_1_0(%rip), %xmm14
    # z = d / (gamma[i-1] * p[i-1])
    movsd  %xmm10, %xmm15
    mulsd  %xmm1, %xmm15
    divsd  %xmm15, %xmm13
    # term2 = (0.75 - z) / 0.5
    movsd  const_0_75(%rip), %xmm15
    subsd  %xmm13, %xmm15
    divsd  const_0_50(%rip), %xmm15
    minsd  const_1_0(%rip), %xmm15
    # val = max(term1, term2)
    maxsd  %xmm15, %xmm14
    movsd  %xmm14, %xmm13
    jmp    .Lval0_done
.Lval0_else:
    movsd  const_1_0(%rip), %xmm13
.Lval0_done:

    # ========== val1 for j = i (result in xmm14) ==========
    ucomisd %xmm6, %xmm8         # xvel[i+1] vs xvel[i-1]
    jae    .Lval1_else
    # d = fabs(p[i+1] - p[i-1])
    movsd  %xmm3, %xmm14
    subsd  %xmm1, %xmm14
    andpd  abs_mask(%rip), %xmm14
    # denom_beta = fabs(p[i+2] - p[i-2])
    movsd  %xmm4, %xmm15
    subsd  %xmm0, %xmm15
    andpd  abs_mask(%rip), %xmm15
    maxsd  const_1e_99(%rip), %xmm15
    # beta = d / denom_beta
    movsd  %xmm14, %xmm10
    divsd  %xmm15, %xmm10
    # term1 = (0.85 - beta) / 0.1
    movsd  const_0_85(%rip), %xmm15
    subsd  %xmm10, %xmm15
    divsd  const_0_10(%rip), %xmm15
    maxsd  const_0_0(%rip), %xmm15
    minsd  const_1_0(%rip), %xmm15
    # z = d / (gamma[i] * p[i])
    mulsd  %xmm2, %xmm11         # xmm11 = gamma[i] * p[i]
    divsd  %xmm11, %xmm14        # xmm14 = z
    # term2 = (0.75 - z) / 0.5
    movsd  const_0_75(%rip), %xmm11
    subsd  %xmm14, %xmm11
    divsd  const_0_50(%rip), %xmm11
    minsd  const_1_0(%rip), %xmm11
    # val = max(term1, term2)
    maxsd  %xmm11, %xmm15
    movsd  %xmm15, %xmm14
    jmp    .Lval1_done
.Lval1_else:
    movsd  const_1_0(%rip), %xmm14
.Lval1_done:

    # ========== val2 for j = i+1 (result in xmm15) ==========
    ucomisd %xmm7, %xmm9         # xvel[i+2] vs xvel[i]
    jae    .Lval2_else
    # d = fabs(p[i+2] - p[i])
    movsd  %xmm4, %xmm15
    subsd  %xmm2, %xmm15
    andpd  abs_mask(%rip), %xmm15
    # denom_beta = fabs(p[i+3] - p[i-1])
    movsd  200(%r8), %xmm11
    subsd  %xmm1, %xmm11
    andpd  abs_mask(%rip), %xmm11
    maxsd  const_1e_99(%rip), %xmm11
    # beta = d / denom_beta
    movsd  %xmm15, %xmm10
    divsd  %xmm11, %xmm10
    # term1 = (0.85 - beta) / 0.1
    movsd  const_0_85(%rip), %xmm11
    subsd  %xmm10, %xmm11
    divsd  const_0_10(%rip), %xmm11
    maxsd  const_0_0(%rip), %xmm11
    minsd  const_1_0(%rip), %xmm11
    # z = d / (gamma[i+1] * p[i+1])
    mulsd  %xmm3, %xmm12         # xmm12 = gamma[i+1] * p[i+1]
    divsd  %xmm12, %xmm15        # xmm15 = z
    # term2 = (0.75 - z) / 0.5
    movsd  const_0_75(%rip), %xmm12
    subsd  %xmm15, %xmm12
    divsd  const_0_50(%rip), %xmm12
    minsd  const_1_0(%rip), %xmm12
    # val = max(term1, term2)
    maxsd  %xmm12, %xmm11
    movsd  %xmm11, %xmm15
    jmp    .Lval2_done
.Lval2_else:
    movsd  const_1_0(%rip), %xmm15
.Lval2_done:

    # flat[i] = min(val0, val1, val2)
    minsd  %xmm14, %xmm13
    minsd  %xmm15, %xmm13
    movsd  %xmm13, (%rdx)

    # Advance to next cell
    add    $56, %r8              # cur_base += 56
    add    $8, %rdx              # flat++
    dec    %rcx
    jnz    .Lloop

.Lend:
    ret
.size spark_flattening, .-spark_flattening
