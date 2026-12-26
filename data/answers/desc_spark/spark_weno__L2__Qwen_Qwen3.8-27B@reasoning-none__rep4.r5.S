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
    sub     $256, %rsp

    # Save scalars to stack
    mov     %rdi, %r15        # n
    mov     %rsi, %r14        # q
    mov     %rdx, %r13        # flat
    mov     %rcx, %r12        # qm
    mov     %r8, %rbx         # qp
    movsd   %xmm0, 256(%rsp)  # smalldens
    movsd   %xmm1, 264(%rsp)  # smallpres

    # Loop over variables v = 0..6
    xor     %r10d, %r10d      # v = 0

Louter_loop:
    cmp     $7, %r10
    jge     Louter_end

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
    # rax now points to q[(i-2)*7 + v]

    # Load 5 consecutive q values (cell values for this variable)
    # q_{i-2}: rax
    # q_{i-1}: rax + 56
    # q_i:     rax + 112
    # q_{i+1}: rax + 168
    # q_{i+2}: rax + 224
    movsd   0(%r14,%rax), %xmm0       # q_{i-2}
    movsd   56(%r14,%rax), %xmm1      # q_{i-1}
    movsd   112(%r14,%rax), %xmm2     # q_i
    movsd   168(%r14,%rax), %xmm3     # q_{i+1}
    movsd   224(%r14,%rax), %xmm4     # q_{i+2}

    # Save q_i to stack for later use
    movsd   %xmm2, 0(%rbp)            # save q_i at [rbp+0]

    # ---- Compute P1, P2, P3 ----
    # P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i
    movsd   %xmm0, %xmm15
    mulsd   Lconst_1_3(%rip), %xmm15  # (1/3)*q_{i-2}
    movsd   %xmm1, %xmm13
    mulsd   Lconst_7_6(%rip), %xmm13  # (7/6)*q_{i-1}
    subsd   %xmm13, %xmm15            # (1/3)*q_{i-2} - (7/6)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_11_6(%rip), %xmm13 # (11/6)*q_i
    addsd   %xmm13, %xmm15            # P1
    movsd   %xmm15, 8(%rbp)           # save P1

    # P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
    movsd   %xmm1, %xmm11
    mulsd   Lconst_1_6(%rip), %xmm11  # (1/6)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_5_6(%rip), %xmm13  # (5/6)*q_i
    addsd   %xmm13, %xmm11            # (1/6)*q_{i-1} + (5/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   Lconst_1_3(%rip), %xmm13  # (1/3)*q_{i+1}
    addsd   %xmm13, %xmm11            # (1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
    negsd   %xmm11, %xmm11            # wait, that's not right
    # Let me redo P2
    movsd   %xmm2, %xmm11
    mulsd   Lconst_5_6(%rip), %xmm11  # (5/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   Lconst_1_3(%rip), %xmm13  # (1/3)*q_{i+1}
    addsd   %xmm13, %xmm11            # (5/6)*q_i + (1/3)*q_{i+1}
    movsd   %xmm1, %xmm13
    mulsd   Lconst_1_6(%rip), %xmm13  # (1/6)*q_{i-1}
    subsd   %xmm13, %xmm11            # P2
    movsd   %xmm11, 16(%rbp)          # save P2

    # P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_1_3(%rip), %xmm13  # (1/3)*q_i
    movsd   %xmm3, %xmm11
    mulsd   Lconst_5_6(%rip), %xmm11  # (5/6)*q_{i+1}
    addsd   %xmm11, %xmm13            # (1/3)*q_i + (5/6)*q_{i+1}
    movsd   %xmm4, %xmm11
    mulsd   Lconst_1_6(%rip), %xmm11  # (1/6)*q_{i+2}
    subsd   %xmm11, %xmm13            # P3
    movsd   %xmm13, 24(%rbp)          # save P3

    # ---- Compute M1, M2, M3 ----
    # M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i
    movsd   %xmm1, %xmm11
    mulsd   Lconst_5_6(%rip), %xmm11  # (5/6)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_1_3(%rip), %xmm13  # (1/3)*q_i
    addsd   %xmm13, %xmm11            # (5/6)*q_{i-1} + (1/3)*q_i
    movsd   %xmm0, %xmm13
    mulsd   Lconst_1_6(%rip), %xmm13  # (1/6)*q_{i-2}
    subsd   %xmm13, %xmm11            # M1
    movsd   %xmm11, 32(%rbp)          # save M1

    # M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1}
    movsd   %xmm1, %xmm11
    mulsd   Lconst_1_3(%rip), %xmm11  # (1/3)*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_5_6(%rip), %xmm13  # (5/6)*q_i
    addsd   %xmm13, %xmm11            # (1/3)*q_{i-1} + (5/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   Lconst_1_6(%rip), %xmm13  # (1/6)*q_{i+1}
    subsd   %xmm13, %xmm11            # M2
    movsd   %xmm11, 40(%rbp)          # save M2

    # M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2}
    movsd   %xmm2, %xmm11
    mulsd   Lconst_11_6(%rip), %xmm11 # (11/6)*q_i
    movsd   %xmm3, %xmm13
    mulsd   Lconst_7_6(%rip), %xmm13  # (7/6)*q_{i+1}
    subsd   %xmm13, %xmm11            # (11/6)*q_i - (7/6)*q_{i+1}
    movsd   %xmm4, %xmm13
    mulsd   Lconst_1_3(%rip), %xmm13  # (1/3)*q_{i+2}
    addsd   %xmm13, %xmm11            # M3
    movsd   %xmm11, 48(%rbp)          # save M3

    # ---- Compute smoothness indicators ----
    # beta1 = 13/12 (q_{i-2} - 2*q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4*q_{i-1} + 3*q_i)^2
    # term1_1 = q_{i-2} - 2*q_{i-1} + q_i
    movsd   %xmm1, %xmm13
    mulsd   Lconst_2(%rip), %xmm13    # 2*q_{i-1}
    movsd   %xmm0, %xmm11
    subsd   %xmm13, %xmm11            # q_{i-2} - 2*q_{i-1}
    addsd   %xmm2, %xmm11             # + q_i
    mulsd   %xmm11, %xmm11            # term1_1^2
    mulsd   Lconst_13_12(%rip), %xmm11 # 13/12 * term1_1^2

    # term1_2 = q_{i-2} - 4*q_{i-1} + 3*q_i
    movsd   %xmm1, %xmm13
    mulsd   Lconst_4(%rip), %xmm13    # 4*q_{i-1}
    movsd   %xmm0, %xmm15
    subsd   %xmm13, %xmm15            # q_{i-2} - 4*q_{i-1}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_3(%rip), %xmm13    # 3*q_i
    addsd   %xmm13, %xmm15            # + 3*q_i
    mulsd   %xmm15, %xmm15            # term1_2^2
    mulsd   Lconst_1_4(%rip), %xmm15  # 1/4 * term1_2^2
    addsd   %xmm15, %xmm11            # beta1
    movsd   %xmm11, 56(%rbp)          # save beta1

    # beta2 = 13/12 (q_{i-1} - 2*q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2
    # term2_1 = q_{i-1} - 2*q_i + q_{i+1}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_2(%rip), %xmm13    # 2*q_i
    movsd   %xmm1, %xmm11
    subsd   %xmm13, %xmm11            # q_{i-1} - 2*q_i
    addsd   %xmm3, %xmm11             # + q_{i+1}
    mulsd   %xmm11, %xmm11            # term2_1^2
    mulsd   Lconst_13_12(%rip), %xmm11 # 13/12 * term2_1^2

    # term2_2 = q_{i-1} - q_{i+1}
    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13             # q_{i-1} - q_{i+1}
    mulsd   %xmm13, %xmm13            # term2_2^2
    mulsd   Lconst_1_4(%rip), %xmm13  # 1/4 * term2_2^2
    addsd   %xmm13, %xmm11            # beta2
    movsd   %xmm11, 64(%rbp)          # save beta2

    # beta3 = 13/12 (q_i - 2*q_{i+1} + q_{i+2})^2 + 1/4 (3*q_i - 4*q_{i+1} + q_{i+2})^2
    # term3_1 = q_i - 2*q_{i+1} + q_{i+2}
    movsd   %xmm3, %xmm13
    mulsd   Lconst_2(%rip), %xmm13    # 2*q_{i+1}
    movsd   %xmm2, %xmm11
    subsd   %xmm13, %xmm11            # q_i - 2*q_{i+1}
    addsd   %xmm4, %xmm11             # + q_{i+2}
    mulsd   %xmm11, %xmm11            # term3_1^2
    mulsd   Lconst_13_12(%rip), %xmm11 # 13/12 * term3_1^2

    # term3_2 = 3*q_i - 4*q_{i+1} + q_{i+2}
    movsd   %xmm2, %xmm13
    mulsd   Lconst_3(%rip), %xmm13    # 3*q_i
    movsd   %xmm3, %xmm15
    mulsd   Lconst_4(%rip), %xmm15    # 4*q_{i+1}
    subsd   %xmm15, %xmm13            # 3*q_i - 4*q_{i+1}
    addsd   %xmm4, %xmm13             # + q_{i+2}
    mulsd   %xmm13, %xmm13            # term3_2^2
    mulsd   Lconst_1_4(%rip), %xmm13  # 1/4 * term3_2^2
    addsd   %xmm13, %xmm11            # beta3
    movsd   %xmm11, 72(%rbp)          # save beta3

    # tau5 = |beta1 - beta3|
    movsd   56(%rbp), %xmm11          # beta1
    movsd   72(%rbp), %xmm13          # beta3
    subsd   %xmm13, %xmm11            # beta1 - beta3
    # Absolute value
    movapd  %xmm11, %xmm15
    xorpd   Lsign_mask(%rip), %xmm15
    andpd   %xmm15, %xmm11            # tau5 = |beta1 - beta3|
    movsd   %xmm11, 80(%rbp)          # save tau5

    # ---- Compute weights for P (right face, qp) ----
    # alpha^+_k = gamma^+_k * (1 + tau5 / (beta_k + eps))

    # alpha_p1
    movsd   56(%rbp), %xmm11          # beta1
    addsd   Lconst_eps(%rip), %xmm11  # beta1 + eps
    movsd   80(%rbp), %xmm13          # tau5
    divsd   %xmm11, %xmm13            # tau5 / (beta1 + eps)
    addsd   Lconst_1(%rip), %xmm13    # 1 + tau5/(beta1+eps)
    mulsd   Lconst_gamma_p1(%rip), %xmm13 # alpha_p1
    movsd   %xmm13, 88(%rbp)          # save alpha_p1

    # alpha_p2
    movsd   64(%rbp), %xmm11          # beta2
    addsd   Lconst_eps(%rip), %xmm11  # beta2 + eps
    movsd   80(%rbp), %xmm13          # tau5
    divsd   %xmm11, %xmm13            # tau5 / (beta2 + eps)
    addsd   Lconst_1(%rip), %xmm13    # 1 + ...
    mulsd   Lconst_gamma_p2(%rip), %xmm13 # alpha_p2
    movsd   %xmm13, 96(%rbp)          # save alpha_p2

    # alpha_p3
    movsd   72(%rbp), %xmm11          # beta3
    addsd   Lconst_eps(%rip), %xmm11  # beta3 + eps
    movsd   80(%rbp), %xmm13          # tau5
    divsd   %xmm11, %xmm13            # tau5 / (beta3 + eps)
    addsd   Lconst_1(%rip), %xmm13    # 1 + ...
    mulsd   Lconst_gamma_p3(%rip), %xmm13 # alpha_p3
    movsd   %xmm13, 104(%rbp)         # save alpha_p3

    # sum_p = alpha_p1 + alpha_p2 + alpha_p3
    movsd   88(%rbp), %xmm11
    addsd   96(%rbp), %xmm11
    addsd   104(%rbp), %xmm11
    movsd   %xmm11, 112(%rbp)         # save sum_p

    # numerator_p = alpha_p1*P1 + alpha_p2*P2 + alpha_p3*P3
    movsd   88(%rbp), %xmm11          # alpha_p1
    mulsd   8(%rbp), %xmm11           # alpha_p1 * P1
    movsd   96(%rbp), %xmm13          # alpha_p2
    mulsd   16(%rbp), %xmm13          # alpha_p2 * P2
    addsd   %xmm13, %xmm11
    movsd   104(%rbp), %xmm13         # alpha_p3
    mulsd   24(%rbp), %xmm13          # alpha_p3 * P3
    addsd   %xmm13, %xmm11            # numerator_p
    movsd   %xmm11, 120(%rbp)         # save numerator_p

    # ---- Compute weights for M (left face, qm) ----
    # alpha^-_k = gamma^-_k * (1 + tau5 / (beta_k + eps))

    # alpha_m1
    movsd   56(%rbp), %xmm11          # beta1
    addsd   Lconst_eps(%rip), %xmm11  # beta1 + eps
    movsd   80(%rbp), %xmm13          # tau5
    divsd   %xmm11, %xmm13            # tau5 / (beta1 + eps)
    addsd   Lconst_1(%rip), %xmm13    # 1 + ...
    mulsd   Lconst_gamma_m1(%rip), %xmm13 # alpha_m1
    movsd   %xmm13, 128(%rbp)         # save alpha_m1

    # alpha_m2
    movsd   64(%rbp), %xmm11          # beta2
    addsd   Lconst_eps(%rip), %xmm11  # beta2 + eps
    movsd   80(%rbp), %xmm13          # tau5
    divsd   %xmm11, %xmm13            # tau5 / (beta2 + eps)
    addsd   Lconst_1(%rip), %xmm13    # 1 + ...
    mulsd   Lconst_gamma_m2(%rip), %xmm13 # alpha_m2
    movsd   %xmm13, 136(%rbp)         # save alpha_m2

    # alpha_m3
    movsd   72(%rbp), %xmm11          # beta3
    addsd   Lconst_eps(%rip), %xmm11  # beta3 + eps
    movsd   80(%rbp), %xmm13          # tau5
    divsd   %xmm11, %xmm13            # tau5 / (beta3 + eps)
    addsd   Lconst_1(%rip), %xmm13    # 1 + ...
    mulsd   Lconst_gamma_m3(%rip), %xmm13 # alpha_m3
    movsd   %xmm13, 144(%rbp)         # save alpha_m3

    # sum_m = alpha_m1 + alpha_m2 + alpha_m3
    movsd   128(%rbp), %xmm11
    addsd   136(%rbp), %xmm11
    addsd   144(%rbp), %xmm11
    movsd   %xmm11, 152(%rbp)         # save sum_m

    # numerator_m = alpha_m1*M1 + alpha_m2*M2 + alpha_m3*M3
    movsd   128(%rbp), %xmm11         # alpha_m1
    mulsd   32(%rbp), %xmm11          # alpha_m1 * M1
    movsd   136(%rbp), %xmm13         # alpha_m2
    mulsd   40(%rbp), %xmm13          # alpha_m2 * M2
    addsd   %xmm13, %xmm11
    movsd   144(%rbp), %xmm13         # alpha_m3
    mulsd   48(%rbp), %xmm13          # alpha_m3 * M3
    addsd   %xmm13, %xmm11            # numerator_m
    movsd   %xmm11, 160(%rbp)         # save numerator_m

    # ---- Load flat[i] ----
    mov     %r9, %rax
    imul    $8, %rax                  # 8*i
    movsd   (%r13,%rax), %xmm11       # flat[i] = f
    movsd   %xmm11, 168(%rbp)         # save f

    # ---- Compute u+ ----
    # u+ = f * (numerator_p / sum_p) + (1-f) * q_i
    movsd   120(%rbp), %xmm13         # numerator_p
    movsd   112(%rbp), %xmm11         # sum_p
    divsd   %xmm11, %xmm13            # numerator_p / sum_p
    movsd   168(%rbp), %xmm11         # f
    mulsd   %xmm11, %xmm13            # f * (numerator_p / sum_p)
    # (1-f) * q_i
    movsd   168(%rbp), %xmm11
    movsd   Lconst_1(%rip), %xmm15
    subsd   %xmm11, %xmm15            # 1 - f
    movsd   0(%rbp), %xmm11           # q_i
    mulsd   %xmm15, %xmm11            # (1-f) * q_i
    addsd   %xmm13, %xmm11            # u+
    movsd   %xmm11, 176(%rbp)         # save u+

    # ---- Compute u- ----
    # u- = f * (numerator_m / sum_m) + (1-f) * q_i
    movsd   160(%rbp), %xmm13         # numerator_m
    movsd   152(%rbp), %xmm11         # sum_m
    divsd   %xmm11, %xmm13            # numerator_m / sum_m
    movsd   168(%rbp), %xmm11         # f
    mulsd   %xmm11, %xmm13            # f * (numerator_m / sum_m)
    movsd   168(%rbp), %xmm11
    movsd   Lconst_1(%rip), %xmm15
    subsd   %xmm11, %xmm15            # 1 - f
    movsd   0(%rbp), %xmm11           # q_i
    mulsd   %xmm15, %xmm11            # (1-f) * q_i
    addsd   %xmm13, %xmm11            # u-
    movsd   %xmm11, 184(%rbp)         # save u-

    # ---- Min/max check ----
    # If (u+ - q_i)(q_i - u-) <= 0, then u+ = u- = q_i
    movsd   176(%rbp), %xmm11         # u+
    movsd   0(%rbp), %xmm13           # q_i
    subsd   %xmm13, %xmm11            # u+ - q_i
    movsd   0(%rbp), %xmm15           # q_i
    movsd   184(%rbp), %xmm13         # u-
    subsd   %xmm13, %xmm15            # q_i - u-
    mulsd   %xmm15, %xmm11            # (u+ - q_i) * (q_i - u-)

    # Check if product <= 0
    # If sign bit is 1 (negative) or product is zero, clamp
    movapd  %xmm11, %xmm13
    xorpd   Lsign_mask(%rip), %xmm13
    andpd   %xmm13, %xmm13            # xmm13 has sign bit if product < 0
    # Check if product is zero
    xorpd   %xmm11, %xmm11            # 0.0 if xmm11 was 0.0, else nonzero
    # If product is negative, andpd result is nonzero
    # If product is zero, xorpd result is 0.0
    # We need: clamp if (product < 0) OR (product == 0)
    # product < 0: sign bit set
    # product == 0: all bits zero
    
    movq    %xmm13, %r10             # r10 = sign bit part (as integer)
    test    %r10, %r10
    jne     Lclamp_needed             # product < 0, clamp

    # Check if product is zero
    movq    %xmm11, %r10             # r10 = product bits
    test    %r10, %r10
    jne     Lno_clamp                 # product > 0, no clamp

Lclamp_needed:
    movsd   0(%rbp), %xmm11          # q_i
    movsd   %xmm11, 176(%rbp)        # u+ = q_i
    movsd   %xmm11, 184(%rbp)        # u- = q_i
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

    movsd   176(%rbp), %xmm11        # u+
    movsd   %xmm11, (%rbx,%rax)      # qp[7*i+v] = u+
    movsd   184(%rbp), %xmm11        # u-
    movsd   %xmm11, (%r12,%rax)      # qm[7*i+v] = u-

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
    movsd   (%r12,%rax), %xmm11
    movsd   256(%rsp), %xmm13     # smalldens
    maxsd   %xmm13, %xmm11
    movsd   %xmm11, (%r12,%rax)

    # qp density
    movsd   (%rbx,%rax), %xmm11
    movsd   256(%rsp), %xmm13     # smalldens
    maxsd   %xmm13, %xmm11
    movsd   %xmm11, (%rbx,%rax)

    # Pressure (v=4): offset = 56*i + 32
    lea     32(%rax), %rcx

    # qm pressure
    movsd   (%r12,%rcx), %xmm11
    movsd   264(%rsp), %xmm13     # smallpres
    maxsd   %xmm13, %xmm11
    movsd   %xmm11, (%r12,%rcx)

    # qp pressure
    movsd   (%rbx,%rcx), %xmm11
    movsd   264(%rsp), %xmm13     # smallpres
    maxsd   %xmm13, %xmm11
    movsd   %xmm11, (%rbx,%rcx)

    inc     %r9
    jmp     Lmin_loop

Lmin_end:
    add     $256, %rsp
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
