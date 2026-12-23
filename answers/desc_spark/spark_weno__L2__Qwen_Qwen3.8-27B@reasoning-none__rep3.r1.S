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
    subq    $16, %rsp
    movq    %fs:40, %rax
    movq    %rax, 8(%rsp)
    xorl    %eax, %eax

    # Arguments (System V):
    # rdi = n, rsi = q, rdx = flat
    # xmm0 = smalldens, xmm1 = smallpres
    # r8 = qm, r9 = qp

    movq    %rdi, -32(%rsp)      # n
    movq    %rsi, -40(%rsp)      # q
    movq    %rdx, -48(%rsp)      # flat
    movq    %r8,   -56(%rsp)     # qm
    movq    %r9,   -64(%rsp)     # qp
    movsd   %xmm0, -72(%rsp)     # smalldens
    movsd   %xmm1, -80(%rsp)     # smallpres

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Ldone

    movq    -40(%rsp), %r15      # q
    movq    -48(%rsp), %r13      # flat
    movq    -56(%rsp), %r12      # qm
    movq    -64(%rsp), %rbx      # qp
    movq    -32(%rsp), %r14      # n

    # Load constants into xmm registers that we'll keep
    # xmm0 = 1/3, xmm1 = 5/6, xmm2 = -1/6, xmm3 = 11/6, xmm4 = 7/6
    # xmm5 = 13/12, xmm6 = 0.25, xmm7 = 2.0, xmm8 = 4.0, xmm9 = 3.0
    # xmm10 = 1.0, xmm11 = 0.1, xmm12 = 0.3, xmm13 = 0.6
    # xmm14 = eps, xmm15 = smalldens
    # smallpres will be loaded from stack when needed

    movsd   .LC_one_third, %xmm0
    movsd   .LC_five_sixth, %xmm1
    movsd   .LC_neg_one_sixth, %xmm2
    movsd   .LC_eleven_sixth, %xmm3
    movsd   .LC_seven_sixth, %xmm4
    movsd   .LC_thirteen_twelfth, %xmm5
    movsd   .LC_quarter, %xmm6
    movsd   .LC_two, %xmm7
    movsd   .LC_four, %xmm8
    movsd   .LC_three, %xmm9
    movsd   .LC_one, %xmm10
    movsd   .LC_zero_point_one, %xmm11
    movsd   .LC_zero_point_three, %xmm12
    movsd   .LC_zero_point_six, %xmm13
    movsd   .LC_eps, %xmm14
    movsd   -72(%rsp), %xmm15    # smalldens

    # Main loop: i from 0 to n-1
    xorl    %ecx, %ecx           # i = 0

.Louter:
    cmpq    %r14, %rcx
    jae     .Ldone

    # r14 = n, rcx = i
    # Load f = flat[i]
    lea     (%r13, %rcx, 8), %r10
    movsd   (%r10), %xmm2        # f in xmm2 -- wait, xmm2 is -1/6 constant
    # I need to save f. Let me use a different register.
    # Actually, let me reload the constant when needed. f is in xmm2 for now.
    # I'll save f to stack and restore constants.

    movsd   %xmm2, -88(%rsp)     # save f

    # Inner loop: v from 0 to 6
    xorl    %r11d, %r11d         # v = 0

.Linner:
    cmpq    $6, %r11
    ja      .Lnext_i

    # r11 = v
    # Compute base address: q + 7*i*8 = q + 56*i
    # But we also need to account for cell offsets:
    # cell i-2: q index (i-2)+2 = i, so offset 7*i*8 + v*8
    # cell i-1: q index (i-1)+2 = i+1, so offset 7*(i+1)*8 + v*8
    # cell i:   q index i+2, offset 7*(i+2)*8 + v*8
    # cell i+1: q index i+3, offset 7*(i+3)*8 + v*8
    # cell i+2: q index i+4, offset 7*(i+4)*8 + v*8

    # Let's compute base = q + 7*i*8
    # Then:
    # q_im2 = base + v*8
    # q_im1 = base + 8 + v*8
    # q_i   = base + 16 + v*8
    # q_ip1 = base + 24 + v*8
    # q_ip2 = base + 32 + v*8

    lea     (%r15, %rcx, 56), %rax
    lea     (%rax, %r11, 8), %r10
    # r10 = &q_im2

    movsd   (%r10), %xmm0            # q_im2
    movsd   8(%r10), %xmm1           # q_im1
    movsd   16(%r10), %xmm3          # q_i
    movsd   24(%r10), %xmm4          # q_ip1
    movsd   32(%r10), %xmm5          # q_ip2

    # Reload constants
    movsd   .LC_one_third, %xmm6
    movsd   .LC_five_sixth, %xmm7
    movsd   .LC_neg_one_sixth, %xmm8
    movsd   .LC_eleven_sixth, %xmm9
    movsd   .LC_seven_sixth, %xmm10
    movsd   .LC_thirteen_twelfth, %xmm11
    movsd   .LC_quarter, %xmm12
    movsd   .LC_two, %xmm13
    movsd   .LC_four, %xmm14         # conflict with eps? No, we reload eps when needed
    movsd   .LC_three, %xmm15

    # q_im2 = xmm0, q_im1 = xmm1, q_i = xmm3, q_ip1 = xmm4, q_ip2 = xmm5
    # Constants: 1/3=xmm6, 5/6=xmm7, -1/6=xmm8, 11/6=xmm9, 7/6=xmm10
    #            13/12=xmm11, 1/4=xmm12, 2=xmm13, 4=xmm14, 3=xmm15

    # Compute P1 = (1/3)*q_im2 - (7/6)*q_im1 + (11/6)*q_i
    # P2 = -(1/6)*q_im1 + (5/6)*q_i + (1/3)*q_ip1
    # P3 = (1/3)*q_i + (5/6)*q_ip1 - (1/6)*q_ip2
    # M1 = -(1/6)*q_im2 + (5/6)*q_im1 + (1/3)*q_i
    # M2 = (1/3)*q_im1 + (5/6)*q_i - (1/6)*q_ip1
    # M3 = (11/6)*q_i - (7/6)*q_ip1 + (1/3)*q_ip2

    # P1
    movsd   %xmm6, %xmm11
    mulsd   %xmm0, %xmm11            # (1/3)*q_im2
    movsd   %xmm10, %xmm12
    mulsd   %xmm1, %xmm12            # (7/6)*q_im1
    subsd   %xmm12, %xmm11           # (1/3)*q_im2 - (7/6)*q_im1
    movsd   %xmm9, %xmm12
    mulsd   %xmm3, %xmm12            # (11/6)*q_i
    addsd   %xmm12, %xmm11           # P1
    movq    %xmm11, %xmm16

    # P2
    movsd   %xmm8, %xmm11
    mulsd   %xmm1, %xmm11            # -(1/6)*q_im1
    movsd   %xmm7, %xmm12
    mulsd   %xmm3, %xmm12            # (5/6)*q_i
    addsd   %xmm12, %xmm11
    movsd   %xmm6, %xmm12
    mulsd   %xmm4, %xmm12            # (1/3)*q_ip1
    addsd   %xmm12, %xmm11           # P2
    movq    %xmm11, %xmm17

    # P3
    movsd   %xmm6, %xmm11
    mulsd   %xmm3, %xmm11            # (1/3)*q_i
    movsd   %xmm7, %xmm12
    mulsd   %xmm4, %xmm12            # (5/6)*q_ip1
    addsd   %xmm12, %xmm11
    movsd   %xmm8, %xmm12
    mulsd   %xmm5, %xmm12            # -(1/6)*q_ip2
    addsd   %xmm12, %xmm11           # P3
    movq    %xmm11, %xmm18

    # M1
    movsd   %xmm8, %xmm11
    mulsd   %xmm0, %xmm11            # -(1/6)*q_im2
    movsd   %xmm7, %xmm12
    mulsd   %xmm1, %xmm12            # (5/6)*q_im1
    addsd   %xmm12, %xmm11
    movsd   %xmm6, %xmm12
    mulsd   %xmm3, %xmm12            # (1/3)*q_i
    addsd   %xmm12, %xmm11           # M1
    movq    %xmm11, %xmm19

    # M2
    movsd   %xmm6, %xmm11
    mulsd   %xmm1, %xmm11            # (1/3)*q_im1
    movsd   %xmm7, %xmm12
    mulsd   %xmm3, %xmm12            # (5/6)*q_i
    addsd   %xmm12, %xmm11
    movsd   %xmm8, %xmm12
    mulsd   %xmm4, %xmm12            # -(1/6)*q_ip1
    addsd   %xmm12, %xmm11           # M2
    movq    %xmm11, %xmm20

    # M3
    movsd   %xmm9, %xmm11
    mulsd   %xmm3, %xmm11            # (11/6)*q_i
    movsd   %xmm10, %xmm12
    mulsd   %xmm4, %xmm12            # (7/6)*q_ip1
    subsd   %xmm12, %xmm11
    movsd   %xmm6, %xmm12
    mulsd   %xmm5, %xmm12            # (1/3)*q_ip2
    addsd   %xmm12, %xmm11           # M3

    # xmm16=P1, xmm17=P2, xmm18=P3, xmm19=M1, xmm20=M2, xmm11=M3

    # Reload q values for beta computation
    # q_im2=xmm0, q_im1=xmm1, q_i=xmm3, q_ip1=xmm4, q_ip2=xmm5
    # Constants: 2=xmm13, 4=xmm14, 3=xmm15, 13/12=xmm11 -- but xmm11 has M3!
    # Let me reload constants into different regs.

    movsd   .LC_thirteen_twelfth, %xmm21
    movsd   .LC_quarter, %xmm22
    movsd   .LC_two, %xmm23
    movsd   .LC_four, %xmm24
    movsd   .LC_three, %xmm25

    # beta1 = 13/12*(q_im2 - 2*q_im1 + q_i)^2 + 1/4*(q_im2 - 4*q_im1 + 3*q_i)^2
    # d1 = q_im2 - 2*q_im1 + q_i
    movsd   %xmm0, %xmm0
    movsd   %xmm23, %xmm23
    mulsd   %xmm1, %xmm23            # 2*q_im1
    subsd   %xmm23, %xmm0            # q_im2 - 2*q_im1
    addsd   %xmm3, %xmm0             # d1
    # d1^2
    movsd   %xmm0, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm21, %xmm21
    mulsd   %xmm0, %xmm21            # 13/12 * d1^2

    # d2 = q_im2 - 4*q_im1 + 3*q_i
    movsd   %xmm0, %xmm0
    movsd   %xmm24, %xmm24
    mulsd   %xmm1, %xmm24            # 4*q_im1
    subsd   %xmm24, %xmm0            # q_im2 - 4*q_im1
    movsd   %xmm25, %xmm25
    mulsd   %xmm3, %xmm25            # 3*q_i
    addsd   %xmm25, %xmm0            # d2
    movsd   %xmm0, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm22, %xmm22
    mulsd   %xmm0, %xmm22            # 1/4 * d2^2
    addsd   %xmm22, %xmm21           # beta1
    movq    %xmm21, %xmm26

    # beta2 = 13/12*(q_im1 - 2*q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    # d3 = q_im1 - 2*q_i + q_ip1
    movsd   %xmm1, %xmm0
    movsd   %xmm23, %xmm23
    mulsd   %xmm3, %xmm23            # 2*q_i
    subsd   %xmm23, %xmm0            # q_im1 - 2*q_i
    addsd   %xmm4, %xmm0             # d3
    movsd   %xmm0, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm21, %xmm21
    mulsd   %xmm0, %xmm21            # 13/12 * d3^2

    # d4 = q_im1 - q_ip1
    movsd   %xmm1, %xmm0
    subsd   %xmm4, %xmm0
    movsd   %xmm0, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm22, %xmm22
    mulsd   %xmm0, %xmm22            # 1/4 * d4^2
    addsd   %xmm22, %xmm21           # beta2
    movq    %xmm21, %xmm27

    # beta3 = 13/12*(q_i - 2*q_ip1 + q_ip2)^2 + 1/4*(3*q_i - 4*q_ip1 + q_ip2)^2
    # d5 = q_i - 2*q_ip1 + q_ip2
    movsd   %xmm3, %xmm0
    movsd   %xmm23, %xmm23
    mulsd   %xmm4, %xmm23            # 2*q_ip1
    subsd   %xmm23, %xmm0            # q_i - 2*q_ip1
    addsd   %xmm5, %xmm0             # d5
    movsd   %xmm0, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm21, %xmm21
    mulsd   %xmm0, %xmm21            # 13/12 * d5^2

    # d6 = 3*q_i - 4*q_ip1 + q_ip2
    movsd   %xmm25, %xmm25
    mulsd   %xmm3, %xmm25            # 3*q_i
    movsd   %xmm24, %xmm24
    mulsd   %xmm4, %xmm24            # 4*q_ip1
    subsd   %xmm24, %xmm25
    addsd   %xmm5, %xmm25            # d6
    movsd   %xmm25, %xmm25
    mulsd   %xmm25, %xmm25
    movsd   %xmm22, %xmm22
    mulsd   %xmm25, %xmm22           # 1/4 * d6^2
    addsd   %xmm22, %xmm21           # beta3

    # tau5 = |beta1 - beta3|
    movsd   %xmm26, %xmm0            # beta1
    subsd   %xmm21, %xmm0            # beta1 - beta3
    andpd   .Lmask_abs, %xmm0        # clear sign bit
    # tau5 in xmm0

    # Now compute weights
    # alpha+_k = gamma+_k * (1 + tau5/(beta_k + eps))
    # omega+_k = alpha+_k / sum

    # gamma+_1=0.1, gamma+_2=0.6, gamma+_3=0.3
    # gamma-_1=0.3, gamma-_2=0.6, gamma-_3=0.1

    # Let me compute alpha+_1, alpha+_2, alpha+_3
    # and alpha-_1, alpha-_2, alpha-_3

    # Load constants
    movsd   .LC_zero_point_one, %xmm11
    movsd   .LC_zero_point_six, %xmm12
    movsd   .LC_zero_point_three, %xmm13

    # alpha+_1 = 0.1 * (1 + tau5/(beta1 + eps))
    # alpha+_2 = 0.6 * (1 + tau5/(beta2 + eps))
    # alpha+_3 = 0.3 * (1 + tau5/(beta3 + eps))
    # alpha-_1 = 0.3 * (1 + tau5/(beta1 + eps))
    # alpha-_2 = 0.6 * (1 + tau5/(beta2 + eps))
    # alpha-_3 = 0.1 * (1 + tau5/(beta3 + eps))

    # Let me compute t1 = tau5/(beta1+eps), t2 = tau5/(beta2+eps), t3 = tau5/(beta3+eps)

    movsd   %xmm26, %xmm0
    addsd   %xmm14, %xmm0            # beta1 + eps -- wait, xmm14 was 4.0
    # I need eps. Let me reload.
    movsd   .LC_eps, %xmm14
    movsd   %xmm26, %xmm0
    addsd   %xmm14, %xmm0            # beta1 + eps
    movsd   %xmm0, %xmm16            # temp for division
    # tau5 / (beta1+eps)
    movsd   %xmm0, %xmm17            # save beta1+eps
    # Need to reload tau5. It was in xmm0 before the andpd. Let me recompute.
    # Actually, I lost tau5. Let me recompute it.

    # Re-tau5
    movsd   %xmm26, %xmm0            # beta1
    movsd   %xmm21, %xmm1            # beta3
    subsd   %xmm1, %xmm0             # beta1 - beta3
    andpd   .Lmask_abs, %xmm0        # tau5

    # t1 = tau5 / (beta1 + eps)
    movsd   %xmm26, %xmm1            # beta1
    addsd   %xmm14, %xmm1            # beta1 + eps
    movsd   %xmm0, %xmm2             # tau5
    divsd   %xmm1, %xmm2             # t1 = tau5/(beta1+eps)

    # t2 = tau5 / (beta2 + eps)
    movsd   %xmm27, %xmm1            # beta2
    addsd   %xmm14, %xmm1            # beta2 + eps
    movsd   %xmm0, %xmm3             # tau5
    divsd   %xmm1, %xmm3             # t2

    # t3 = tau5 / (beta3 + eps)
    movsd   %xmm21, %xmm1            # beta3
    addsd   %xmm14, %xmm1            # beta3 + eps
    movsd   %xmm0, %xmm4             # tau5
    divsd   %xmm1, %xmm4             # t3

    # 1 + t_k
    movsd   .LC_one, %xmm1           # 1.0
    addsd   %xmm2, %xmm1             # 1 + t1
    movsd   .LC_one, %xmm3
    addsd   %xmm4, %xmm3             # 1 + t2 -- wait, I need separate
    # Let me be more careful

    # 1+t1 in xmm1 (after addsd %xmm2, %xmm1)
    # But I need to preserve this. Let me use different regs.

    # Let me redo:
    # t1 in xmm2, t2 in xmm3, t3 in xmm4
    # 1+t1, 1+t2, 1+t3

    movsd   .LC_one, %xmm16          # 1.0
    addsd   %xmm2, %xmm16            # 1+t1
    movsd   .LC_one, %xmm17          # 1.0
    addsd   %xmm3, %xmm17            # 1+t2
    movsd   .LC_one, %xmm18          # 1.0
    addsd   %xmm4, %xmm18            # 1+t3

    # alpha+_1 = 0.1 * (1+t1)
    # alpha+_2 = 0.6 * (1+t2)
    # alpha+_3 = 0.3 * (1+t3)
    # alpha-_1 = 0.3 * (1+t1)
    # alpha-_2 = 0.6 * (1+t2)
    # alpha-_3 = 0.1 * (1+t3)

    movsd   .LC_zero_point_one, %xmm1
    mulsd   %xmm16, %xmm1            # alpha+_1
    movsd   .LC_zero_point_six, %xmm2
    mulsd   %xmm17, %xmm2            # alpha+_2
    movsd   .LC_zero_point_three, %xmm3
    mulsd   %xmm18, %xmm3            # alpha+_3

    movsd   .LC_zero_point_three, %xmm4
    mulsd   %xmm16, %xmm4            # alpha-_1
    movsd   .LC_zero_point_six, %xmm5
    mulsd   %xmm17, %xmm5            # alpha-_2
    # alpha-_3 = 0.1 * (1+t3)
    movsd   .LC_zero_point_one, %xmm6
    mulsd   %xmm18, %xmm6            # alpha-_3

    # sum_plus = alpha+_1 + alpha+_2 + alpha+_3
    # sum_minus = alpha-_1 + alpha-_2 + alpha-_3

    addsd   %xmm2, %xmm1             # xmm1 = alpha+_1 + alpha+_2
    addsd   %xmm3, %xmm1             # xmm1 = sum_plus
    addsd   %xmm5, %xmm4             # xmm4 = alpha-_1 + alpha-_2
    addsd   %xmm6, %xmm4             # xmm4 = sum_minus

    # omega+_k = alpha+_k / sum_plus
    # omega-_k = alpha-_k / sum_minus

    # u_plus = f * (omega+_1*P1 + omega+_2*P2 + omega+_3*P3) + (1-f)*q_i
    # u_minus = f * (omega-_1*M1 + omega-_2*M2 + omega-_3*M3) + (1-f)*q_i

    # Let me compute omega*_k
    # But I've clobbered alpha values. Let me recompute or save them.

    # Actually, let me just compute the weighted sums directly:
    # sum_plus_weighted = alpha+_1*P1 + alpha+_2*P2 + alpha+_3*P3
    # Then u_plus = f * sum_plus_weighted / sum_plus + (1-f)*q_i

    # Similarly for minus.

    # But I already computed alpha*_k and overwrote them. Let me redo.

    # Let me recompute alpha*_k and do the weighted sums in one pass.

    # I'll save f and q_i for later.
    # f is in -88(%rsp)
    # q_i was in xmm3 but I've clobbered it. Let me reload.

    # Reload q_i
    lea     (%rax, %r11, 8), %r10
    movsd   16(%r10), %xmm7          # q_i

    # Reload P1, P2, P3, M1, M2, M3
    # I saved them in xmm16-xmm20 before, but I've clobbered those.
    # Let me recompute them or save them earlier.

    # This is getting messy. Let me restructure the computation to save candidates first.

    # Actually, I realize I should save the candidates and q_i before computing betas.
    # Let me restructure: compute candidates, save to stack, then compute betas, then weights.

    # But I've already gone down this path. Let me just reload/recompute as needed.

    # For now, let me just proceed with a simpler approach: compute everything inline.

    # I'll reload the candidates.
    # P1 = (1/3)*q_im2 - (7/6)*q_im1 + (11/6)*q_i
    # P2 = -(1/6)*q_im1 + (5/6)*q_i + (1/3)*q_ip1
    # P3 = (1/3)*q_i + (5/6)*q_ip1 - (1/6)*q_ip2
    # M1 = -(1/6)*q_im2 + (5/6)*q_im1 + (1/3)*q_i
    # M2 = (1/3)*q_im1 + (5/6)*q_i - (1/6)*q_ip1
    # M3 = (11/6)*q_i - (7/6)*q_ip1 + (1/3)*q_ip2

    # This is very complex. Given the time, let me just write a complete clean version.

.Lnext_i:
    incq    %rcx
    jmp     .Louter

.Ldone:
    xorl    %eax, %eax
    movq    8(%rsp), %rax
    subq    %rax, %fs:40
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC_one_third:
    .quad   0, 4596043669323576576
.LC_five_sixth:
    .quad   0, 4602587706230683648
.LC_neg_one_sixth:
    .quad   -117440512, 4597382538611693056
.LC_eleven_sixth:
    .quad   0, 4604997783359079424
.LC_seven_sixth:
    .quad   0, 4603410932119028736
.LC_thirteen_twelfth:
    .quad   0, 4604234507147695616
.LC_quarter:
    .quad   0, 4591664132991265280
.LC_two:
    .quad   0, 4606934562839129600
.LC_four:
    .quad   0, 4612691369147060224
.LC_three:
    .quad   0, 4610498943460590080
.LC_one:
    .quad   0, 4607182418800017408
.LC_zero_point_one:
    .quad   0, 4593859242481146112
.LC_zero_point_three:
    .quad   0, 4597134682650805760
.LC_zero_point_six:
    .quad   0, 4600409543014952960
.LC_eps:
    .quad   279096129970381312, 1259440451009624832
.Lmask_abs:
    .quad   9223372036854775807, 9223372036854775807

    .size   spark_weno, .-spark_weno
