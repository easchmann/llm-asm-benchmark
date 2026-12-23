.section .data
    .align 16
    const_1_6:      .double 1.0/6.0
    const_1_3:      .double 1.0/3.0
    const_5_6:      .double 5.0/6.0
    const_7_6:      .double 7.0/6.0
    const_11_6:     .double 11.0/6.0
    const_2:        .double 2.0
    const_3:        .double 3.0
    const_4:        .double 4.0
    const_1:        .double 1.0
    const_1_4:      .double 0.25
    const_13_12:    .double 13.0/12.0
    gamma_p1:       .double 0.1
    gamma_p2:       .double 0.6
    gamma_p3:       .double 0.3
    gamma_m1:       .double 0.3
    gamma_m2:       .double 0.6
    gamma_m3:       .double 0.1
    eps_val:        .double 1.0e-36
    sign_mask:      .quad 0x8000000000000000

.section .text
.globl spark_weno
spark_weno:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 152

    mov r12, rdi            # n
    mov r13, rsi            # q
    mov r14, rdx            # flat
    mov r15, rcx            # qm
    mov rbx, r8             # qp
    movsd [rbp-160], xmm0   # smalldens
    movsd [rbp-168], xmm1   # smallpres

    xor r10, r10            # i = 0

.loop_cells:
    cmp r10, r12
    jge .done_cells

    movsd xmm15, [r14 + 8*r10]  # flat[i]
    xor r11, r11                # v = 0

.loop_vars:
    cmp r11, 7
    jge .next_cell_outer

    # Load q[i-2..i+2]
    mov rax, r10
    imul rax, 7
    add rax, r11
    movsd xmm0, [r13 + 8*rax]   # q[i-2]
    
    mov rax, r10
    add rax, 1
    imul rax, 7
    add rax, r11
    movsd xmm1, [r13 + 8*rax]   # q[i-1]
    
    mov rax, r10
    add rax, 2
    imul rax, 7
    add rax, r11
    movsd xmm2, [r13 + 8*rax]   # q[i]
    
    mov rax, r10
    add rax, 3
    imul rax, 7
    add rax, r11
    movsd xmm3, [r13 + 8*rax]   # q[i+1]
    
    mov rax, r10
    add rax, 4
    imul rax, 7
    add rax, r11
    movsd xmm4, [r13 + 8*rax]   # q[i+2]

    # Compute P stencils
    # P1 = (1/3)*q[i-2] - (7/6)*q[i-1] + (11/6)*q[i]
    movsd xmm5, xmm0
    mulsd xmm5, [rel const_1_3]
    movsd xmm6, xmm1
    mulsd xmm6, [rel const_7_6]
    subsd xmm5, xmm6
    movsd xmm6, xmm2
    mulsd xmm6, [rel const_11_6]
    addsd xmm5, xmm6
    movsd [rbp-16], xmm5        # P1

    # P2 = -(1/6)*q[i-1] + (5/6)*q[i] + (1/3)*q[i+1]
    movsd xmm5, xmm1
    mulsd xmm5, [rel const_1_6]
    movsd xmm6, xmm2
    mulsd xmm6, [rel const_5_6]
    subsd xmm6, xmm5
    movsd xmm5, xmm3
    mulsd xmm5, [rel const_1_3]
    addsd xmm6, xmm5
    movsd [rbp-24], xmm6        # P2

    # P3 = (1/3)*q[i] + (5/6)*q[i+1] - (1/6)*q[i+2]
    movsd xmm5, xmm2
    mulsd xmm5, [rel const_1_3]
    movsd xmm6, xmm3
    mulsd xmm6, [rel const_5_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm4
    mulsd xmm6, [rel const_1_6]
    subsd xmm5, xmm6
    movsd [rbp-32], xmm5        # P3

    # Compute M stencils
    # M1 = -(1/6)*q[i-2] + (5/6)*q[i-1] + (1/3)*q[i]
    movsd xmm5, xmm0
    mulsd xmm5, [rel const_1_6]
    movsd xmm6, xmm1
    mulsd xmm6, [rel const_5_6]
    subsd xmm6, xmm5
    movsd xmm5, xmm2
    mulsd xmm5, [rel const_1_3]
    addsd xmm6, xmm5
    movsd [rbp-40], xmm6        # M1

    # M2 = (1/3)*q[i-1] + (5/6)*q[i] - (1/6)*q[i+1]
    movsd xmm5, xmm1
    mulsd xmm5, [rel const_1_3]
    movsd xmm6, xmm2
    mulsd xmm6, [rel const_5_6]
    addsd xmm5, xmm6
    movsd xmm6, xmm3
    mulsd xmm6, [rel const_1_6]
    subsd xmm5, xmm6
    movsd [rbp-48], xmm5        # M2

    # M3 = (11/6)*q[i] - (7/6)*q[i+1] + (1/3)*q[i+2]
    movsd xmm5, xmm2
    mulsd xmm5, [rel const_11_6]
    movsd xmm6, xmm3
    mulsd xmm6, [rel const_7_6]
    subsd xmm5, xmm6
    movsd xmm6, xmm4
    mulsd xmm6, [rel const_1_3]
    addsd xmm5, xmm6
    movsd [rbp-56], xmm5        # M3

    # Compute smoothness indicators
    # beta1 = 13/12*(q[i-2]-2*q[i-1]+q[i])^2 + 1/4*(q[i-2]-4*q[i-1]+3*q[i])^2
    movsd xmm5, xmm0
    movsd xmm6, xmm1
    mulsd xmm6, [rel const_2]
    subsd xmm5, xmm6
    addsd xmm5, xmm2
    mulsd xmm5, xmm5
    mulsd xmm5, [rel const_13_12]
    
    movsd xmm6, xmm0
    movsd xmm7, xmm1
    mulsd xmm7, [rel const_4]
    subsd xmm6, xmm7
    movsd xmm7, xmm2
    mulsd xmm7, [rel const_3]
    addsd xmm6, xmm7
    mulsd xmm6, xmm6
    mulsd xmm6, [rel const_1_4]
    addsd xmm5, xmm6
    movsd [rbp-64], xmm5        # beta1

    # beta2 = 13/12*(q[i-1]-2*q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2
    movsd xmm5, xmm1
    movsd xmm6, xmm2
    mulsd xmm6, [rel const_2]
    subsd xmm5, xmm6
    addsd xmm5, xmm3
    mulsd xmm5, xmm5
    mulsd xmm5, [rel const_13_12]
    
    movsd xmm6, xmm1
    subsd xmm6, xmm3
    mulsd xmm6, xmm6
    mulsd xmm6, [rel const_1_4]
    addsd xmm5, xmm6
    movsd [rbp-72], xmm5        # beta2

    # beta3 = 13/12*(q[i]-2*q[i+1]+q[i+2])^2 + 1/4*(3*q[i]-4*q[i+1]+q[i+2])^2
    movsd xmm5, xmm2
    movsd xmm6, xmm3
    mulsd xmm6, [rel const_2]
    subsd xmm5, xmm6
    addsd xmm5, xmm4
    mulsd xmm5, xmm5
    mulsd xmm5, [rel const_13_12]
    
    movsd xmm6, xmm2
    mulsd xmm6, [rel const_3]
    movsd xmm7, xmm3
    mulsd xmm7, [rel const_4]
    subsd xmm6, xmm7
    addsd xmm6, xmm4
    mulsd xmm6, xmm6
    mulsd xmm6, [rel const_1_4]
    addsd xmm5, xmm6
    movsd [rbp-80], xmm5        # beta3

    # tau5 = |beta1 - beta3|
    movsd xmm5, [rbp-64]
    subsd xmm5, [rbp-80]
    andpd xmm5, [rel sign_mask]
    movsd [rbp-88], xmm5        # tau5

    # Compute weights for right face
    movsd xmm6, [rel eps_val]
    movsd xmm5, [rbp-64]
    addsd xmm5, xmm6
    movsd xmm7, [rbp-88]
    divsd xmm7, xmm5
    addsd xmm7, [rel const_1]
    mulsd xmm7, [rel gamma_p1]
    movsd [rbp-96], xmm7        # alpha_p1

    movsd xmm5, [rbp-72]
    addsd xmm5, xmm6
    movsd xmm7, [rbp-88]
    divsd xmm7, xmm5
    addsd xmm7, [rel const_1]
    mulsd xmm7, [rel gamma_p2]
    movsd [rbp-104], xmm7       # alpha_p2

    movsd xmm5, [rbp-80]
    addsd xmm5, xmm6
    movsd xmm7, [rbp-88]
    divsd xmm7, xmm5
    addsd xmm7, [rel const_1]
    mulsd xmm7, [rel gamma_p3]
    movsd [rbp-112], xmm7       # alpha_p3

    # Normalize
    movsd xmm5, [rbp-96]
    addsd xmm5, [rbp-104]
    addsd xmm5, [rbp-112]
    
    movsd xmm7, [rbp-96]
    divsd xmm7, xmm5
    movsd [rbp-96], xmm7        # omega_p1

    movsd xmm7, [rbp-104]
    divsd xmm7, xmm5
    movsd [rbp-104], xmm7       # omega_p2

    movsd xmm7, [rbp-112]
    divsd xmm7, xmm5
    movsd [rbp-112], xmm7       # omega_p3

    # Compute weights for left face
    movsd xmm5, [rbp-64]
    addsd xmm5, xmm6
    movsd xmm7, [rbp-88]
    divsd xmm7, xmm5
    addsd xmm7, [rel const_1]
    mulsd xmm7, [rel gamma_m1]
    movsd [rbp-120], xmm7       # alpha_m1

    movsd xmm5, [rbp-72]
    addsd xmm5, xmm6
    movsd xmm7, [rbp-88]
    divsd xmm7, xmm5
    addsd xmm7, [rel const_1]
    mulsd xmm7, [rel gamma_m2]
    movsd [rbp-128], xmm7       # alpha_m2

    movsd xmm5, [rbp-80]
    addsd xmm5, xmm6
    movsd xmm7, [rbp-88]
    divsd xmm7, xmm5
    addsd xmx7, [rel const_1]
    mulsd xmm7, [rel gamma_m3]
    movsd [rbp-136], xmm7       # alpha_m3

    # Normalize
    movsd xmm5, [rbp-120]
    addsd xmm5, [rbp-128]
    addsd xmm5, [rbp-136]

    movsd xmm7, [rbp-120]
    divsd xmm7, xmm5
    movsd [rbp-120], xmm7       # omega_m1

    movsd xmm7, [rbp-128]
    divsd xmm7, xmm5
    movsd [rbp-128], xmm7       # omega_m2

    movsd xmm7, [rbp-136]
    divsd xmm7, xmx5
    movsd [rbp-136], xmm7       # omega_m3

    # u+ = flat*sum(omega_p*P) + (1-flat)*q[i]
    movsd xmm5, [rbp-16]
    mulsd xmm5, [rbp-96]
    movsd xmm6, [rbp-24]
    mulsd xmm6, [rbp-104]
    addsd xmm5, xmm6
    movsd xmm6, [rbp-32]
    mulsd xmm6, [rbp-112]
    addsd xmm5, xmm6
    mulsd xmm5, xmm15
    
    movsd xmm6, [rel const_1]
    subsd xmm6, xmm15
    mulsd xmm6, xmm2
    addsd xmm5, xmm6
    movsd [rbp-144], xmm5       # u+

    # u- = flat*sum(omega_m*M) + (1-flat)*q[i]
    movsd xmm5, [rbp-40]
    mulsd xmm5, [rbp-120]
    movsd xmm6, [rbp-48]
    mulsd xmm6, [rbp-128]
    addsd xmm5, xmm6
    movsd xmm6, [rbp-56]
    mulsd xmm6, [rbp-136]
    addsd xmm5, xmm6
    mulsd xmm5, xmm15
    
    movsd xmm6, [rel const_1]
    subsd xmm6, xmm15
    mulsd xmm6, xmm2
    addsd xmm5, xmm6
    movsd [rbp-152], xmm5       # u-

    # Monotonicity check: if (u+ - q[i])*(q[i] - u-) <= 0
    movsd xmm5, [rbp-144]
    subsd xmm5, xmm2
    movsd xmm6, xmm2
    subsd xmm6, [rbp-152]
    mulsd xmm5, xmm6
    
    xorpd xmm6, xmm6
    comisd xmm5, xmm6
    jg .no_fix
    movsd xmm5, xmm2
    movsd [rbp-144], xmm5
    movsd [rbp-152], xmm5
    
.no_fix:
    # Store qm and qp
    mov rax, r10
    imul rax, 7
    add rax, r11
    
    movsd xmm5, [rbp-152]
    movsd [r15 + 8*rax], xmm5   # qm[7*i+v] = u-
    
    movsd xmm5, [rbp-144]
    movsd [rbx + 8*rax], xmm5   # qp[7*i+v] = u+
    
    inc r11
    jmp .loop_vars

.next_cell_outer:
    inc r10
    jmp .loop_cells

.done_cells:
    # Apply density and pressure clamps
    xor r10, r10
.clamp_loop:
    cmp r10, r12
    jge .done
    
    movsd xmm0, [rbp-160]       # smalldens
    movsd xmm1, [rbp-168]       # smallpres
    
    # Clamp qm
    mov rax, r10
    imul rax, 7
    
    movsd xmm2, [r15 + 8*rax]
    maxsd xmm2, xmm0
    movsd [r15 + 8*rax], xmm2
    
    movsd xmm2, [r15 + 8*rax + 32]
    maxsd xmm2, xmm1
    movsd [r15 + 8*rax + 32], xmm2
    
    # Clamp qp
    movsd xmm2, [rbx + 8*rax]
    maxsd xmm2, xmm0
    movsd [rbx + 8*rax], xmm2
    
    movsd xmm2, [rbx + 8*rax + 32]
    maxsd xmm2, xmm1
    movsd [rbx + 8*rax + 32], xmm2
    
    inc r10
    jmp .clamp_loop

.done:
    add rsp, 152
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
