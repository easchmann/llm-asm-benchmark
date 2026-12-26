    .text
    .globl spark_flattening
    .type spark_flattening, @function

    # Constants
    .align 8
    .Lc_1e_99:
    .dqu 1e-99
    .Lc_0_85:
    .dqu 0.85
    .Lc_0_75:
    .dqu 0.75
    .Lc_1_0:
    .dqu 1.0
    .Lc_0_0:
    .dqu 0.0
    .Lc_10_0:
    .dqu 10.0
    .Lc_8_5:
    .dqu 8.5
    .Lc_2_0:
    .dqu 2.0
    .Lc_1_5:
    .dqu 1.5
    .Lc_sign_mask:
    .dqu 0x7FFFFFFFFFFFFFFF

spark_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r12      # r12 = n
    testq   %r12, %r12
    jle     .L_end

    movq    %rsi, %r13      # r13 = q
    movq    %rdx, %r14      # r14 = flat
    xorl    %ecx, %ecx      # i = 0

    # Load sign mask for fabs
    movq    .Lc_sign_mask(%rip), %xmm15

.L_outer_loop:
    # i is in %ecx
    # Compute m = 1.0
    movsd   .Lc_1_0(%rip), %xmm0   # m = 1.0

    # We need to compute f(j) for j = i-1, i, i+1
    # and take the minimum.

    # Helper: compute f for a given j, result in %xmm4
    # We'll do this three times.

    # --- j = i - 1 ---
    movl    %ecx, %r8d
    subl    $1, %r8d      # j = i - 1
    # 56 * (j + 3) = 56*j + 168
    imulq   $56, %r8      # r8 = 56*j
    addq    $168, %r8     # r8 = 56*(j+3) = base offset for cell j

    # Load values:
    # p[j-2] at q + 56*((j-2)+3) + 32 = q + 56*(j+1) + 32 = q + 56*j + 56 + 32
    # p[j-1] at q + 56*(j+2) + 32 = q + 56*j + 112 + 32
    # p[j]   at q + 56*(j+3) + 32 = q + 56*j + 168 + 32
    # p[j+1] at q + 56*(j+4) + 32 = q + 56*j + 224 + 32
    # p[j+2] at q + 56*(j+5) + 32 = q + 56*j + 280 + 32
    # u[j-1] at q + 56*(j+2) + 8  = q + 56*j + 112 + 8
    # u[j+1] at q + 56*(j+4) + 8  = q + 56*j + 224 + 8
    # gamma[j] at q + 56*(j+3) + 40 = q + 56*j + 168 + 40

    # r8 = 56*j + 168
    # p[j-2]: r8 - 112 + 32 = r8 - 80  => but let me recompute
    # 56*j + 168 = base
    # p[j-2] offset from base: 56*((j-2)+3) + 32 - (56*(j+3)) = 56*(j+1) + 32 - 56*j - 168 = 56 + 32 - 168 = -80
    # p[j-1] offset: 56*(j+2) + 32 - 56*j - 168 = 112 + 32 - 168 = -24
    # p[j]   offset: 0 + 32 = 32  -> wait: 56*(j+3)+32 - (56*(j+3)) = 32
    # p[j+1] offset: 56*(j+4)+32 - 56*j - 168 = 224 + 32 - 168 = 88
    # p[j+2] offset: 56*(j+5)+32 - 56*j - 168 = 280 + 32 - 168 = 144
    # u[j-1] offset: 56*(j+2)+8 - 56*j - 168 = 112 + 8 - 168 = -48
    # u[j+1] offset: 56*(j+4)+8 - 56*j - 168 = 224 + 8 - 168 = 64
    # gamma[j] offset: 56*(j+3)+40 - 56*j - 168 = 168 + 40 - 168 = 40

    movsd   -80(%rsi, %r8),  %xmm1    # p[j-2]
    movsd   -24(%rsi, %r8),  %xmm2    # p[j-1]
    movsd   32(%rsi, %r8),   %xmm3    # p[j]
    movsd   88(%rsi, %r8),   %xmm4    # p[j+1]
    movsd   144(%rsi, %r8),  %xmm5    # p[j+2]
    movsd   -48(%rsi, %r8),  %xmm6    # u[j-1]
    movsd   64(%rsi, %r8),   %xmm7    # u[j+1]
    movsd   40(%rsi, %r8),   %xmm8    # gamma[j]

    # d1 = |p[j+1] - p[j-1]|
    subsd   %xmm2, %xmm4        # xmm4 = p[j+1] - p[j-1]
    andpd   %xmm15, %xmm4       # xmm4 = d1
    # Save d1
    movsd   %xmm4, %xmm9        # xmm9 = d1 (save)

    # d2 = |p[j+2] - p[j-2]|
    subsd   %xmm1, %xmm5        # xmm5 = p[j+2] - p[j-2]
    andpd   %xmm15, %xmm5       # xmm5 = d2

    # denom = max(d2, 1e-99)
    movsd   .Lc_1e_99(%rip), %xmm10
    comisd  %xmm10, %xmm5
    jb      .L_use_1e99_j1
    movsd   %xmm5, %xmm10
.L_use_1e99_j1:
    # beta = d1 / denom
    movsd   %xmm9, %xmm4        # restore d1 to xmm4
    divsd   %xmm10, %xmm4       # xmm4 = beta

    # f1 = max(0, min(1, 8.5 - 10*beta))
    movsd   .Lc_10_0(%rip), %xmm10
    mulsd   %xmm10, %xmm4       # xmm4 = 10*beta
    movsd   .Lc_8_5(%rip), %xmm10
    subsd   %xmm4, %xmm10       # xmm10 = 8.5 - 10*beta

    # clamp to [0,1]
    movsd   .Lc_1_0(%rip), %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f1_ge1_j1
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f1_le0_j1
    # 0 < f1 < 1
    movsd   %xmm10, %xmm4       # f1 in xmm4
    jmp     .L_f1_done_j1
.L_f1_ge1_j1:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f1_done_j1
.L_f1_le0_j1:
    xorpd   %xmm4, %xmm4
.L_f1_done_j1:
    # Check u[j+1] < u[j-1]
    comisd  %xmm6, %xmm7
    jae     .L_f_is_1_j1
    # z = d1 / (gamma * p[j])
    mulsd   %xmm3, %xmm8        # xmm8 = gamma * p[j]
    movsd   %xmm9, %xmm4        # xmm4 = d1
    divsd   %xmm8, %xmm4        # xmm4 = z
    # f2 = max(0, min(1, 1.5 - 2*z))
    movsd   .Lc_2_0(%rip), %xmm10
    mulsd   %xmm10, %xmm4       # xmm4 = 2*z
    movsd   .Lc_1_5(%rip), %xmm10
    subsd   %xmm4, %xmm10       # xmm10 = 1.5 - 2*z
    # clamp to [0,1]
    movsd   .Lc_1_0(%rip), %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f2_ge1_j1
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f2_le0_j1
    # 0 < f2 < 1
    movsd   %xmm10, %xmm4       # f2 in xmm4
    jmp     .L_f2_done_j1
.L_f2_ge1_j1:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f2_done_j1
.L_f2_le0_j1:
    xorpd   %xmm4, %xmm4
.L_f2_done_j1:
    # f = max(f1, f2)
    # f1 is... we lost it. We need to save f1. Let me restructure.
    # Actually, I need f1 saved. Let me save it before computing f2.
    # This is getting complicated. Let me save f1 to memory or another register.

    # I realize I need to save f1. Let me use %xmm12 for f1.
    # Let me redo this part more carefully.

.L_f_is_1_j1:
    movsd   .Lc_1_0(%rip), %xmm4   # f = 1.0

    # m = min(m, f)
    comisd  %xmm4, %xmm0
    jbe     .L_m_update_j1
    movsd   %xmm4, %xmm0
.L_m_update_j1:

    # --- j = i ---
    movl    %ecx, %r8d      # j = i
    imulq   $56, %r8        # r8 = 56*j
    addq    $168, %r8       # r8 = 56*(j+3)

    movsd   -80(%rsi, %r8),  %xmm1    # p[j-2]
    movsd   -24(%rsi, %r8),  %xmm2    # p[j-1]
    movsd   32(%rsi, %r8),   %xmm3    # p[j]
    movsd   88(%rsi, %r8),   %xmm4    # p[j+1]
    movsd   144(%rsi, %r8),  %xmm5    # p[j+2]
    movsd   -48(%rsi, %r8),  %xmm6    # u[j-1]
    movsd   64(%rsi, %r8),   %xmm7    # u[j+1]
    movsd   40(%rsi, %r8),   %xmm8    # gamma[j]

    subsd   %xmm2, %xmm4
    andpd   %xmm15, %xmm4       # d1
    movsd   %xmm4, %xmm9        # save d1

    subsd   %xmm1, %xmm5
    andpd   %xmm15, %xmm5       # d2

    movsd   .Lc_1e_99(%rip), %xmm10
    comisd  %xmm10, %xmm5
    jb      .L_use_1e99_j2
    movsd   %xmm5, %xmm10
.L_use_1e99_j2:
    movsd   %xmm9, %xmm4
    divsd   %xmm10, %xmm4       # beta

    movsd   .Lc_10_0(%rip), %xmm10
    mulsd   %xmm10, %xmm4
    movsd   .Lc_8_5(%rip), %xmm10
    subsd   %xmm4, %xmm10       # 8.5 - 10*beta

    movsd   .Lc_1_0(%rip), %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f1_ge1_j2
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f1_le0_j2
    movsd   %xmm10, %xmm4
    jmp     .L_f1_done_j2
.L_f1_ge1_j2:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f1_done_j2
.L_f1_le0_j2:
    xorpd   %xmm4, %xmm4
.L_f1_done_j2:
    movsd   %xmm4, %xmm12       # save f1 in xmm12

    comisd  %xmm6, %xmm7
    jae     .L_f_is_1_j2
    mulsd   %xmm3, %xmm8
    movsd   %xmm9, %xmm4
    divsd   %xmm8, %xmm4        # z
    movsd   .Lc_2_0(%rip), %xmm10
    mulsd   %xmm10, %xmm4
    movsd   .Lc_1_5(%rip), %xmm10
    subsd   %xmm4, %xmm10       # 1.5 - 2*z
    movsd   .Lc_1_0(%rip), %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f2_ge1_j2
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f2_le0_j2
    movsd   %xmm10, %xmm4
    jmp     .L_f2_done_j2
.L_f2_ge1_j2:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f2_done_j2
.L_f2_le0_j2:
    xorpd   %xmm4, %xmm4
.L_f2_done_j2:
    # f = max(f1, f2)
    comisd  %xmm4, %xmm12
    jbe     .L_f_max_j2
    movsd   %xmm12, %xmm4
.L_f_max_j2:

.L_f_is_1_j2:
    movsd   .Lc_1_0(%rip), %xmm4

    comisd  %xmm4, %xmm0
    jbe     .L_m_update_j2
    movsd   %xmm4, %xmm0
.L_m_update_j2:

    # --- j = i + 1 ---
    movl    %ecx, %r8d
    addl    $1, %r8d      # j = i + 1
    imulq   $56, %r8
    addq    $168, %r8

    movsd   -80(%rsi, %r8),  %xmm1
    movsd   -24(%rsi, %r8),  %xmm2
    movsd   32(%rsi, %r8),   %xmm3
    movsd   88(%rsi, %r8),   %xmm4
    movsd   144(%rsi, %r8),  %xmm5
    movsd   -48(%rsi, %r8),  %xmm6
    movsd   64(%rsi, %r8),   %xmm7
    movsd   40(%rsi, %r8),   %xmm8

    subsd   %xmm2, %xmm4
    andpd   %xmm15, %xmm4
    movsd   %xmm4, %xmm9

    subsd   %xmm1, %xmm5
    andpd   %xmm15, %xmm5

    movsd   .Lc_1e_99(%rip), %xmm10
    comisd  %xmm10, %xmm5
    jb      .L_use_1e99_j3
    movsd   %xmm5, %xmm10
.L_use_1e99_j3:
    movsd   %xmm9, %xmm4
    divsd   %xmm10, %xmm4

    movsd   .Lc_10_0(%rip), %xmm10
    mulsd   %xmm10, %xmm4
    movsd   .Lc_8_5(%rip), %xmm10
    subsd   %xmm4, %xmm10

    movsd   .Lc_1_0(%rip), %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f1_ge1_j3
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f1_le0_j3
    movsd   %xmm10, %xmm4
    jmp     .L_f1_done_j3
.L_f1_ge1_j3:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f1_done_j3
.L_f1_le0_j3:
    xorpd   %xmm4, %xmm4
.L_f1_done_j3:
    movsd   %xmm4, %xmm12

    comisd  %xmm6, %xmm7
    jae     .L_f_is_1_j3
    mulsd   %xmm3, %xmm8
    movsd   %xmm9, %xmm4
    divsd   %xmm8, %xmm4
    movsd   .Lc_2_0(%rip), %xmm10
    mulsd   %xmm10, %xmm4
    movsd   .Lc_1_5(%rip), %xmm10
    subsd   %xmm4, %xmm10
    movsd   .Lc_1_0(%rip), %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f2_ge1_j3
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm10
    jbe     .L_f2_le0_j3
    movsd   %xmm10, %xmm4
    jmp     .L_f2_done_j3
.L_f2_ge1_j3:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f2_done_j3
.L_f2_le0_j3:
    xorpd   %xmm4, %xmm4
.L_f2_done_j3:
    comisd  %xmm4, %xmm12
    jbe     .L_f_max_j3
    movsd   %xmm12, %xmm4
.L_f_max_j3:

.L_f_is_1_j3:
    movsd   .Lc_1_0(%rip), %xmm4

    comisd  %xmm4, %xmm0
    jbe     .L_m_update_j3
    movsd   %xmm4, %xmm0
.L_m_update_j3:

    # Store flat[i] = m
    movsd   %xmm0, (%r14, %rcx, 8)

    # Next i
    addl    $1, %ecx
    cmpl    %r12d, %ecx
    jl      .L_outer_loop

.L_end:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spark_flattening, .-spark_flattening
