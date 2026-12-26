    .file   "spark_weno.S"
    .globl  spark_weno
    .type   spark_weno, @function

    .text
    .p2align 4

spark_weno:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp

    # Arguments (System V):
    # rdi = n, rsi = q, rdx = flat
    # xmm0 = smalldens, xmm1 = smallpres
    # r8 = qm, r9 = qp

    movq    %rdi, 0(%rsp)       # n
    movq    %rsi, 8(%rsp)       # q
    movq    %rdx, 16(%rsp)      # flat
    movsd   %xmm0, 24(%rsp)     # smalldens
    movsd   %xmm1, 32(%rsp)     # smallpres
    movq    %r8,   40(%rsp)     # qm
    movq    %r9,   48(%rsp)     # qp

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Ldone

    movq    8(%rsp), %r15       # q
    movq    16(%rsp), %r13      # flat
    movq    40(%rsp), %r12      # qm
    movq    48(%rsp), %rbx      # qp
    movq    0(%rsp), %r14       # n

    # Main loop: i from 0 to n-1
    xorl    %ecx, %ecx           # i = 0

.Louter:
    cmpq    %r14, %rcx
    jae     .Ldone

    # rcx = i
    # Load f = flat[i]
    lea     (%r13, %rcx, 8), %r10
    movsd   (%r10), %xmm0        # f in xmm0

    # Save f to stack
    movsd   %xmm0, 56(%rsp)

    # Inner loop: v from 0 to 6
    xorl    %r11d, %r11d         # v = 0

.Linner:
    cmpq    $6, %r11
    ja      .Lnext_i

    # r11 = v
    # Compute base address: q + 7*i*8
    # cell i-2: offset 7*i*8 + v*8
    # cell i-1: offset 7*(i+1)*8 + v*8
    # cell i:   offset 7*(i+2)*8 + v*8
    # cell i+1: offset 7*(i+3)*8 + v*8
    # cell i+2: offset 7*(i+4)*8 + v*8

    # Compute offset = 7*i*8 + v*8
    # 7*i*8 = 56*i
    # v*8
    # We need: r15 + 56*i + 8*v
    # 56 = 7*8, so 56*i = 8*(7*i)
    # Let's compute: base = r15
    # We need index = 56*i + 8*v = 8*(7*i + v)
    # Compute 7*i + v in a register, multiply by 8

    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    addq    %r11, %rax               # 7*i + v
    imulq   $8, %rax                 # 8*(7*i + v)
    addq    %r15, %rax               # r15 + 8*(7*i+v)

    # rax = &q_im2 for variable v

    movsd   (%rax), %xmm1            # q_im2 in xmm1
    movsd   8(%rax), %xmm2           # q_im1 in xmm2
    movsd   16(%rax), %xmm3          # q_i in xmm3
    movsd   24(%rax), %xmm4          # q_ip1 in xmm4
    movsd   32(%rax), %xmm5          # q_ip2 in xmm5

    # Save q values to stack for later use
    movsd   %xmm1, 64(%rsp)          # q_im2
    movsd   %xmm2, 72(%rsp)          # q_im1
    movsd   %xmm3, 80(%rsp)          # q_i
    movsd   %xmm4, 88(%rsp)          # q_ip1
    movsd   %xmm5, 96(%rsp)          # q_ip2

    # Compute P1, P2, P3, M1, M2, M3
    # P1 = (1/3)*q_im2 - (7/6)*q_im1 + (11/6)*q_i
    movsd   .LC_one_third, %xmm6
    mulsd   %xmm1, %xmm6             # (1/3)*q_im2
    movsd   .LC_seven_sixth, %xmm7
    mulsd   %xmm2, %xmm7             # (7/6)*q_im1
    subsd   %xmm7, %xmm6             # (1/3)*q_im2 - (7/6)*q_im1
    movsd   .LC_eleven_sixth, %xmm7
    mulsd   %xmm3, %xmm7             # (11/6)*q_i
    addsd   %xmm7, %xmm6             # P1
    movsd   %xmm6, 104(%rsp)         # save P1

    # P2 = -(1/6)*q_im1 + (5/6)*q_i + (1/3)*q_ip1
    movsd   .LC_neg_one_sixth, %xmm6
    mulsd   %xmm2, %xmm6             # -(1/6)*q_im1
    movsd   .LC_five_sixth, %xmm7
    mulsd   %xmm3, %xmm7             # (5/6)*q_i
    addsd   %xmm7, %xmm6
    movsd   .LC_one_third, %xmm7
    mulsd   %xmm4, %xmm7             # (1/3)*q_ip1
    addsd   %xmm7, %xmm6             # P2
    movsd   %xmm6, 112(%rsp)         # save P2

    # P3 = (1/3)*q_i + (5/6)*q_ip1 - (1/6)*q_ip2
    movsd   .LC_one_third, %xmm6
    mulsd   %xmm3, %xmm6             # (1/3)*q_i
    movsd   .LC_five_sixth, %xmm7
    mulsd   %xmm4, %xmm7             # (5/6)*q_ip1
    addsd   %xmm7, %xmm6
    movsd   .LC_neg_one_sixth, %xmm7
    mulsd   %xmm5, %xmm7             # -(1/6)*q_ip2
    addsd   %xmm7, %xmm6             # P3
    movsd   %xmm6, 120(%rsp)         # save P3

    # M1 = -(1/6)*q_im2 + (5/6)*q_im1 + (1/3)*q_i
    movsd   .LC_neg_one_sixth, %xmm6
    mulsd   %xmm1, %xmm6             # -(1/6)*q_im2
    movsd   .LC_five_sixth, %xmm7
    mulsd   %xmm2, %xmm7             # (5/6)*q_im1
    addsd   %xmm7, %xmm6
    movsd   .LC_one_third, %xmm7
    mulsd   %xmm3, %xmm7             # (1/3)*q_i
    addsd   %xmm7, %xmm6             # M1
    movsd   %xmm6, 128(%rsp)         # save M1

    # M2 = (1/3)*q_im1 + (5/6)*q_i - (1/6)*q_ip1
    movsd   .LC_one_third, %xmm6
    mulsd   %xmm2, %xmm6             # (1/3)*q_im1
    movsd   .LC_five_sixth, %xmm7
    mulsd   %xmm3, %xmm7             # (5/6)*q_i
    addsd   %xmm7, %xmm6
    movsd   .LC_neg_one_sixth, %xmm7
    mulsd   %xmm4, %xmm7             # -(1/6)*q_ip1
    addsd   %xmm7, %xmm6             # M2
    movsd   %xmm6, 136(%rsp)         # save M2

    # M3 = (11/6)*q_i - (7/6)*q_ip1 + (1/3)*q_ip2
    movsd   .LC_eleven_sixth, %xmm6
    mulsd   %xmm3, %xmm6             # (11/6)*q_i
    movsd   .LC_seven_sixth, %xmm7
    mulsd   %xmm4, %xmm7             # (7/6)*q_ip1
    subsd   %xmm7, %xmm6
    movsd   .LC_one_third, %xmm7
    mulsd   %xmm5, %xmm7             # (1/3)*q_ip2
    addsd   %xmm7, %xmm6             # M3
    movsd   %xmm6, 144(%rsp)         # save M3

    # Compute beta1, beta2, beta3
    # Reload q values
    movsd   64(%rsp), %xmm1          # q_im2
    movsd   72(%rsp), %xmm2          # q_im1
    movsd   80(%rsp), %xmm3          # q_i
    movsd   88(%rsp), %xmm4          # q_ip1
    movsd   96(%rsp), %xmm5          # q_ip2

    # beta1 = 13/12*(q_im2 - 2*q_im1 + q_i)^2 + 1/4*(q_im2 - 4*q_im1 + 3*q_i)^2
    # d1 = q_im2 - 2*q_im1 + q_i
    movsd   %xmm1, %xmm6
    movsd   .LC_two, %xmm7
    mulsd   %xmm2, %xmm7             # 2*q_im1
    subsd   %xmm7, %xmm6             # q_im2 - 2*q_im1
    addsd   %xmm3, %xmm6             # d1
    # d1^2
    mulsd   %xmm6, %xmm6
    movsd   .LC_thirteen_twelfth, %xmm7
    mulsd   %xmm6, %xmm7             # 13/12 * d1^2

    # d2 = q_im2 - 4*q_im1 + 3*q_i
    movsd   %xmm1, %xmm6
    movsd   .LC_four, %xmm7
    mulsd   %xmm2, %xmm7             # 4*q_im1
    subsd   %xmm7, %xmm6             # q_im2 - 4*q_im1
    movsd   .LC_three, %xmm7
    mulsd   %xmm3, %xmm7             # 3*q_i
    addsd   %xmm7, %xmm6             # d2
    mulsd   %xmm6, %xmm6
    movsd   .LC_quarter, %xmm7
    mulsd   %xmm6, %xmm7             # 1/4 * d2^2
    addsd   %xmm7, %xmm6             # beta1
    movsd   %xmm6, 152(%rsp)         # save beta1

    # beta2 = 13/12*(q_im1 - 2*q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    # d3 = q_im1 - 2*q_i + q_ip1
    movsd   %xmm2, %xmm6
    movsd   .LC_two, %xmm7
    mulsd   %xmm3, %xmm7             # 2*q_i
    subsd   %xmm7, %xmm6             # q_im1 - 2*q_i
    addsd   %xmm4, %xmm6             # d3
    mulsd   %xmm6, %xmm6
    movsd   .LC_thirteen_twelfth, %xmm7
    mulsd   %xmm6, %xmm7             # 13/12 * d3^2

    # d4 = q_im1 - q_ip1
    movsd   %xmm2, %xmm6
    subsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .LC_quarter, %xmm7
    mulsd   %xmm6, %xmm7             # 1/4 * d4^2
    addsd   %xmm7, %xmm6             # beta2
    movsd   %xmm6, 160(%rsp)         # save beta2

    # beta3 = 13/12*(q_i - 2*q_ip1 + q_ip2)^2 + 1/4*(3*q_i - 4*q_ip1 + q_ip2)^2
    # d5 = q_i - 2*q_ip1 + q_ip2
    movsd   %xmm3, %xmm6
    movsd   .LC_two, %xmm7
    mulsd   %xmm4, %xmm7             # 2*q_ip1
    subsd   %xmm7, %xmm6             # q_i - 2*q_ip1
    addsd   %xmm5, %xmm6             # d5
    mulsd   %xmm6, %xmm6
    movsd   .LC_thirteen_twelfth, %xmm7
    mulsd   %xmm6, %xmm7             # 13/12 * d5^2

    # d6 = 3*q_i - 4*q_ip1 + q_ip2
    movsd   .LC_three, %xmm6
    mulsd   %xmm3, %xmm6             # 3*q_i
    movsd   .LC_four, %xmm7
    mulsd   %xmm4, %xmm7             # 4*q_ip1
    subsd   %xmm7, %xmm6
    addsd   %xmm5, %xmm6             # d6
    mulsd   %xmm6, %xmm6
    movsd   .LC_quarter, %xmm7
    mulsd   %xmm6, %xmm7             # 1/4 * d6^2
    addsd   %xmm7, %xmm6             # beta3
    movsd   %xmm6, 168(%rsp)         # save beta3

    # tau5 = |beta1 - beta3|
    movsd   152(%rsp), %xmm6         # beta1
    movsd   168(%rsp), %xmm7         # beta3
    subsd   %xmm7, %xmm6             # beta1 - beta3
    andpd   .Lmask_abs, %xmm6        # tau5
    movsd   %xmm6, 176(%rsp)         # save tau5

    # Compute t1 = tau5/(beta1+eps), t2 = tau5/(beta2+eps), t3 = tau5/(beta3+eps)
    movsd   176(%rsp), %xmm6         # tau5
    movsd   152(%rsp), %xmm7         # beta1
    movsd   .LC_eps, %xmm0
    addsd   %xmm0, %xmm7             # beta1 + eps
    divsd   %xmm7, %xmm6             # t1
    movsd   %xmm6, 184(%rsp)         # save t1

    movsd   176(%rsp), %xmm6         # tau5
    movsd   160(%rsp), %xmm7         # beta2
    movsd   .LC_eps, %xmm0
    addsd   %xmm0, %xmm7             # beta2 + eps
    divsd   %xmm7, %xmm6             # t2
    movsd   %xmm6, 192(%rsp)         # save t2

    movsd   176(%rsp), %xmm6         # tau5
    movsd   168(%rsp), %xmm7         # beta3
    movsd   .LC_eps, %xmm0
    addsd   %xmm0, %xmm7             # beta3 + eps
    divsd   %xmm7, %xmm6             # t3
    movsd   %xmm6, 200(%rsp)         # save t3

    # 1+t1, 1+t2, 1+t3
    movsd   184(%rsp), %xmm6
    addsd   .LC_one, %xmm6
    movsd   %xmm6, 208(%rsp)         # 1+t1

    movsd   192(%rsp), %xmm6
    addsd   .LC_one, %xmm6
    movsd   %xmm6, 216(%rsp)         # 1+t2

    movsd   200(%rsp), %xmm6
    addsd   .LC_one, %xmm6
    movsd   %xmm6, 224(%rsp)         # 1+t3

    # alpha+_1 = 0.1*(1+t1), alpha+_2 = 0.6*(1+t2), alpha+_3 = 0.3*(1+t3)
    # alpha-_1 = 0.3*(1+t1), alpha-_2 = 0.6*(1+t2), alpha-_3 = 0.1*(1+t3)

    # Compute sum_plus = 0.1*(1+t1) + 0.6*(1+t2) + 0.3*(1+t3)
    movsd   208(%rsp), %xmm6
    movsd   .LC_zero_point_one, %xmm7
    mulsd   %xmm6, %xmm7             # alpha+_1

    movsd   216(%rsp), %xmm0
    movsd   .LC_zero_point_six, %xmm1
    mulsd   %xmm0, %xmm1             # alpha+_2

    movsd   224(%rsp), %xmm2
    movsd   .LC_zero_point_three, %xmm3
    mulsd   %xmm2, %xmm3             # alpha+_3

    addsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7             # sum_plus in xmm7
    movsd   %xmm7, 232(%rsp)

    # Compute sum_minus = 0.3*(1+t1) + 0.6*(1+t2) + 0.1*(1+t3)
    movsd   208(%rsp), %xmm6
    movsd   .LC_zero_point_three, %xmm0
    mulsd   %xmm6, %xmm0             # alpha-_1

    movsd   216(%rsp), %xmm1
    movsd   .LC_zero_point_six, %xmm2
    mulsd   %xmm1, %xmm2             # alpha-_2

    movsd   224(%rsp), %xmm3
    movsd   .LC_zero_point_one, %xmm4
    mulsd   %xmm3, %xmm4             # alpha-_3

    addsd   %xmm2, %xmm0
    addsd   %xmm4, %xmm0             # sum_minus in xmm0
    movsd   %xmm0, 240(%rsp)

    # Compute weighted sum for plus: sum_plus_u = alpha+_1*P1 + alpha+_2*P2 + alpha+_3*P3
    # Reload P1, P2, P3
    movsd   104(%rsp), %xmm1         # P1
    movsd   112(%rsp), %xmm2         # P2
    movsd   120(%rsp), %xmm3         # P3

    # alpha+_1 * P1
    movsd   208(%rsp), %xmm6
    movsd   .LC_zero_point_one, %xmm7
    mulsd   %xmm6, %xmm7             # alpha+_1
    mulsd   %xmm1, %xmm7             # alpha+_1 * P1

    # alpha+_2 * P2
    movsd   216(%rsp), %xmm0
    movsd   .LC_zero_point_six, %xmm1
    mulsd   %xmm0, %xmm1             # alpha+_2
    mulsd   %xmm2, %xmm1             # alpha+_2 * P2
    addsd   %xmm1, %xmm7

    # alpha+_3 * P3
    movsd   224(%rsp), %xmm2
    movsd   .LC_zero_point_three, %xmm3
    mulsd   %xmm2, %xmm3             # alpha+_3
    movsd   120(%rsp), %xmm4         # P3
    mulsd   %xmm4, %xmm3             # alpha+_3 * P3
    addsd   %xmm3, %xmm7             # weighted_sum_plus in xmm7

    # u_plus = f * weighted_sum_plus / sum_plus + (1-f)*q_i
    movsd   56(%rsp), %xmm0          # f
    movsd   80(%rsp), %xmm1          # q_i

    # f * weighted_sum_plus
    mulsd   %xmm7, %xmm0             # f * weighted_sum_plus

    # / sum_plus
    movsd   232(%rsp), %xmm2
    divsd   %xmm2, %xmm0             # f * weighted_sum_plus / sum_plus

    # (1-f)*q_i
    movsd   .LC_one, %xmm3
    movsd   56(%rsp), %xmm4
    subsd   %xmm4, %xmm3             # 1-f
    movsd   80(%rsp), %xmm4
    mulsd   %xmm3, %xmm4             # (1-f)*q_i

    addsd   %xmm0, %xmm4             # u_plus in xmm4
    movsd   %xmm4, 248(%rsp)

    # Compute weighted sum for minus: alpha-_1*M1 + alpha-_2*M2 + alpha-_3*M3
    movsd   128(%rsp), %xmm1         # M1
    movsd   136(%rsp), %xmm2         # M2
    movsd   144(%rsp), %xmm3         # M3

    # alpha-_1 * M1
    movsd   208(%rsp), %xmm6
    movsd   .LC_zero_point_three, %xmm7
    mulsd   %xmm6, %xmm7             # alpha-_1
    mulsd   %xmm1, %xmm7             # alpha-_1 * M1

    # alpha-_2 * M2
    movsd   216(%rsp), %xmm0
    movsd   .LC_zero_point_six, %xmm1
    mulsd   %xmm0, %xmm1             # alpha-_2
    mulsd   %xmm2, %xmm1             # alpha-_2 * M2
    addsd   %xmm1, %xmm7

    # alpha-_3 * M3
    movsd   224(%rsp), %xmm2
    movsd   .LC_zero_point_one, %xmm3
    mulsd   %xmm2, %xmm3             # alpha-_3
    movsd   144(%rsp), %xmm4         # M3
    mulsd   %xmm4, %xmm3             # alpha-_3 * M3
    addsd   %xmm3, %xmm7             # weighted_sum_minus in xmm7

    # u_minus = f * weighted_sum_minus / sum_minus + (1-f)*q_i
    movsd   56(%rsp), %xmm0          # f
    mulsd   %xmm7, %xmm0             # f * weighted_sum_minus

    movsd   240(%rsp), %xmm1
    divsd   %xmm1, %xmm0             # f * weighted_sum_minus / sum_minus

    movsd   .LC_one, %xmm2
    movsd   56(%rsp), %xmm3
    subsd   %xmm3, %xmm2             # 1-f
    movsd   80(%rsp), %xmm3
    mulsd   %xmm2, %xmm3             # (1-f)*q_i

    addsd   %xmm0, %xmm3             # u_minus in xmm3
    movsd   %xmm3, 256(%rsp)

    # Check if (u+ - q_i)(q_i - u-) <= 0
    movsd   248(%rsp), %xmm0         # u_plus
    movsd   80(%rsp), %xmm1          # q_i
    subsd   %xmm1, %xmm0             # u_plus - q_i

    movsd   80(%rsp), %xmm1          # q_i
    movsd   256(%rsp), %xmm2         # u_minus
    subsd   %xmm2, %xmm1             # q_i - u_minus

    mulsd   %xmm1, %xmm0             # (u+ - q_i)(q_i - u-)

    # If <= 0, set u+ = u- = q_i
    comisd  %xmm0, %xmm0
    jle     .Lclamp

    jmp     .Lstore

.Lclamp:
    movsd   80(%rsp), %xmm0          # q_i
    movsd   %xmm0, 248(%rsp)
    movsd   %xmm0, 256(%rsp)

.Lstore:
    # Store u_minus to qm[7*i+v] and u_plus to qp[7*i+v]
    movsd   256(%rsp), %xmm0         # u_minus
    movsd   248(%rsp), %xmm1         # u_plus

    # Compute offset for qm and qp: 7*i*8 + v*8 = 8*(7*i+v)
    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    addq    %r11, %rax               # 7*i + v
    imulq   $8, %rax                 # 8*(7*i+v)

    # Store to qm
    addq    %r12, %rax                 # qm + 8*(7*i+v)
    movsd   %xmm0, (%rax)

    # Compute offset for qp
    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    addq    %r11, %rax               # 7*i + v
    imulq   $8, %rax                 # 8*(7*i+v)
    addq    %rbx, %rax                 # qp + 8*(7*i+v)
    movsd   %xmm1, (%rax)

.Lnext_i:
    incq    %r11
    cmpq    $6, %r11
    jle     .Linner

    incq    %rcx
    jmp     .Louter

.Ldone:
    # Apply smalldens and smallpres clamping to all cells
    movq    0(%rsp), %r14            # n
    testq   %r14, %r14
    je      .Lepilogue

    # Load smalldens and smallpres
    movsd   24(%rsp), %xmm0          # smalldens
    movsd   32(%rsp), %xmm1          # smallpres

    # Loop over all cells
    xorl    %ecx, %ecx

.Lclamp_loop:
    cmpq    %r14, %rcx
    jae     .Lepilogue

    # For each variable v in 0..6, clamp density (v=0) and pressure (v=4)
    # qm[7*i+0] = density, qp[7*i+0] = density
    # qm[7*i+4] = pressure, qp[7*i+4] = pressure

    # Compute offset for cell i: 8*(7*i)
    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    imulq   $8, %rax                 # 8*(7*i)

    # qm density at qm + 8*7*i
    addq    %r12, %rax                 # qm + 8*7*i
    movsd   (%rax), %xmm2
    comisd  %xmm0, %xmm2             # compare density with smalldens
    jge     .Ldens_qm_ok
    movsd   %xmm0, (%rax)
.Ldens_qm_ok:

    # qp density
    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    imulq   $8, %rax                 # 8*(7*i)
    addq    %rbx, %rax                 # qp + 8*7*i
    movsd   (%rax), %xmm2
    comisd  %xmm0, %xmm2
    jge     .Ldens_qp_ok
    movsd   %xmm0, (%rax)
.Ldens_qp_ok:

    # qm pressure at qm + 8*7*i + 32
    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    imulq   $8, %rax                 # 8*(7*i)
    addq    %r12, %rax                 # qm + 8*7*i
    addq    $32, %rax                  # + 4*8 = 32
    movsd   (%rax), %xmm2
    comisd  %xmm1, %xmm2
    jge     .Lpres_qm_ok
    movsd   %xmm1, (%rax)
.Lpres_qm_ok:

    # qp pressure at qp + 8*7*i + 32
    movq    %rcx, %rax
    leaq    (%rax, %rax, 2), %rax    # 3*i
    addq    %rax, %rax               # 6*i
    addq    %rcx, %rax               # 7*i
    imulq   $8, %rax                 # 8*(7*i)
    addq    %rbx, %rax                 # qp + 8*7*i
    addq    $32, %rax                  # + 4*8 = 32
    movsd   (%rax), %xmm2
    comisd  %xmm1, %xmm2
    jge     .Lpres_qp_ok
    movsd   %xmm1, (%rax)
.Lpres_qp_ok:

    incq    %rcx
    jmp     .Lclamp_loop

.Lepilogue:
    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.LC_one_third:
    .double 0.33333333333333331483
.LC_five_sixth:
    .double 0.83333333333333337033
.LC_neg_one_sixth:
    .double -0.16666666666666665741
.LC_eleven_sixth:
    .double 1.83333333333333328600
.LC_seven_sixth:
    .double 1.1666666666666667407
.LC_thirteen_twelfth:
    .double 1.0833333333333333703
.LC_quarter:
    .double 0.25
.LC_two:
    .double 2.0
.LC_four:
    .double 4.0
.LC_three:
    .double 3.0
.LC_one:
    .double 1.0
.LC_zero_point_one:
    .double 0.1
.LC_zero_point_three:
    .double 0.3
.LC_zero_point_six:
    .double 0.6
.LC_eps:
    .double 1e-36
.Lmask_abs:
    .quad   9223372036854775807, 9223372036854775807

    .size   spark_weno, .-spark_weno
