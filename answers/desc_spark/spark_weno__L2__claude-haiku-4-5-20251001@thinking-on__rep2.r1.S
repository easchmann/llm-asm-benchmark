.text
.align 16

.globl spark_weno

spark_weno:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # r8 = qm
    # r9 = qp
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $768, %rsp
    
    mov %rdi, -8(%rbp)          # save n
    mov %rsi, -16(%rbp)         # save q
    mov %rdx, -24(%rbp)         # save flat
    movsd %xmm0, -32(%rbp)      # save smalldens
    movsd %xmm1, -40(%rbp)      # save smallpres
    mov %r8, -48(%rbp)          # save qm
    mov %r9, -56(%rbp)          # save qp
    
    xor %r10, %r10              # i = 0
    
.Lcell_loop:
    cmp %rdi, %r10
    jge .Ldone
    
    # Load flat[i]
    mov -24(%rbp), %rax
    movsd (%rax, %r10, 8), %xmm14
    movsd .LC_one(%rip), %xmm15
    subsd %xmm14, %xmm15        # 1 - flat[i]
    
    xor %r11, %r11              # v = 0
    
.Lvar_loop:
    cmp $7, %r11
    jge .Lcell_loop_end
    
    # Compute base address for q[7*i + v]
    # Offset = 56*i + 8*v
    mov %r10, %rax
    imul $56, %rax              # 56*i
    mov %r11, %rcx
    shl $3, %rcx                # 8*v
    add %rcx, %rax              # 56*i + 8*v
    mov -16(%rbp), %rcx
    add %rcx, %rax              # q + (56*i + 8*v)
    mov %rax, %r12              # save base address
    
    # Load 5 consecutive values
    movsd 0(%r12), %xmm0
    movsd 56(%r12), %xmm1
    movsd 112(%r12), %xmm2
    movsd 168(%r12), %xmm3
    movsd 224(%r12), %xmm4
    
    # Save for reuse
    movsd %xmm0, -64(%rbp)
    movsd %xmm1, -72(%rbp)
    movsd %xmm2, -80(%rbp)
    movsd %xmm3, -88(%rbp)
    movsd %xmm4, -96(%rbp)
    
    # Compute P1, P2, P3
    # P1 = (1/3)*q0 - (7/6)*q1 + (11/6)*q2
    movsd %xmm0, %xmm5
    mulsd .LC_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)     # P1
    
    # P2 = -(1/6)*q1 + (5/6)*q2 + (1/3)*q3
    movsd %xmm1, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd .LC_5_6(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    mulsd .LC_1_3(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, -112(%rbp)     # P2
    
    # P3 = (1/3)*q2 + (5/6)*q3 - (1/6)*q4
    movsd %xmm2, %xmm5
    mulsd .LC_1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)     # P3
    
    # Compute M1, M2, M3
    # M1 = -(1/6)*q0 + (5/6)*q1 + (1/3)*q2
    movsd %xmm0, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm1, %xmm5
    mulsd .LC_5_6(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd .LC_1_3(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, -128(%rbp)     # M1
    
    # M2 = (1/3)*q1 + (5/6)*q2 - (1/6)*q3
    movsd %xmm1, %xmm5
    mulsd .LC_1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)     # M2
    
    # M3 = (11/6)*q2 - (7/6)*q3 + (1/3)*q4
    movsd %xmm2, %xmm5
    mulsd .LC_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -144(%rbp)     # M3
    
    # Compute smoothness indicators
    # beta1 = 13/12*(q0-2*q1+q2)^2 + 1/4*(q0-4*q1+3*q2)^2
    movsd %xmm0, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    
    movsd %xmm0, %xmm5
    movsd .LC_4(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd .LC_3(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -152(%rbp)     # beta1
    
    # beta2 = 13/12*(q1-2*q2+q3)^2 + 1/4*(q1-q3)^2
    movsd %xmm1, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -160(%rbp)     # beta2
    
    # beta3 = 13/12*(q2-2*q3+q4)^2 + 1/4*(3*q2-4*q3+q4)^2
    movsd %xmm2, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    
    movsd .LC_3(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .LC_4(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -168(%rbp)     # beta3
    
    # Compute tau5 = |beta1 - beta3|
    movsd -152(%rbp), %xmm5
    movsd -168(%rbp), %xmm6
    subsd %xmm6, %xmm5
    mov .LC_sign_mask(%rip), %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -176(%rbp)     # tau5
    
    # Compute weights for positive side
    movsd .LC_eps(%rip), %xmm12
    movsd -176(%rbp), %xmm13    # tau5
    
    # alpha1+ = 0.1 * (1 + tau5/(beta1+eps))
    movsd -152(%rbp), %xmm5
    addsd %xmm12, %xmm5
    movsd %xmm13, %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_one(%rip), %xmm5
    addsd %xmm6, %xmm5
    mulsd .LC_0_1(%rip), %xmm5
    movsd %xmm5, -184(%rbp)
    
    # alpha2+ = 0.6 * (1 + tau5/(beta2+eps))
    movsd -160(%rbp), %xmm5
    addsd %xmm12, %xmm5
    movsd %xmm13, %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_one(%rip), %xmm5
    addsd %xmm6, %xmm5
    mulsd .LC_0_6(%rip), %xmm5
    movsd %xmm5, -192(%rbp)
    
    # alpha3+ = 0.3 * (1 + tau5/(beta3+eps))
    movsd -168(%rbp), %xmm5
    addsd %xmm12, %xmm5
    movsd %xmm13, %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_one(%rip), %xmm5
    addsd %xmm6, %xmm5
    mulsd .LC_0_3(%rip), %xmm5
    movsd %xmm5, -200(%rbp)
    
    # Sum alphas for normalization
    movsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    addsd -200(%rbp), %xmm5
    movsd %xmm5, -208(%rbp)
    
    # Normalize: omega+ = alpha+ / sum
    movsd -184(%rbp), %xmm5
    divsd -208(%rbp), %xmm5
    movsd %xmm5, -184(%rbp)
    
    movsd -192(%rbp), %xmm5
    divsd -208(%rbp), %xmm5
    movsd %xmm5, -192(%rbp)
    
    movsd -200(%rbp), %xmm5
    divsd -208(%rbp), %xmm5
    movsd %xmm5, -200(%rbp)
    
    # Compute weights for negative side
    # alpha1- = 0.3 * (1 + tau5/(beta1+eps))
    movsd -152(%rbp), %xmm5
    addsd %xmm12, %xmm5
    movsd %xmm13, %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_one(%rip), %xmm5
    addsd %xmm6, %xmm5
    mulsd .LC_0_3(%rip), %xmm5
    movsd %xmm5, -216(%rbp)
    
    # alpha2- = 0.6 * (1 + tau5/(beta2+eps))
    movsd -160(%rbp), %xmm5
    addsd %xmm12, %xmm5
    movsd %xmm13, %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_one(%rip), %xmm5
    addsd %xmm6, %xmm5
    mulsd .LC_0_6(%rip), %xmm5
    movsd %xmm5, -224(%rbp)
    
    # alpha3- = 0.1 * (1 + tau5/(beta3+eps))
    movsd -168(%rbp), %xmm5
    addsd %xmm12, %xmm5
    movsd %xmm13, %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_one(%rip), %xmm5
    addsd %xmm6, %xmm5
    mulsd .LC_0_1(%rip), %xmm5
    movsd %xmm5, -232(%rbp)
    
    # Sum alphas for normalization
    movsd -216(%rbp), %xmm5
    addsd -224(%rbp), %xmm5
    addsd -232(%rbp), %xmm5
    movsd %xmm5, -240(%rbp)
    
    # Normalize: omega- = alpha- / sum
    movsd -216(%rbp), %xmm5
    divsd -240(%rbp), %xmm5
    movsd %xmm5, -216(%rbp)
    
    movsd -224(%rbp), %xmm5
    divsd -240(%rbp), %xmm5
    movsd %xmm5, -224(%rbp)
    
    movsd -232(%rbp), %xmm5
    divsd -240(%rbp), %xmm5
    movsd %xmm5, -232(%rbp)
    
    # Compute u+ = omega1+*P1 + omega2+*P2 + omega3+*P3
    movsd -104(%rbp), %xmm5     # P1
    mulsd -184(%rbp), %xmm5
    movsd -112(%rbp), %xmm6     # P2
    mulsd -192(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6     # P3
    mulsd -200(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -248(%rbp)     # u+_weno
    
    # Compute u- = omega1-*M1 + omega2-*M2 + omega3-*M3
    movsd -128(%rbp), %xmm5     # M1
    mulsd -216(%rbp), %xmm5
    movsd -136(%rbp), %xmm6     # M2
    mulsd -224(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -144(%rbp), %xmm6     # M3
    mulsd -232(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -256(%rbp)     # u-_weno
    
    # Apply blending with flat
    # u+ = flat*u+_weno + (1-flat)*q_i
    movsd -248(%rbp), %xmm5
    mulsd %xmm14, %xmm5
    movsd -80(%rbp), %xmm6      # q_i
    mulsd %xmm15, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -264(%rbp)     # final u+
    
    # u- = flat*u-_weno + (1-flat)*q_i
    movsd -256(%rbp), %xmm5
    mulsd %xmm14, %xmm5
    movsd -80(%rbp), %xmm6      # q_i
    mulsd %xmm15, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -272(%rbp)     # final u-
    
    # Check if (u+ - q_i)(q_i - u-) <= 0
    movsd -264(%rbp), %xmm5
    movsd -80(%rbp), %xmm6
    subsd %xmm6, %xmm5          # u+ - q_i
    
    movsd -80(%rbp), %xmm6
    movsd -272(%rbp), %xmm7
    subsd %xmm7, %xmm6          # q_i - u-
    
    mulsd %xmm6, %xmm5          # (u+ - q_i)(q_i - u-)
    
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5         # product - 0
    ja .Lno_clip                # if product > 0, skip clipping
    
    # Apply clipping: u+ = u- = q_i
    movsd -80(%rbp), %xmm5
    movsd %xmm5, -264(%rbp)
    movsd %xmm5, -272(%rbp)
    
.Lno_clip:
    # Apply minimum clamps
    # If v == 0 (density): clamp to smalldens
    # If v == 4 (pressure): clamp to smallpres
    
    cmp $0, %r11
    jne .Lnot_density_plus
    movsd -264(%rbp), %xmm5
    movsd -32(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -264(%rbp)
    movsd -272(%rbp), %xmm5
    movsd -32(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -272(%rbp)
.Lnot_density_plus:
    
    cmp $4, %r11
    jne .Lnot_pressure_plus
    movsd -264(%rbp), %xmm5
    movsd -40(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -264(%rbp)
    movsd -272(%rbp), %xmm5
    movsd -40(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -272(%rbp)
.Lnot_pressure_plus:
    
    # Store results
    # qm[7*i + v] = u-
    # qp[7*i + v] = u+
    
    mov %r10, %rax
    imul $56, %rax              # 56*i
    mov %r11, %rcx
    shl $3, %rcx                # 8*v
    add %rcx, %rax              # 56*i + 8*v
    
    mov -48(%rbp), %rcx         # qm
    add %rax, %rcx
    movsd -272(%rbp), %xmm5
    movsd %xmm5, (%rcx)
    
    mov -56(%rbp), %rcx         # qp
    add %rax, %rcx
    movsd -264(%rbp), %xmm5
    movsd %xmm5, (%rcx)
    
    inc %r11
    jmp .Lvar_loop
    
.Lcell_loop_end:
    inc %r10
    jmp .Lcell_loop
    
.Ldone:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_one:         .quad 0x3ff0000000000000
.LC_2:           .quad 0x4000000000000000
.LC_3:           .quad 0x4008000000000000
.LC_4:           .quad 0x4010000000000000
.LC_0_1:         .quad 0x3fb999999999999a
.LC_0_3:         .quad 0x3fd3333333333333
.LC_0_6:         .quad 0x3fe3333333333333
.LC_1_3:         .quad 0x3fd5555555555555
.LC_1_6:         .quad 0x3fc5555555555555
.LC_1_4:         .quad 0x3fc0000000000000
.LC_5_6:         .quad 0x3fe4aaaaaaaaaaab
.LC_7_6:         .quad 0x3fe2aaaaaaaaaaab
.LC_11_6:        .quad 0x3fe2666666666666
.LC_13_12:       .quad 0x3feaaaaaaaaaaaab
.LC_eps:         .quad 0x3c1c8c1d14e08c0d
.LC_sign_mask:   .quad 0x7fffffffffffffff
