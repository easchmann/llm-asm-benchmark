.section .data
    .align 16
    const_1_6:      .double 0.16666666666666666
    const_1_3:      .double 0.33333333333333333
    const_5_6:      .double 0.83333333333333333
    const_7_6:      .double 1.16666666666666667
    const_11_6:     .double 1.83333333333333333
    const_2:        .double 2.0
    const_3:        .double 3.0
    const_4:        .double 4.0
    const_1:        .double 1.0
    const_1_4:      .double 0.25
    const_13_12:    .double 1.08333333333333333
    gamma_p1:       .double 0.1
    gamma_p2:       .double 0.6
    gamma_p3:       .double 0.3
    gamma_m1:       .double 0.3
    gamma_m2:       .double 0.6
    gamma_m3:       .double 0.1
    eps_val:        .double 1.0e-36
    .align 16
    abs_mask:
        .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    movdqa %xmm15, -56(%rbp)

    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    mov %rdx, %r14            # r14 = flat
    movsd %xmm0, -64(%rbp)    # smalldens
    movsd %xmm1, -72(%rbp)    # smallpres
    mov %rcx, %r15            # r15 = qm
    mov %r8, %rbx             # rbx = qp

    xor %r10, %r10            # i = 0

.loop_cells:
    cmp %r12, %r10
    jge .done_cells

    movsd (%r14, %r10, 8), %xmm15  # flat[i]
    xor %r11, %r11                 # v = 0

.loop_vars:
    cmp $7, %r11
    jge .next_cell_outer

    # Load q[i-2], q[i-1], q[i], q[i+1], q[i+2]
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm0   # q[i-2]

    mov %r10, %rax
    add $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm1   # q[i-1]

    mov %r10, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm2   # q[i]

    mov %r10, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm3   # q[i+1]

    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm4   # q[i+2]

    # Compute P stencils
    # P1 = (1/3)*q[i-2] - (7/6)*q[i-1] + (11/6)*q[i]
    movsd %xmm0, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd const_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -80(%rbp)

    # P2 = -(1/6)*q[i-1] + (5/6)*q[i] + (1/3)*q[i+1]
    movsd %xmm1, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd const_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd const_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -88(%rbp)

    # P3 = (1/3)*q[i] + (5/6)*q[i+1] - (1/6)*q[i+2]
    movsd %xmm2, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd const_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd const_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -96(%rbp)

    # Compute M stencils
    # M1 = -(1/6)*q[i-2] + (5/6)*q[i-1] + (1/3)*q[i]
    movsd %xmm0, %xmm5
    mulsd const_1_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd const_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd const_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -104(%rbp)

    # M2 = (1/3)*q[i-1] + (5/6)*q[i] - (1/6)*q[i+1]
    movsd %xmm1, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd const_5_6(%rip), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd const_1_6(%rip), %xmm5
    subsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp)

    # M3 = (11/6)*q[i] - (7/6)*q[i+1] + (1/3)*q[i+2]
    movsd %xmm2, %xmm5
    mulsd const_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd const_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd const_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)

    # Compute smoothness indicators
    # beta1 = 13/12*(q[i-2]-2*q[i-1]+q[i])^2 + 1/4*(q[i-2]-4*q[i-1]+3*q[i])^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd const_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd const_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd const_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -128(%rbp)

    # beta2 = 13/12*(q[i-1]-2*q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_13_12(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)

    # beta3 = 13/12*(q[i]-2*q[i+1]+q[i+2])^2 + 1/4*(3*q[i]-4*q[i+1]+q[i+2])^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd const_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_13_12(%rip), %xmm5

    movsd %xmm2, %xmm6
    mulsd const_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd const_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -144(%rbp)

    # tau5 = |beta1 - beta3|
    movsd -128(%rbp), %xmm5
    subsd -144(%rbp), %xmm5
    movapd abs_mask(%rip), %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -152(%rbp)

    # Compute weights for right face
    movsd eps_val(%rip), %xmm6

    # alpha_p1 = gamma_p1 * (1 + tau5 / (beta1 + eps))
    movsd -128(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm7
    divsd %xmm5, %xmm7
    addsd const_1(%rip), %xmm7
    mulsd gamma_p1(%rip), %xmm7
    movsd %xmm7, -160(%rbp)

    # alpha_p2
    movsd -136(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm7
    divsd %xmm5, %xmm7
    addsd const_1(%rip), %xmm7
    mulsd gamma_p2(%rip), %xmm7
    movsd %xmm7, -168(%rbp)

    # alpha_p3
    movsd -144(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm7
    divsd %xmm5, %xmm7
    addsd const_1(%rip), %xmm7
    mulsd gamma_p3(%rip), %xmm7
    movsd %xmm7, -176(%rbp)

    # Normalize weights for right face
    movsd -160(%rbp), %xmm5
    addsd -168(%rbp), %xmm5
    addsd -176(%rbp), %xmm5

    movsd -160(%rbp), %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -160(%rbp)

    movsd -168(%rbp), %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -168(%rbp)

    movsd -176(%rbp), %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -176(%rbp)

    # Compute weights for left face
    # alpha_m1
    movsd -128(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm7
    divsd %xmm5, %xmm7
    addsd const_1(%rip), %xmm7
    mulsd gamma_m1(%rip), %xmm7
    movsd %xmm7, -184(%rbp)

    # alpha_m2
    movsd -136(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm7
    divsd %xmm5, %xmm7
    addsd const_1(%rip), %xmm7
    mulsd gamma_m2(%rip), %xmm7
    movsd %xmm7, -192(%rbp)

    # alpha_m3
    movsd -144(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm7
    divsd %xmm5, %xmm7
    addsd const_1(%rip), %xmm7
    mulsd gamma_m3(%rip), %xmm7
    movsd %xmm7, -200(%rbp)

    # Normalize weights for left face
    movsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    addsd -200(%rbp), %xmm5

    movsd -184(%rbp), %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -184(%rbp)

    movsd -192(%rbp), %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -192(%rbp)

    movsd -200(%rbp), %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -200(%rbp)

    # u+ = flat*sum(omega_p*P) + (1-flat)*q[i]
    movsd -80(%rbp), %xmm5
    mulsd -160(%rbp), %xmm5
    movsd -88(%rbp), %xmm6
    mulsd -168(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -96(%rbp), %xmm6
    mulsd -176(%rbp), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm15, %xmm5

    movsd const_1(%rip), %xmm6
    subsd %xmm15, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -208(%rbp)

    # u- = flat*sum(omega_m*M) + (1-flat)*q[i]
    movsd -104(%rbp), %xmm5
    mulsd -184(%rbp), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd -192(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd -200(%rbp), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm15, %xmm5

    movsd const_1(%rip), %xmm6
    subsd %xmm15, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -216(%rbp)

    # Monotonicity check: if (u+ - q[i])*(q[i] - u-) <= 0
    movsd -208(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd -216(%rbp), %xmm6
    mulsd %xmm6, %xmm5

    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jg .no_fix
    movsd %xmm2, -208(%rbp)
    movsd %xmm2, -216(%rbp)

.no_fix:
    # Store qm and qp
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax

    movsd -216(%rbp), %xmm5
    movsd %xmm5, (%r15, %rax, 8)

    movsd -208(%rbp), %xmm5
    movsd %xmm5, (%rbx, %rax, 8)

    inc %r11
    jmp .loop_vars

.next_cell_outer:
    inc %r10
    jmp .loop_cells

.done_cells:
    # Apply density and pressure clamps
    xor %r10, %r10
.clamp_loop:
    cmp %r12, %r10
    jge .clamp_done

    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1

    # Clamp qm
    mov %r10, %rax
    imul $7, %rax

    movsd (%r15, %rax, 8), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r15, %rax, 8)

    movsd 32(%r15, %rax, 8), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%r15, %rax, 8)

    # Clamp qp
    movsd (%rbx, %rax, 8), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%rbx, %rax, 8)

    movsd 32(%rbx, %rax, 8), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%rbx, %rax, 8)

    inc %r10
    jmp .clamp_loop

.clamp_done:
    movdqa -56(%rbp), %xmm15
    mov -40(%rbp), %r15
    mov -32(%rbp), %r14
    mov -24(%rbp), %r13
    mov -16(%rbp), %r12
    mov -8(%rbp), %rbx
    leave
    ret
