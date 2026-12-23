.section .rodata
.align 32
one:            .double 1.0
c_1_3:          .double 0.3333333333333333
c_7_6:          .double 1.1666666666666667
c_11_6:         .double 1.8333333333333333
c_1_6:          .double 0.16666666666666666
c_5_6:          .double 0.8333333333333333
c_13_12:        .double 1.0833333333333333
c_1_4:          .double 0.25
c_2:            .double 2.0
c_3:            .double 3.0
c_4:            .double 4.0
c_eps:          .double 1e-36
c_gamma_p1:     .double 0.1
c_gamma_p2:     .double 0.6
c_gamma_p3:     .double 0.3
c_gamma_m1:     .double 0.3
c_gamma_m2:     .double 0.6
c_gamma_m3:     .double 0.1
signbit:        .quad 0x8000000000000000
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF

.section .text
.global spark_weno
.type spark_weno, @function
spark_weno:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $72, %rsp

    mov %rdi, %rbx                # n
    test %rbx, %rbx
    jle .Lreturn

    movsd %xmm0, (%rsp)           # smalldens
    movsd %xmm1, 8(%rsp)          # smallpres

    mov %rsi, %r10                # q_im2 = q (cell -2)
    lea 56(%rsi), %r11            # q_im1
    lea 112(%rsi), %r12           # q_i
    lea 168(%rsi), %r13           # q_ip1
    lea 224(%rsi), %r14           # q_ip2
    mov %rdx, %r15                # flat_ptr
    mov %rcx, %rbp                # qm (6th arg)
    mov %r8, %r9                  # qp (7th arg)

.Louter_loop:
    movsd (%r15), %xmm3           # f = flat[i]
    movsd one(%rip), %xmm4
    subsd %xmm3, %xmm4            # %xmm4 = 1-f

    xor %rax, %rax                # variable index v = 0..6

.Linner_loop:
    # Load q values for variable v (offset %rax*8)
    movsd (%r10,%rax,8), %xmm5    # q_im2
    movsd (%r11,%rax,8), %xmm6    # q_im1
    movsd (%r12,%rax,8), %xmm7    # q_i
    movsd (%r13,%rax,8), %xmm8    # q_ip1
    movsd (%r14,%rax,8), %xmm9    # q_ip2

    # --- Compute P1, P2, P3, M1, M2, M3 ---
    # P1 = (1/3)*q_im2 - (7/6)*q_im1 + (11/6)*q_i
    movsd c_1_3(%rip), %xmm10
    mulsd %xmm5, %xmm10
    movsd c_7_6(%rip), %xmm0
    mulsd %xmm6, %xmm0
    subsd %xmm0, %xmm10
    movsd c_11_6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm10           # P1 in %xmm10

    # P2 = -(1/6)*q_im1 + (5/6)*q_i + (1/3)*q_ip1
    movsd c_1_6(%rip), %xmm11
    mulsd %xmm6, %xmm11
    xorpd signbit(%rip), %xmm11
    movsd c_5_6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm11
    movsd c_1_3(%rip), %xmm0
    mulsd %xmm8, %xmm0
    addsd %xmm0, %xmm11           # P2 in %xmm11

    # P3 = (1/3)*q_i + (5/6)*q_ip1 - (1/6)*q_ip2
    movsd c_1_3(%rip), %xmm12
    mulsd %xmm7, %xmm12
    movsd c_5_6(%rip), %xmm0
    mulsd %xmm8, %xmm0
    addsd %xmm0, %xmm12
    movsd c_1_6(%rip), %xmm0
    mulsd %xmm9, %xmm0
    xorpd signbit(%rip), %xmm0
    addsd %xmm0, %xmm12           # P3 in %xmm12

    # M1 = -(1/6)*q_im2 + (5/6)*q_im1 + (1/3)*q_i
    movsd c_1_6(%rip), %xmm13
    mulsd %xmm5, %xmm13
    xorpd signbit(%rip), %xmm13
    movsd c_5_6(%rip), %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm13
    movsd c_1_3(%rip), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm13           # M1 in %xmm13

    # M2 = (1/3)*q_im1 + (5/6)*q_i - (1/6)*q_ip1
    movsd c_1_3(%rip), %xmm14
    mulsd %xmm6, %xmm14
    movsd c_5_6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm14
    movsd c_1_6(%rip), %xmm0
    mulsd %xmm8, %xmm0
    xorpd signbit(%rip), %xmm0
    addsd %xmm0, %xmm14           # M2 in %xmm14

    # M3 = (11/6)*q_i - (7/6)*q_ip1 + (1/3)*q_ip2
    movsd c_11_6(%rip), %xmm15
    mulsd %xmm7, %xmm15
    movsd c_7_6(%rip), %xmm0
    mulsd %xmm8, %xmm0
    xorpd signbit(%rip), %xmm0
    addsd %xmm0, %xmm15
    movsd c_1_3(%rip), %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm15           # M3 in %xmm15

    # --- Compute smoothness indicators beta1, beta2, beta3 ---
    # beta1 = 13/12*(q_im2 - 2*q_im1 + q_i)^2 + 1/4*(q_im2 - 4*q_im1 + 3*q_i)^2
    movsd %xmm6, %xmm0
    addsd %xmm0, %xmm0            # 2*q_im1
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1            # q_im2 - 2*q_im1
    addsd %xmm7, %xmm1            # + q_i
    mulsd %xmm1, %xmm1
    movsd c_13_12(%rip), %xmm0
    mulsd %xmm0, %xmm1            # part1 in %xmm1

    movsd c_4(%rip), %xmm0
    mulsd %xmm6, %xmm0            # 4*q_im1
    movsd %xmm5, %xmm5
    subsd %xmm0, %xmm5            # q_im2 - 4*q_im1
    movsd c_3(%rip), %xmm0
    mulsd %xmm7, %xmm0            # 3*q_i
    addsd %xmm0, %xmm5
    mulsd %xmm5, %xmm5
    movsd c_1_4(%rip), %xmm0
    mulsd %xmm0, %xmm5            # part2 in %xmm5
    addsd %xmm5, %xmm1            # beta1 in %xmm1

    # beta2 = 13/12*(q_im1 - 2*q_i + q_ip1)^2 + 1/4*(q_im1 - q_ip1)^2
    movsd %xmm7, %xmm5
    addsd %xmm5, %xmm5            # 2*q_i
    movsd %xmm6, %xmm0
    subsd %xmm5, %xmm0            # q_im1 - 2*q_i
    addsd %xmm8, %xmm0            # + q_ip1
    mulsd %xmm0, %xmm0
    movsd c_13_12(%rip), %xmm5
    mulsd %xmm5, %xmm0            # part1 in %xmm0

    movsd %xmm6, %xmm5
    subsd %xmm8, %xmm5            # q_im1 - q_ip1
    mulsd %xmm5, %xmm5
    movsd c_1_4(%rip), %xmm6
    mulsd %xmm6, %xmm5            # part2 in %xmm5
    addsd %xmm5, %xmm0            # beta2 in %xmm0

    # beta3 = 13/12*(q_i - 2*q_ip1 + q_ip2)^2 + 1/4*(3*q_i - 4*q_ip1 + q_ip2)^2
    movsd %xmm8, %xmm5
    addsd %xmm5, %xmm5            # 2*q_ip1
    movsd %xmm7, %xmm6
    subsd %xmm5, %xmm6            # q_i - 2*q_ip1
    addsd %xmm9, %xmm6            # + q_ip2
    mulsd %xmm6, %xmm6
    movsd c_13_12(%rip), %xmm5
    mulsd %xmm5, %xmm6            # part1 in %xmm6

    movsd %xmm7, %xmm5
    mulsd c_3(%rip), %xmm5        # 3*q_i
    movsd %xmm8, %xmm0
    mulsd c_4(%rip), %xmm0        # 4*q_ip1
    subsd %xmm0, %xmm5
    addsd %xmm9, %xmm5
    mulsd %xmm5, %xmm5
    movsd c_1_4(%rip), %xmm0
    mulsd %xmm0, %xmm5            # part2 in %xmm5
    addsd %xmm5, %xmm6            # beta3 in %xmm6

    # Save betas to stack
    movsd %xmm1, 16(%rsp)
    movsd %xmm0, 24(%rsp)
    movsd %xmm6, 32(%rsp)

    # tau5 = |beta1 - beta3|
    movsd %xmm1, %xmm5
    subsd %xmm6, %xmm5
    andpd abs_mask(%rip), %xmm5   # tau5 in %xmm5

    # --- Compute plus weights and uplus ---
    # beta_k + eps
    movsd 16(%rsp), %xmm1
    addsd c_eps(%rip), %xmm1
    movsd 24(%rsp), %xmm8
    addsd c_eps(%rip), %xmm8
    movsd 32(%rsp), %xmm9
    addsd c_eps(%rip), %xmm9

    # alpha_plus_1
    movsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    addsd one(%rip), %xmm0
    mulsd c_gamma_p1(%rip), %xmm0

    # alpha_plus_2
    movsd %xmm5, %xmm1
    divsd %xmm8, %xmm1
    addsd one(%rip), %xmm1
    mulsd c_gamma_p2(%rip), %xmm1

    # alpha_plus_3
    movsd %xmm5, %xmm8
    divsd %xmm9, %xmm8
    addsd one(%rip), %xmm8
    mulsd c_gamma_p3(%rip), %xmm8

    # sum_alpha_plus
    movsd %xmm0, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm8, %xmm9

    # omega_plus
    divsd %xmm9, %xmm0
    divsd %xmm9, %xmm1
    divsd %xmm9, %xmm8

    # uplus = f * (omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*q_i
    movsd %xmm0, %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm9
    movsd %xmm8, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm0, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm7, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm9            # uplus in %xmm9
    movsd %xmm9, %xmm10           # save uplus in %xmm10

    # --- Compute minus weights and uminus ---
    # Reload betas
    movsd 16(%rsp), %xmm1
    movsd 24(%rsp), %xmm8
    movsd 32(%rsp), %xmm9

    # tau5 = |beta1 - beta3|
    movsd %xmm1, %xmm0
    subsd %xmm9, %xmm0
    andpd abs_mask(%rip), %xmm0   # tau5 in %xmm0

    # beta_k + eps
    addsd c_eps(%rip), %xmm1
    addsd c_eps(%rip), %xmm8
    addsd c_eps(%rip), %xmm9

    # alpha_minus_1 = 0.3 * (1 + tau5/(beta1+eps))
    movsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    addsd one(%rip), %xmm5
    mulsd c_gamma_m1(%rip), %xmm5

    # alpha_minus_2 = 0.6 * (1 + tau5/(beta2+eps))
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1
    addsd one(%rip), %xmm1
    mulsd c_gamma_m2(%rip), %xmm1

    # alpha_minus_3 = 0.1 * (1 + tau5/(beta3+eps))
    movsd %xmm0, %xmm8
    divsd %xmm9, %xmm8
    addsd one(%rip), %xmm8
    mulsd c_gamma_m3(%rip), %xmm8

    # sum_alpha_minus
    movsd %xmm5, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm8, %xmm9

    # omega_minus
    divsd %xmm9, %xmm5
    divsd %xmm9, %xmm1
    divsd %xmm9, %xmm8

    # uminus = f * (omega1*M1 + omega2*M2 + omega3*M3) + (1-f)*q_i
    movsd %xmm5, %xmm9
    mulsd %xmm13, %xmm9
    movsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd %xmm0, %xmm9
    movsd %xmm8, %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm0, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm7, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm9            # uminus in %xmm9

    # Limiting: if (uplus - q_i)*(q_i - uminus) <= 0 then uplus = uminus = q_i
    movsd %xmm10, %xmm0
    subsd %xmm7, %xmm0            # uplus - q_i
    movsd %xmm7, %xmm1
    subsd %xmm9, %xmm1            # q_i - uminus
    mulsd %xmm1, %xmm0            # product
    xorpd %xmm1, %xmm1            # zero
    ucomisd %xmm1, %xmm0
    ja .Lskip_limit
    movsd %xmm7, %xmm10
    movsd %xmm7, %xmm9
.Lskip_limit:

    # Store results
    movsd %xmm10, (%r9,%rax,8)    # qp
    movsd %xmm9, (%rbp,%rax,8)    # qm

    inc %rax
    cmp $7, %rax
    jne .Linner_loop

    # Enforce minimum density (v=0) and pressure (v=4)
    # qm density
    movsd (%rbp), %xmm0
    maxsd (%rsp), %xmm0
    movsd %xmm0, (%rbp)
    # qp density
    movsd (%r9), %xmm0
    maxsd (%rsp), %xmm0
    movsd %xmm0, (%r9)
    # qm pressure
    movsd 32(%rbp), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    # qp pressure
    movsd 32(%r9), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%r9)

    # Advance pointers for next cell
    add $56, %r10
    add $56, %r11
    add $56, %r12
    add $56, %r13
    add $56, %r14
    add $8, %r15
    add $56, %rbp
    add $56, %r9

    dec %rbx
    jnz .Louter_loop

.Lreturn:
    add $72, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size spark_weno, .-spark_weno
