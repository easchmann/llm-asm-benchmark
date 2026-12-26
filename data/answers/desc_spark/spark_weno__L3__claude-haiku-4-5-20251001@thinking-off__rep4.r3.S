.text
.globl spark_weno

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $352, %rsp           # 256 + 96 for local vars, aligned to 16
    
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm (6th arg on stack in System V)
    # r8 = qp (7th arg on stack in System V)
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    movsd %xmm0, -8(%rbp)    # store smalldens
    movsd %xmm1, -16(%rbp)   # store smallpres
    mov %rcx, %r15           # r15 = qm
    mov %r8, %rbx            # rbx = qp
    
    xor %r10, %r10           # r10 = i (cell loop counter)
    
.cell_loop:
    cmp %r12, %r10
    jge .done
    
    xor %r11, %r11           # r11 = v (variable loop counter)
    
.var_loop:
    cmp $7, %r11
    jge .next_cell
    
    # Calculate base address for cell i-2 in q array
    # q layout: 7*(i+2)+v for cell i means cell i-2 is at 7*i
    mov %r10, %rax
    imul $56, %rax           # 7*8 bytes per cell
    add %r13, %rax           # rax = address of cell i-2, var 0
    
    # Load s0, s1, s2, s3, s4
    movsd (%rax, %r11, 8), %xmm2  # s0
    movsd 56(%rax, %r11, 8), %xmm3 # s1 (cell i-1)
    movsd 112(%rax, %r11, 8), %xmm4 # s2 (cell i)
    movsd 168(%rax, %r11, 8), %xmm5 # s3 (cell i+1)
    movsd 224(%rax, %r11, 8), %xmm6 # s4 (cell i+2)
    
    # Store stencil for later use
    movsd %xmm2, -24(%rbp)   # s0
    movsd %xmm3, -32(%rbp)   # s1
    movsd %xmm4, -40(%rbp)   # s2
    movsd %xmm5, -48(%rbp)   # s3
    movsd %xmm6, -56(%rbp)   # s4
    
    # Compute b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    movapd %xmm2, %xmm7
    mov $2, %rax
    cvtsi2sd %rax, %xmm0
    mulsd %xmm0, %xmm3       # 2*s1
    subsd %xmm3, %xmm7       # s0 - 2*s1
    addsd %xmm4, %xmm7       # s0 - 2*s1 + s2
    
    movapd %xmm7, %xmm1
    mulsd %xmm1, %xmm7       # (s0 - 2*s1 + s2)^2
    
    mov $0x403051EB851EB852, %rax  # 13/12
    movq %rax, %xmm0
    mulsd %xmm0, %xmm7
    
    # Second term: 1/4 (s0 - 4*s1 + 3*s2)^2
    movsd -24(%rbp), %xmm2   # s0
    movsd -32(%rbp), %xmm3   # s1
    movsd -40(%rbp), %xmm4   # s2
    
    movapd %xmm2, %xmm8
    mov $4, %rax
    cvtsi2sd %rax, %xmm0
    mulsd %xmm0, %xmm3       # 4*s1
    subsd %xmm3, %xmm8       # s0 - 4*s1
    mov $3, %rax
    cvtsi2sd %rax, %xmm0
    mulsd %xmm0, %xmm4       # 3*s2
    addsd %xmm4, %xmm8       # s0 - 4*s1 + 3*s2
    
    movapd %xmm8, %xmm1
    mulsd %xmm1, %xmm8       # (s0 - 4*s1 + 3*s2)^2
    
    mov $0x3FD0000000000000, %rax  # 0.25
    movq %rax, %xmm0
    mulsd %xmm0, %xmm8
    
    addsd %xmm8, %xmm7       # b1
    movsd %xmm7, -64(%rbp)
    
    # Compute b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd -32(%rbp), %xmm2   # s1
    movsd -40(%rbp), %xmm3   # s2
    movsd -48(%rbp), %xmm4   # s3
    
    movapd %xmm2, %xmm7
    mov $2, %rax
    cvtsi2sd %rax, %xmm0
    mulsd %xmm0, %xmm3       # 2*s2
    subsd %xmm3, %xmm7       # s1 - 2*s2
    addsd %xmm4, %xmm7       # s1 - 2*s2 + s3
    
    movapd %xmm7, %xmm1
    mulsd %xmm1, %xmm7       # (s1 - 2*s2 + s3)^2
    
    mov $0x403051EB851EB852, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm7
    
    # Second term: 1/4 (s1 - s3)^2
    movsd -32(%rbp), %xmm2   # s1
    movsd -48(%rbp), %xmm4   # s3
    
    movapd %xmm2, %xmm8
    subsd %xmm4, %xmm8       # s1 - s3
    
    movapd %xmm8, %xmm1
    mulsd %xmm1, %xmm8       # (s1 - s3)^2
    
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm8
    
    addsd %xmm8, %xmm7       # b2
    movsd %xmm7, -72(%rbp)
    
    # Compute b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    movsd -56(%rbp), %xmm4   # s4
    
    movapd %xmm2, %xmm7
    mov $2, %rax
    cvtsi2sd %rax, %xmm0
    mulsd %xmm0, %xmm3       # 2*s3
    subsd %xmm3, %xmm7       # s2 - 2*s3
    addsd %xmm4, %xmm7       # s2 - 2*s3 + s4
    
    movapd %xmm7, %xmm1
    mulsd %xmm1, %xmm7       # (s2 - 2*s3 + s4)^2
    
    mov $0x403051EB851EB852, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm7
    
    # Second term: 1/4 (3*s2 - 4*s3 + s4)^2
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    movsd -56(%rbp), %xmm4   # s4
    
    mov $3, %rax
    cvtsi2sd %rax, %xmm0
    movapd %xmm2, %xmm8
    mulsd %xmm0, %xmm8       # 3*s2
    mov $4, %rax
    cvtsi2sd %rax, %xmm0
    mulsd %xmm0, %xmm3       # 4*s3
    subsd %xmm3, %xmm8       # 3*s2 - 4*s3
    addsd %xmm4, %xmm8       # 3*s2 - 4*s3 + s4
    
    movapd %xmm8, %xmm1
    mulsd %xmm1, %xmm8       # (3*s2 - 4*s3 + s4)^2
    
    mov $0x3FD0000000000000, %rax
    movq %rax, %xmm0
    mulsd %xmm0, %xmm8
    
    addsd %xmm8, %xmm7       # b3
    movsd %xmm7, -80(%rbp)
    
    # Compute tau = |b1 - b3|
    movsd -64(%rbp), %xmm0   # b1
    movsd -80(%rbp), %xmm1   # b3
    subsd %xmm1, %xmm0       # b1 - b3
    
    # Absolute value
    mov $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm1
    andpd %xmm1, %xmm0
    
    movsd %xmm0, -88(%rbp)   # tau
    
    # Compute c_k = 1 + tau / (b_k + eps)
    mov $0x34B4A7E8FA7FE6C3, %rax  # 1e-36
    movq %rax, %xmm0
    mov $0x3FF0000000000000, %rax  # 1.0
    movq %rax, %xmm1
    
    # c1
    movsd -64(%rbp), %xmm2   # b1
    addsd %xmm0, %xmm2       # b1 + eps
    movsd -88(%rbp), %xmm3   # tau
    movapd %xmm3, %xmm7
    divsd %xmm2, %xmm7       # tau / (b1 + eps)
    addsd %xmm1, %xmm7       # c1 = 1 + tau/(b1+eps)
    movsd %xmm7, -96(%rbp)
    
    # c2
    movsd -72(%rbp), %xmm2   # b2
    addsd %xmm0, %xmm2       # b2 + eps
    movsd -88(%rbp), %xmm3   # tau
    movapd %xmm3, %xmm7
    divsd %xmm2, %xmm7
    addsd %xmm1, %xmm7       # c2
    movsd %xmm7, -104(%rbp)
    
    # c3
    movsd -80(%rbp), %xmm2   # b3
    addsd %xmm0, %xmm2       # b3 + eps
    movsd -88(%rbp), %xmm3   # tau
    movapd %xmm3, %xmm7
    divsd %xmm2, %xmm7
    addsd %xmm1, %xmm7       # c3
    movsd %xmm7, -112(%rbp)
    
    # Right face candidates
    movsd -24(%rbp), %xmm0   # s0
    movsd -32(%rbp), %xmm1   # s1
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    movsd -56(%rbp), %xmm4   # s4
    
    # p1 = (2*s0 - 7*s1 + 11*s2) / 6
    mov $2, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm0       # 2*s0
    mov $7, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm1       # 7*s1
    subsd %xmm1, %xmm0
    mov $11, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm2       # 11*s2
    addsd %xmm2, %xmm0
    mov $6, %rax
    cvtsi2sd %rax, %xmm5
    divsd %xmm5, %xmm0       # p1
    movsd %xmm0, -120(%rbp)
    
    # p2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd -32(%rbp), %xmm1   # s1
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    
    mov $0xBFF0000000000000, %rax  # -1.0
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1       # -s1
    mov $5, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm2       # 5*s2
    addsd %xmm2, %xmm1
    mov $2, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm3       # 2*s3
    addsd %xmm3, %xmm1
    mov $6, %rax
    cvtsi2sd %rax, %xmm5
    divsd %xmm5, %xmm1       # p2
    movsd %xmm1, -128(%rbp)
    
    # p3 = (2*s2 + 5*s3 - s4) / 6
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    movsd -56(%rbp), %xmm4   # s4
    
    mov $2, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm2       # 2*s2
    mov $5, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm3       # 5*s3
    addsd %xmm3, %xmm2
    subsd %xmm4, %xmm2       # 2*s2 + 5*s3 - s4
    mov $6, %rax
    cvtsi2sd %rax, %xmm5
    divsd %xmm5, %xmm2       # p3
    movsd %xmm2, -136(%rbp)
    
    # Left face candidates
    # q1 = (-s0 + 5*s1 + 2*s2) / 6
    movsd -24(%rbp), %xmm0   # s0
    movsd -32(%rbp), %xmm1   # s1
    movsd -40(%rbp), %xmm2   # s2
    
    mov $0xBFF0000000000000, %rax
    movq %rax, %xmm5
    mulsd %xmm5, %xmm0       # -s0
    mov $5, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm1       # 5*s1
    addsd %xmm1, %xmm0
    mov $2, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm2       # 2*s2
    addsd %xmm2, %xmm0
    mov $6, %rax
    cvtsi2sd %rax, %xmm5
    divsd %xmm5, %xmm0       # q1
    movsd %xmm0, -144(%rbp)
    
    # q2 = (2*s1 + 5*s2 - s3) / 6
    movsd -32(%rbp), %xmm1   # s1
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    
    mov $2, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm1       # 2*s1
    mov $5, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm2       # 5*s2
    addsd %xmm2, %xmm1
    subsd %xmm3, %xmm1       # 2*s1 + 5*s2 - s3
    mov $6, %rax
    cvtsi2sd %rax, %xmm5
    divsd %xmm5, %xmm1       # q2
    movsd %xmm1, -152(%rbp)
    
    # q3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd -40(%rbp), %xmm2   # s2
    movsd -48(%rbp), %xmm3   # s3
    movsd -56(%rbp), %xmm4   # s4
    
    mov $11, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm2       # 11*s2
    mov $7, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm3       # 7*s3
    subsd %xmm3, %xmm2
    mov $2, %rax
    cvtsi2sd %rax, %xmm5
    mulsd %xmm5, %xmm4       # 2*s4
    addsd %xmm4, %xmm2
    mov $6, %rax
    cvtsi2sd %rax, %xmm5
    divsd %xmm5, %xmm2       # q3
    movsd %xmm2, -160(%rbp)
    
    # Compute right face weights: 0.1*c1, 0.6*c2, 0.3*c3
    movsd -96(%rbp), %xmm0   # c1
    mov $0x3FB999999999999A, %rax  # 0.1
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0       # w1_unnorm
    
    movsd -104(%rbp), %xmm1  # c2
    mov $0x3FE3333333333333, %rax  # 0.6
    movq %rax, %xmm2
    mulsd %xmm2, %xmm1       # w2_unnorm
    
    movsd -112(%rbp), %xmm2  # c3
    mov $0x3FD3333333333333, %rax  # 0.3
    movq %rax, %xmm3
    mulsd %xmm3, %xmm2       # w3_unnorm
    
    # Sum weights
    movapd %xmm0, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7       # weight_sum
    
    # Normalize
    divsd %xmm7, %xmm0       # w1
    divsd %xmm7, %xmm1       # w2
    divsd %xmm7, %xmm2       # w3
    
    movsd %xmm0, -168(%rbp)  # w1_right
    movsd %xmm1, -176(%rbp)  # w2_right
    movsd %xmm2, -184(%rbp)  # w3_right
    
    # Compute left face weights: 0.3*c1, 0.6*c2, 0.1*c3
    movsd -96(%rbp), %xmm0   # c1
    mov $0x3FD3333333333333, %rax  # 0.3
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0       # w1_unnorm
    
    movsd -104(%rbp), %xmm1  # c2
    mov $0x3FE3333333333333, %rax  # 0.6
    movq %rax, %xmm2
    mulsd %xmm2, %xmm1       # w2_unnorm
    
    movsd -112(%rbp), %xmm2  # c3
    mov $0x3FB999999999999A, %rax  # 0.1
    movq %rax, %xmm3
    mulsd %xmm3, %xmm2       # w3_unnorm
    
    # Sum weights
    movapd %xmm0, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm2, %xmm7       # weight_sum
    
    # Normalize
    divsd %xmm7, %xmm0       # w1
    divsd %xmm7, %xmm1       # w2
    divsd %xmm7, %xmm2       # w3
    
    movsd %xmm0, -192(%rbp)  # w1_left
    movsd %xmm1, -200(%rbp)  # w2_left
    movsd %xmm2, -208(%rbp)  # w3_left
    
    # Right face value
    movsd -120(%rbp), %xmm0  # p1
    movsd -168(%rbp), %xmm1  # w1_right
    mulsd %xmm1, %xmm0
    
    movsd -128(%rbp), %xmm2  # p2
    movsd -176(%rbp), %xmm3  # w2_right
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd -136(%rbp), %xmm2  # p3
    movsd -184(%rbp), %xmm3  # w3_right
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0       # right_face_weno
    
    movsd %xmm0, -216(%rbp)
    
    # Left face value
    movsd -144(%rbp), %xmm0  # q1
    movsd -192(%rbp), %xmm1  # w1_left
    mulsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm2  # q2
    movsd -200(%rbp), %xmm3  # w2_left
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd -160(%rbp), %xmm2  # q3
    movsd -208(%rbp), %xmm3  # w3_left
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0       # left_face_weno
    
    movsd %xmm0, -224(%rbp)
    
    # Check monotonicity
    movsd -40(%rbp), %xmm2   # s2
    movsd -216(%rbp), %xmm0  # right_face_weno
    movsd -224(%rbp), %xmm1  # left_face_weno
    
    movapd %xmm0, %xmm3
    subsd %xmm2, %xmm3       # right - s2
    
    movapd %xmm2, %xmm4
    subsd %xmm1, %xmm4       # s2 - left
    
    mulsd %xmm4, %xmm3       # (right - s2) * (s2 - left)
    
    # If product <= 0, use s2 for both faces
    mov $0x0, %rax
    movq %rax, %xmm7
    comisd %xmm7, %xmm3
    jbe .use_s2_mono
    
    # Use WENO values with mixing
    movsd (%r14, %r10, 8), %xmm0 # flat[i]
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm5
    subsd %xmm0, %xmm5       # 1 - flat[i]
    
    movsd -216(%rbp), %xmm6  # right_face_weno
    mulsd %xmm0, %xmm6       # flat[i] * right_face_weno
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7       # (1-flat[i]) * s2
    addsd %xmm7, %xmm6       # mixed right
    
    movsd -224(%rbp), %xmm7  # left_face_weno
    mulsd %xmm0, %xmm7       # flat[i] * left_face_weno
    movapd %xmm2, %xmm8
    mulsd %xmm5, %xmm8       # (1-flat[i]) * s2
    addsd %xmm8, %xmm7       # mixed left
    
    jmp .store_face_values
    
.use_s2_mono:
    movapd %xmm2, %xmm6      # right = s2
    movapd %xmm2, %xmm7      # left = s2
    
.store_face_values:
    # Store qm[7*i + v] and qp[7*i + v]
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd %xmm7, (%r15, %rax, 8) # qm[7*i+v] = left
    movsd %xmm6, (%rbx, %rax, 8) # qp[7*i+v] = right
    
    inc %r11
    jmp .var_loop
    
.next_cell:
    # Apply density and pressure floors
    mov %r10, %rax
    imul $7, %rax
    
    # qm density (variable 0)
    movsd (%r15, %rax, 8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .qm_dens_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_dens_ok:
    
    # qp density (variable 0)
    movsd (%rbx, %rax, 8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .qp_dens_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_dens_ok:
    
    # qm pressure (variable 4)
    lea 32(%rax), %rcx       # offset to variable 4
    movsd (%r15, %rcx, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .qm_pres_ok
    movsd %xmm1, (%r15, %rcx, 8)
.qm_pres_ok:
    
    # qp pressure (variable 4)
    movsd (%rbx, %rcx, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .qp_pres_ok
    movsd %xmm1, (%rbx, %rcx, 8)
.qp_pres_ok:
    
    inc %r10
    jmp .cell_loop
    
.done:
    add $352, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
