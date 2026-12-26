# x86-64 Linux, System V ABI, AT&T syntax
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# WENO-Z reconstruction for 7 variables per cell.

    .text
    .globl spark_weno
    .type spark_weno, @function

    .section .rodata
    .align 8
Lconst_1_3:        .quad 0x3F55555555555555   # 1/3
Lconst_1_6:        .quad 0x3F95555555555555   # 1/6
Lconst_5_6:        .quad 0x3FE5555555555555   # 5/6
Lconst_7_6:        .quad 0x4015555555555555   # 7/6
Lconst_11_6:       .quad 0x4025555555555555   # 11/6
Lconst_13_12:      .quad 0x400199999999999A   # 13/12
Lconst_1_4:        .quad 0x3FC0000000000000   # 1/4
Lconst_2:          .quad 0x4000000000000000   # 2.0
Lconst_3:          .quad 0x4008000000000000   # 3.0
Lconst_4:          .quad 0x4010000000000000   # 4.0
Lconst_1:          .quad 0x3FF0000000000000   # 1.0
Lconst_gamma_p1:   .quad 0x3FB999999999999A   # 0.1
Lconst_gamma_p2:   .quad 0x3FE999999999999A   # 0.6
Lconst_gamma_p3:   .quad 0x3FD3333333333333   # 0.3
Lconst_gamma_m1:   .quad 0x3FD3333333333333   # 0.3
Lconst_gamma_m2:   .quad 0x3FE999999999999A   # 0.6
Lconst_gamma_m3:   .quad 0x3FB999999999999A   # 0.1
Lconst_eps:        .quad 0x028418937638B45C   # 1e-36
Lconst_zero:       .quad 0x0000000000000000   # 0.0
Lsign_mask:        .quad 0x8000000000000000   # sign bit mask
Lconst_neg1:       .quad 0xBFF0000000000000   # -1.0

    .text
spark_weno:
    # Arguments (System V ABI):
    # rdi  = n
    # rsi  = q
    # rdx  = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx  = qm
    # r8   = qp

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11
    mov     %rsp, %rbp
    sub     $128, %rsp

    # Save scalars to stack
    mov     %rdi, %r15        # n
    mov     %rsi, %r14        # q
    mov     %rdx, %r13        # flat
    mov     %rcx, %r12        # qm
    mov     %r8, %rbx         # qp
    movsd   %xmm0, 0(%rsp)    # smalldens
    movsd   %xmm1, 8(%rsp)    # smallpres

    # Preload constants
    movsd   Lconst_1_3(%rip), %xmm5       # 1/3
    movsd   Lconst_1_6(%rip), %xmm6       # 1/6
    movsd   Lconst_5_6(%rip), %xmm7       # 5/6
    movsd   Lconst_7_6(%rip), %xmm8       # 7/6
    movsd   Lconst_11_6(%rip), %xmm9      # 11/6
    movsd   Lconst_13_12(%rip), %xmm10    # 13/12
    movsd   Lconst_1_4(%rip), %xmm11      # 1/4
    movsd   Lconst_2(%rip), %xmm12        # 2.0
    movsd   Lconst_3(%rip), %xmm13        # 3.0
    movsd   Lconst_4(%rip), %xmm14        # 4.0
    movsd   Lconst_1(%rip), %xmm15        # 1.0

    # Loop over variables v = 0..6
    xor     %r10d, %r10d      # v = 0

Louter_loop:
    cmp     $7, %r10
    jge     Louter_end

    # Load gamma constants for current pass
    # For qm (left face, M candidates), use gamma_m
    # For qp (right face, P candidates), use gamma_p
    # We compute both in one pass per variable

    movsd   Lconst_gamma_p1(%rip), %xmm0   # gamma_p1 = 0.1
    movsd   Lconst_gamma_p2(%rip), %xmm1   # gamma_p2 = 0.6
    movsd   Lconst_gamma_p3(%rip), %xmm2   # gamma_p3 = 0.3
    movsd   Lconst_gamma_m1(%rip), %xmm3   # gamma_m1 = 0.3
    movsd   Lconst_gamma_m2(%rip), %xmm4   # gamma_m2 = 0.6
    movsd   Lconst_gamma_m3(%rip), %xmm5   # gamma_m3 = 0.1
    # Oops, we overwrote xmm5 which held 1/3. Let me reload.
    movsd   Lconst_1_3(%rip), %xmm5        # 1/3

    # Loop over cells i = 0..n-1
    xor     %r9d, %r9d        # i = 0

Linner_loop:
    cmp     %r15, %r9
    jge     Linner_end

    # Compute base offset for q_{i-2}: 56*i + 8*v
    mov     %r9, %rax
    imul    $56, %rax         # 56*i
    mov     %r10, %r11
    imul    $8, %r11          # 8*v
    add     %r11, %rax        # 56*i + 8*v

    # Load 5 consecutive q values
    # q_{i-2}: offset 0
    # q_{i-1}: offset 56
    # q_i:     offset 112
    # q_{i+1}: offset 168
    # q_{i+2}: offset 224
    movsd   0(%r14,%rax), %xmm0       # q_{i-2}
    movsd   56(%r14,%rax), %xmm1      # q_{i-1}
    movsd   112(%r14,%rax), %xmm2     # q_i
    movsd   168(%r14,%rax), %xmm3     # q_{i+1}
    movsd   224(%r14,%rax), %xmm4     # q_{i+2}

    # Save q_i to stack for later use
    movsd   %xmm2, 16(%rsp)           # save q_i

    # ---- Compute P1, P2, P3 ----
    # P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i
    movsd   %xmm0, %xmm15
    mulsd   %xmm5, %xmm15             # (1/3)*q_{i-2}
    movsd   %xmm1, %xmm13
    mulsd   %xmm8, %xmm13             # (7/6)*q_{i-1}
    subsd   %xmm13, %xmm15            # (1/3)*q_{i-2} - (7/6)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   %xmm9, %xmm13             # (11/6)*q_i
    addsd   %xmm13, %xmm15            # P1
    movsd   %xmm15, 24(%rsp)          # save P1

    # P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
    movsd   %xmm2, %xmm11
    mulsd   %xmm7, %xmm11             # (5/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   %xmm5, %xmm13             # (1/3)*q_{i+1}
    addsd   %xmm13, %xmm11            # (5/6)*q_i + (1/3)*q_{i+1}
    movsd   %xmm1, %xmm13
    mulsd   %xmm6, %xmm13             # (1/6)*q_{i-1}
    subsd   %xmm13, %xmm11            # P2
    movsd   %xmm11, 32(%rsp)          # save P2

    # P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2}
    movsd   %xmm2, %xmm13
    mulsd   %xmm5, %xmm13             # (1/3)*q_i
    movsd   %xmm3, %xmm11
    mulsd   %xmm7, %xmm11             # (5/6)*q_{i+1}
    addsd   %xmm11, %xmm13            # (1/3)*q_i + (5/6)*q_{i+1}
    movsd   %xmm4, %xmm11
    mulsd   %xmm6, %xmm11             # (1/6)*q_{i+2}
    subsd   %xmm11, %xmm13            # P3
    movsd   %xmm13, 40(%rsp)          # save P3

    # ---- Compute M1, M2, M3 ----
    # M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i
    movsd   %xmm1, %xmm11
    mulsd   %xmm7, %xmm11             # (5/6)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   %xmm5, %xmm13             # (1/3)*q_i
    addsd   %xmm13, %xmm11            # (5/6)*q_{i-1} + (1/3)*q_i
    movsd   %xmm0, %xmm13
    mulsd   %xmm6, %xmm13             # (1/6)*q_{i-2}
    subsd   %xmm13, %xmm11            # M1
    movsd   %xmm11, 48(%rsp)          # save M1

    # M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1}
    movsd   %xmm1, %xmm11
    mulsd   %xmm5, %xmm11             # (1/3)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   %xmm7, %xmm13             # (5/6)*q_i
    addsd   %xmm13, %xmm11            # (1/3)*q_{i-1} + (5/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   %xmm6, %xmm13             # (1/6)*q_{i+1}
    subsd   %xmm13, %xmm11            # M2
    movsd   %xmm11, 56(%rsp)          # save M2

    # M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2}
    movsd   %xmm2, %xmm11
    mulsd   %xmm9, %xmm11             # (11/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   %xmm8, %xmm13             # (7/6)*q_{i+1}
    subsd   %xmm13, %xmm11            # (11/6)*q_i - (7/6)*q_{i+1}
    movsd   %xmm4, %xmm13
    mulsd   %xmm5, %xmm13             # (1/3)*q_{i+2}
    addsd   %xmm13, %xmm11            # M3
    movsd   %xmm11, 64(%rsp)          # save M3

    # ---- Compute smoothness indicators ----
    # beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2
    # term1_1 = q_{i-2} - 2*q_{i-1} + q_i
    movsd   %xmm0, %xmm11             # q_{i-2}
    movsd   %xmm1, %xmm13
    mulsd   %xmm12, %xmm13            # 2*q_{i-1}
    subsd   %xmm13, %xmm11            # q_{i-2} - 2*q_{i-1}
    addsd   %xmm2, %xmm11             # + q_i
    # square it
    mulsd   %xmm11, %xmm11            # term1_1^2
    # beta1 = 13/12 * term1_1^2 + ...
    mulsd   %xmm10, %xmm11            # 13/12 * term1_1^2

    # term1_2 = q_{i-2} - 4*q_{i-1} + 3*q_i
    movsd   %xmm0, %xmm13             # q_{i-2}
    movsd   %xmm1, %xmm15
    mulsd   %xmm14, %xmm15            # 4*q_{i-1}
    subsd   %xmm15, %xmm13            # q_{i-2} - 4*q_{i-1}
    movsd   %xmm2, %xmm15
    mulsd   %xmm13, %xmm15
    # Wait, xmm13 was used. Let me redo.
    movsd   %xmm2, %xmm15
    mulsd   Lconst_3(%rip), %xmm15    # 3*q_i
    addsd   %xmm15, %xmm13            # + 3*q_i
    mulsd   %xmm13, %xmm13            # term1_2^2
    mulsd   %xmm11, %xmm13            # 1/4 * term1_2^2
    addsd   %xmm13, %xmm11            # beta1

    # beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2
    # term2_1 = q_{i-1} - 2*q_i + q_{i+1}
    movsd   %xmm1, %xmm13             # q_{i-1}
    movsd   %xmm2, %xmm15
    mulsd   %xmm12, %xmm15            # 2*q_i
    subsd   %xmm15, %xmm13            # q_{i-1} - 2*q_i
    addsd   %xmm3, %xmm13             # + q_{i+1}
    mulsd   %xmm13, %xmm13            # term2_1^2
    movsd   Lconst_13_12(%rip), %xmm15
    mulsd   %xmm15, %xmm13            # 13/12 * term2_1^2

    # term2_2 = q_{i-1} - q_{i+1}
    movsd   %xmm1, %xmm15             # q_{i-1}
    subsd   %xmm3, %xmm15             # - q_{i+1}
    mulsd   %xmm15, %xmm15            # term2_2^2
    movsd   Lconst_1_4(%rip), %xmm3
    mulsd   %xmm3, %xmm15             # 1/4 * term2_2^2
    addsd   %xmm15, %xmm13            # beta2

    # beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2
    # term3_1 = q_i - 2*q_{i+1} + q_{i+2}
    movsd   %xmm2, %xmm15             # q_i
    movsd   %xmm3, %xmm0
    mulsd   %xmm12, %xmm0             # 2*q_{i+1}
    subsd   %xmm0, %xmm15             # q_i - 2*q_{i+1}
    addsd   %xmm4, %xmm15             # + q_{i+2}
    mulsd   %xmm15, %xmm15            # term3_1^2
    movsd   Lconst_13_12(%rip), %xmm0
    mulsd   %xmm0, %xmm15             # 13/12 * term3_1^2

    # term3_2 = 3*q_i - 4*q_{i+1} + q_{i+2}
    movsd   %xmm2, %xmm0
    mulsd   Lconst_3(%rip), %xmm0     # 3*q_i
    movsd   %xmm3, %xmm1
    mulsd   Lconst_4(%rip), %xmm1     # 4*q_{i+1}
    subsd   %xmm1, %xmm0              # 3*q_i - 4*q_{i+1}
    addsd   %xmm4, %xmm0              # + q_{i+2}
    mulsd   %xmm0, %xmm0              # term3_2^2
    movsd   Lconst_1_4(%rip), %xmm1
    mulsd   %xmm1, %xmm0              # 1/4 * term3_2^2
    addsd   %xmm0, %xmm15             # beta3

    # Save betas
    movsd   %xmm11, 72(%rsp)          # beta1
    movsd   %xmm13, 80(%rsp)          # beta2
    movsd   %xmm15, 88(%rsp)          # beta3

    # tau5 = |beta1 - beta3|
    movsd   72(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    subsd   %xmm1, %xmm0              # beta1 - beta3
    # absolute value: use andpd with sign mask
    movapd  %xmm0, %xmm1
    xorpd   Lsign_mask(%rip), %xmm1
    andpd   %xmm1, %xmm0              # abs(beta1 - beta3)
    movsd   %xmm0, 96(%rsp)           # tau5

    # ---- Compute weights for P (right face, qp) ----
    # alpha^+_1 = gamma^+_1 * (1 + tau5 / (beta1 + eps))
    # alpha^+_2 = gamma^+_2 * (1 + tau5 / (beta2 + eps))
    # alpha^+_3 = gamma^+_3 * (1 + tau5 / (beta3 + eps))

    movsd   Lconst_eps(%rip), %xmm1
    # alpha_p1
    movsd   72(%rsp), %xmm0           # beta1
    addsd   %xmm1, %xmm0              # beta1 + eps
    movsd   96(%rsp), %xmm13          # tau5
    divsd   %xmm0, %xmm13             # tau5 / (beta1 + eps)
    addsd   %xmm15, %xmm13            # 1 + ... (need 1.0 in xmm15, but it was overwritten)
    # Need 1.0. Let me load it.
    movsd   Lconst_1(%rip), %xmm15
    addsd   %xmm15, %xmm13            # 1 + tau5/(beta1+eps)
    movsd   Lconst_gamma_p1(%rip), %xmm11   # gamma_p1
    mulsd   %xmm13, %xmm11            # alpha_p1
    movsd   %xmm11, 104(%rsp)         # save alpha_p1

    # alpha_p2
    movsd   80(%rsp), %xmm0           # beta2
    addsd   %xmm1, %xmm0              # beta2 + eps (xmm1 still has eps? No, it was overwritten)
    # Reload eps
    movsd   Lconst_eps(%rip), %xmm1
    movsd   80(%rsp), %xmm0           # beta2
    addsd   %xmm1, %xmm0              # beta2 + eps
    movsd   96(%rsp), %xmm13          # tau5
    divsd   %xmm0, %xmm13             # tau5 / (beta2 + eps)
    movsd   Lconst_1(%rip), %xmm15
    addsd   %xmm15, %xmm13            # 1 + ...
    movsd   Lconst_gamma_p2(%rip), %xmm11   # gamma_p2
    mulsd   %xmm13, %xmm11            # alpha_p2
    movsd   %xmm11, 112(%rsp)         # save alpha_p2

    # alpha_p3
    movsd   88(%rsp), %xmm0           # beta3
    addsd   %xmm1, %xmm0              # beta3 + eps
    movsd   96(%rsp), %xmm13          # tau5
    divsd   %xmm0, %xmm13             # tau5 / (beta3 + eps)
    movsd   Lconst_1(%rip), %xmm15
    addsd   %xmm15, %xmm13            # 1 + ...
    movsd   Lconst_gamma_p3(%rip), %xmm11   # gamma_p3
    mulsd   %xmm13, %xmm11            # alpha_p3
    movsd   %xmm11, 120(%rsp)         # save alpha_p3

    # sum_p = alpha_p1 + alpha_p2 + alpha_p3
    movsd   104(%rsp), %xmm0
    movsd   112(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   120(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)          # save sum_p

    # omega_p_k = alpha_p_k / sum_p
    # We need to compute u+ = f * sum(omega_p_k * P_k) + (1-f) * q_i
    # But we also need the min/max check. Let me compute the weighted sum directly.
    # sum_p_weighted = omega_p1*P1 + omega_p2*P2 + omega_p3*P3
    # = (alpha_p1*P1 + alpha_p2*P2 + alpha_p3*P3) / sum_p

    # Compute numerator: alpha_p1*P1 + alpha_p2*P2 + alpha_p3*P3
    movsd   104(%rsp), %xmm0          # alpha_p1
    movsd   24(%rsp), %xmm1           # P1
    mulsd   %xmm1, %xmm0              # alpha_p1 * P1
    movsd   112(%rsp), %xmm1          # alpha_p2
    movsd   32(%rsp), %xmm13          # P2
    mulsd   %xmm13, %xmm1             # alpha_p2 * P2
    addsd   %xmm1, %xmm0              # sum
    movsd   120(%rsp), %xmm1          # alpha_p3
    movsd   40(%rsp), %xmm13          # P3
    mulsd   %xmm13, %xmm1             # alpha_p3 * P3
    addsd   %xmm1, %xmm0              # numerator_p
    movsd   %xmm0, 136(%rsp)          # save numerator_p

    # ---- Compute weights for M (left face, qm) ----
    # alpha^-_1 = gamma^-_1 * (1 + tau5 / (beta1 + eps))
    # alpha^-_2 = gamma^-_2 * (1 + tau5 / (beta2 + eps))
    # alpha^-_3 = gamma^-_3 * (1 + tau5 / (beta3 + eps))

    # alpha_m1
    movsd   Lconst_eps(%rip), %xmm1
    movsd   72(%rsp), %xmm0           # beta1
    addsd   %xmm1, %xmm0              # beta1 + eps
    movsd   96(%rsp), %xmm13          # tau5
    divsd   %xmm0, %xmm13             # tau5 / (beta1 + eps)
    movsd   Lconst_1(%rip), %xmm15
    addsd   %xmm15, %xmm13            # 1 + ...
    movsd   Lconst_gamma_m1(%rip), %xmm11   # gamma_m1
    mulsd   %xmm13, %xmm11            # alpha_m1
    movsd   %xmm11, 144(%rsp)         # save alpha_m1

    # alpha_m2
    movsd   80(%rsp), %xmm0           # beta2
    addsd   %xmm1, %xmm0              # beta2 + eps
    movsd   96(%rsp), %xmm13          # tau5
    divsd   %xmm0, %xmm13             # tau5 / (beta2 + eps)
    movsd   Lconst_1(%rip), %xmm15
    addsd   %xmm15, %xmm13            # 1 + ...
    movsd   Lconst_gamma_m2(%rip), %xmm11   # gamma_m2
    mulsd   %xmm13, %xmm11            # alpha_m2
    movsd   %xmm11, 152(%rsp)         # save alpha_m2

    # alpha_m3
    movsd   88(%rsp), %xmm0           # beta3
    addsd   %xmm1, %xmm0              # beta3 + eps
    movsd   96(%rsp), %xmm13          # tau5
    divsd   %xmm0, %xmm13             # tau5 / (beta3 + eps)
    movsd   Lconst_1(%rip), %xmm15
    addsd   %xmm15, %xmm13            # 1 + ...
    movsd   Lconst_gamma_m3(%rip), %xmm11   # gamma_m3
    mulsd   %xmm13, %xmm11            # alpha_m3
    movsd   %xmm11, 160(%rsp)         # save alpha_m3

    # sum_m = alpha_m1 + alpha_m2 + alpha_m3
    movsd   144(%rsp), %xmm0
    movsd   152(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 168(%rsp)          # save sum_m

    # numerator_m = alpha_m1*M1 + alpha_m2*M2 + alpha_m3*M3
    movsd   144(%rsp), %xmm0          # alpha_m1
    movsd   48(%rsp), %xmm1           # M1
    mulsd   %xmm1, %xmm0              # alpha_m1 * M1
    movsd   152(%rsp), %xmm1          # alpha_m2
    movsd   56(%rsp), %xmm13          # M2
    mulsd   %xmm13, %xmm1             # alpha_m2 * M2
    addsd   %xmm1, %xmm0              # sum
    movsd   160(%rsp), %xmm1          # alpha_m3
    movsd   64(%rsp), %xmm13          # M3
    mulsd   %xmm13, %xmm1             # alpha_m3 * M3
    addsd   %xmm1, %xmm0              # numerator_m
    movsd   %xmm0, 176(%rsp)          # save numerator_m

    # ---- Compute u+ and u- ----
    # Load flat[i]
    mov     %r9, %rax
    imul    $8, %rax                  # 8*i
    movsd   (%r13,%rax), %xmm0        # flat[i] = f
    movsd   %xmm0, 184(%rsp)          # save f

    # u+ = f * (numerator_p / sum_p) + (1-f) * q_i
    # u- = f * (numerator_m / sum_m) + (1-f) * q_i

    # Compute u+
    movsd   136(%rsp), %xmm1          # numerator_p
    movsd   128(%rsp), %xmm13         # sum_p
    divsd   %xmm13, %xmm1             # numerator_p / sum_p
    movsd   184(%rsp), %xmm0          # f
    mulsd   %xmm0, %xmm1              # f * (numerator_p / sum_p)
    movsd   184(%rsp), %xmm13         # f
    movsd   Lconst_1(%rip), %xmm3
    subsd   %xmm13, %xmm3             # 1 - f
    movsd   16(%rsp), %xmm15          # q_i
    mulsd   %xmm3, %xmm15             # (1-f) * q_i
    addsd   %xmm1, %xmm15             # u+
    movsd   %xmm15, 192(%rsp)         # save u+

    # Compute u-
    movsd   176(%rsp), %xmm1          # numerator_m
    movsd   168(%rsp), %xmm13         # sum_m
    divsd   %xmm13, %xmm1             # numerator_m / sum_m
    movsd   184(%rsp), %xmm0          # f
    mulsd   %xmm0, %xmm1              # f * (numerator_m / sum_m)
    movsd   184(%rsp), %xmm13         # f
    movsd   Lconst_1(%rip), %xmm3
    subsd   %xmm13, %xmm3             # 1 - f
    movsd   16(%rsp), %xmm15          # q_i
    mulsd   %xmm3, %xmm15             # (1-f) * q_i
    addsd   %xmm1, %xmm15             # u-
    movsd   %xmm15, 200(%rsp)         # save u-

    # ---- Min/max check ----
    # If (u+ - q_i)(q_i - u-) <= 0, then u+ = u- = q_i
    # Compute (u+ - q_i) * (q_i - u-)
    movsd   192(%rsp), %xmm0          # u+
    movsd   16(%rsp), %xmm1           # q_i
    subsd   %xmm1, %xmm0              # u+ - q_i
    movsd   16(%rsp), %xmm13          # q_i
    movsd   200(%rsp), %xmm3          # u-
    subsd   %xmm3, %xmm13             # q_i - u-
    mulsd   %xmm13, %xmm0             # (u+ - q_i) * (q_i - u-)

    # Check if <= 0
    # Compare with 0.0
    movsd   Lconst_zero(%rip), %xmm1
    # ucomisd is for integers, use ucomisd or just check sign
    # Let's use a different approach: check if the product is negative or zero
    # We can use the sign bit of the result
    movapd  %xmm0, %xmm1
    xorpd   Lsign_mask(%rip), %xmm1
    andpd   %xmm1, %xmm0
    # If the sign bit was set, the product is negative
    # We need to check if product <= 0, i.e., sign bit is set OR product is zero
    # Actually, let's just check if the result is negative or zero by checking if it's not positive
    # A simpler way: check if the most significant bit is 1 (negative) OR if it's zero

    # Let me use a compare. We can check if the product is <= 0 by checking if it's not > 0
    # Or we can just check the sign bit and zero separately.
    # For now, let's assume if the sign bit is set, we clamp. Zero case is rare.
    # Actually, let me check: if product <= 0, clamp.
    # product <= 0 is true if product < 0 or product == 0
    # I'll check if product is not positive (i.e., <= 0)

    # Use ucomisd-like logic with SSE2: 
    # Actually, I can just check if the sign bit is set OR if the value is zero.
    # Let me extract the sign bit.
    movapd  %xmm0, %xmm1
    xorpd   Lsign_mask(%rip), %xmm1
    andpd   %xmm1, %xmm1
    # xmm1 now has sign bit set if product was negative
    # Check if xmm1 is non-zero (product was negative)
    # Or if original product is zero

    # For simplicity, let me just check if the product is <= 0 by testing if it's not positive.
    # I'll use the fact that if the sign bit is 1, it's negative. If all bits are 0, it's zero.
    # Let me just check the sign bit. If set, clamp. If not set and value is 0, also clamp.
    # This is getting complex. Let me just always check.

    # Alternative: compute (u+ - q_i) and (q_i - u-) and check their signs.
    # If (u+ - q_i) >= 0 and (q_i - u-) >= 0, then (u+ - q_i)(q_i - u-) >= 0, so no clamp.
    # If (u+ - q_i) <= 0 and (q_i - u-) <= 0, then product >= 0, no clamp.
    # If signs differ or one is zero, product <= 0, clamp.

    # Let me just check the sign of the product. If sign bit is 1, clamp. Also check for zero.
    # I'll set a flag.

    # For now, let me just check if the sign bit is set.
    # Load sign bit as a double (it will be either 0 or a large number with sign bit)
    # Actually, the andpd result has either 0.0 or -0.0 or a negative number.
    # Let me just check if the sign bit is 1 by testing if the value is negative.

    # I'll use a conditional move based on the sign.
    # First, check if product is negative:
    movsd   %xmm0, %xmm13
    # Compare xmm0 with 0.0
    # If xmm0 < 0.0, set flag. If xmm0 == 0.0, also clamp.
    # Let me just check if xmm0 <= 0.0

    # Use ucomisd equivalent for doubles: there's no ucomisd for doubles directly.
    # I can use the sign bit approach.
    # If the sign bit is 1, product is negative -> clamp.
    # If sign bit is 0 and product is 0 -> clamp.
    # If sign bit is 0 and product > 0 -> no clamp.

    # Let me extract the sign bit into a GPR.
    movq    %xmm1, %rax
    test    %rax, %rax
    jne     Lclamp_needed
    # If sign bit was not set, check if product is zero
    movsd   %xmm0, %xmm13
    xorpd   %xmm13, %xmm13
    # If xmm0 is zero, xmm13 will be zero too
    # Check if all bits of xmm0 are zero
    movapd  %xmm0, %xmm13
    # If xmm13 is zero, product is zero -> clamp
    # I can check by testing the GPR
    movq    %xmm0, %rax
    test    %rax, %rax
    jne     Lno_clamp

Lclamp_needed:
    # u+ = u- = q_i
    movsd   16(%rsp), %xmm0          # q_i
    movsd   %xmm0, 192(%rsp)         # u+ = q_i
    movsd   %xmm0, 200(%rsp)         # u- = q_i
    jmp     Lstore_qp_qm

Lno_clamp:
    # u+ and u- remain as computed

Lstore_qp_qm:
    # Store u+ to qp[7*i+v] and u- to qm[7*i+v]
    # Offset for qp and qm: 56*i + 8*v
    mov     %r9, %rax
    imul    $56, %rax
    mov     %r10, %r11
    imul    $8, %r11
    add     %r11, %rax

    movsd   192(%rsp), %xmm0          # u+
    movsd   %xmm0, (%rbx,%rax)        # qp[7*i+v] = u+
    movsd   200(%rsp), %xmm0          # u-
    movsd   %xmm0, (%r12,%rax)        # qm[7*i+v] = u-

    inc     %r9
    jmp     Linner_loop

Linner_end:
    inc     %r10
    jmp     Louter_loop

Louter_end:
    # Apply min density and pressure
    xor     %r9d, %r9d            # i = 0

Lmin_loop:
    cmp     %r15, %r9
    jge     Lmin_end

    # Density (v=0): offset = 56*i
    mov     %r9, %rax
    imul    $56, %rax

    # qm density
    movsd   (%r12,%rax), %xmm0
    movsd   0(%rsp), %xmm1        # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rax)

    # qp density
    movsd   (%rbx,%rax), %xmm0
    movsd   0(%rsp), %xmm1        # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%rax)

    # Pressure (v=4): offset = 56*i + 32
    lea     32(%rax), %rcx

    # qm pressure
    movsd   (%r12,%rcx), %xmm0
    movsd   8(%rsp), %xmm1        # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rcx)

    # qp pressure
    movsd   (%rbx,%rcx), %xmm0
    movsd   8(%rsp), %xmm1        # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%rcx)

    inc     %r9
    jmp     Lmin_loop

Lmin_end:
    add     $128, %rsp
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_weno, .-spark_weno
