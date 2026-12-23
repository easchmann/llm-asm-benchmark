    .text
    .globl spark_flattening
    .type spark_flattening, @function

    # Constants (double precision)
    .align 8
.Lc_1e_99:
    .quad 1e-99
.Lc_0_85:
    .quad 0.85
.Lc_0_75:
    .quad 0.75
.Lc_1_0:
    .quad 1.0
.Lc_0_0:
    .quad 0.0
.Lc_10_0:
    .quad 10.0
.Lc_8_5:
    .quad 8.5
.Lc_2_0:
    .quad 2.0
.Lc_1_5:
    .quad 1.5
.Lc_sign_mask:
    .quad 0x7FFFFFFFFFFFFFFF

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

    # --- j = i - 1 ---
    movl    %ecx, %r8d
    subl    $1, %r8d      # j = i - 1
    imulq   $56, %r8      # r8 = 56*j
    addq    $168, %r8     # r8 = 56*(j+3)

    # Load values relative to base = 56*(j+3)
    # Offsets:
    # p[j-2]: -80
    # p[j-1]: -24
    # p[j]:   32
    # p[j+1]: 88
    # p[j+2]: 144
    # u[j-1]: -48
    # u[j+1]: 64
    # gamma[j]: 40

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
    movsd   %xmm4, %xmm9        # save d1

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
    movsd   %xmm9, %xmm4        # restore d1
    divsd   %xmm10, %xmm4       # xmm4 = beta

    # f1 = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    # = max(0, min(1, (0.85 - beta) / 0.1))
    # = max(0, min(1, 8.5 - 10*beta))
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
    movsd   %xmm10, %xmm4
    jmp     .L_f1_done_j1
.L_f1_ge1_j1:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f1_done_j1
.L_f1_le0_j1:
    xorpd   %xmm4, %xmm4
.L_f1_done_j1:
    movsd   %xmm4, %xmm12       # save f1

    # Check u[j+1] < u[j-1]
    comisd  %xmm6, %xmm7
    jae     .L_f_is_1_j1
    # z = d1 / (gamma * p[j])
    mulsd   %xmm3, %xmm8        # xmm8 = gamma * p[j]
    movsd   %xmm9, %xmm4        # xmm4 = d1
    divsd   %xmm8, %xmm4        # xmm4 = z
    # f2 = max(0, min(1, (0.75 - z) / (0.75 - 0.25)))
    # = max(0, min(1, (0.75 - z) / 0.5))
    # = max(0, min(1, 1.5 - 2*z))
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
    movsd   %xmm10, %xmm4
    jmp     .L_f2_done_j1
.L_f2_ge1_j1:
    movsd   .Lc_1_0(%rip), %xmm4
    jmp     .L_f2_done_j1
.L_f2_le0_j1:
    xorpd   %xmm4, %xmm4
.L_f2_done_j1:
    # f = max(f1, f2)
    comisd  %xmm4, %xmm12
    jbe     .L_f_max_j1
    movsd   %xmm12, %xmm4
.L_f_max_j1:
    jmp     .L_f_done_j1

.L_f_is_1_j1:
    movsd   .Lc_1_0(%rip), %xmm4

.L_f_done_j1:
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

    # d1 = |p[j+1] - p[j-1]|
    subsd   %xmm2, %xmm4
    andpd   %xmm15, %xmm4
    movsd   %xmm4, %xmm9        # save d1

    # d2 = |p[j+2] - p[j-2]|
    subsd   %xmm1, %xmm5
    andpd   %xmm15, %xmm5

    # denom = max(d2, 1e-99)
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
    movsd   %xmm4, %xmm12       # save f1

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
    comisd  %xmm4, %xmm12
    jbe     .L_f_max_j2
    movsd   %xmm12, %xmm4
.L_f_max_j2:
    jmp     .L_f_done_j2

.L_f_is_1_j2:
    movsd   .Lc_1_0(%rip), %xmm4

.L_f_done_j2:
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
    jmp     .L_f_done_j3

.L_f_is_1_j3:
    movsd   .Lc_1_0(%rip), %xmm4

.L_f_done_j3:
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
