.text
.globl spark_weno

spark_weno:
    # Arguments:
    # rdi = n
    # rsi = q (primitive state)
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # r9 = qm
    # [rsp+8] = qp
    
    push rbp
    mov rbp, rsp
    sub rsp, 256
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r8, [rbp+16]      # r8 = qp
    
    movsd [rbp-8], xmm0   # save smalldens
    movsd [rbp-16], xmm1  # save smallpres
    
    xor r12, r12          # i = 0 (cell counter)
    
.cell_loop:
    cmp r12, rdi
    jge .done_cells
    
    xor r13, r13          # v = 0 (variable counter)
    
.var_loop:
    cmp r13, 7
    jge .end_var_loop
    
    # Load s0, s1, s2, s3, s4 for variable v
    # s_j = q[7*(i+j-2+2)+v] = q[7*(i+j)+v]
    
    mov rax, r12
    imul rax, 7
    add rax, r13
    movsd xmm2, [rsi+rax*8]      # s0 = q[7*i+v]
    
    mov rax, r12
    add rax, 1
    imul rax, 7
    add rax, r13
    movsd xmm3, [rsi+rax*8]      # s1 = q[7*(i+1)+v]
    
    mov rax, r12
    add rax, 2
    imul rax, 7
    add rax, r13
    movsd xmm4, [rsi+rax*8]      # s2 = q[7*(i+2)+v]
    
    mov rax, r12
    add rax, 3
    imul rax, 7
    add rax, r13
    movsd xmm5, [rsi+rax*8]      # s3 = q[7*(i+3)+v]
    
    mov rax, r12
    add rax, 4
    imul rax, 7
    add rax, r13
    movsd xmm6, [rsi+rax*8]      # s4 = q[7*(i+4)+v]
    
    # Save s values
    movsd [rbp-32], xmm2         # s0
    movsd [rbp-40], xmm3         # s1
    movsd [rbp-48], xmm4         # s2
    movsd [rbp-56], xmm5         # s3
    movsd [rbp-64], xmm6         # s4
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd xmm7, xmm2
    addsd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    addsd xmm7, xmm4             # xmm7 = s0 - 2*s1 + s2
    
    movsd xmm10, xmm7
    mulsd xmm10, xmm10
    mulsd xmm10, [rel const_13_12]
    
    movsd xmm8, xmm2
    subsd xmm8, xmm3
    subsd xmm8, xmm3
    subsd xmm8, xmm3
    subsd xmm8, xmm3
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4             # xmm8 = s0 - 4*s1 + 3*s2
    
    movsd xmm9, xmm8
    mulsd xmm9, xmm9
    mulsd xmm9, [rel const_1_4]
    addsd xmm10, xmm9            # xmm10 = b1
    movsd [rbp-72], xmm10
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd xmm7, xmm3
    subsd xmm7, xmm4
    subsd xmm7, xmm4
    addsd xmm7, xmm5             # xmm7 = s1 - 2*s2 + s3
    
    movsd xmm10, xmm7
    mulsd xmm10, xmm10
    mulsd xmm10, [rel const_13_12]
    
    movsd xmm8, xmm3
    subsd xmm8, xmm5             # xmm8 = s1 - s3
    
    movsd xmm9, xmm8
    mulsd xmm9, xmm9
    mulsd xmm9, [rel const_1_4]
    addsd xmm10, xmm9            # xmm10 = b2
    movsd [rbp-80], xmm10
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd xmm7, xmm4
    subsd xmm7, xmm5
    subsd xmm7, xmm5
    addsd xmm7, xmm6             # xmm7 = s2 - 2*s3 + s4
    
    movsd xmm10, xmm7
    mulsd xmm10, xmm10
    mulsd xmm10, [rel const_13_12]
    
    movsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    subsd xmm8, xmm5
    subsd xmm8, xmm5
    subsd xmm8, xmm5
    subsd xmm8, xmm5
    addsd xmm8, xmm6             # xmm8 = 3*s2 - 4*s3 + s4
    
    movsd xmm9, xmm8
    mulsd xmm9, xmm9
    mulsd xmm9, [rel const_1_4]
    addsd xmm10, xmm9            # xmm10 = b3
    movsd [rbp-88], xmm10
    
    # Compute tau = |b1 - b3|
    movsd xmm10, [rbp-72]        # b1
    subsd xmm10, [rbp-88]        # b1 - b3
    andpd xmm10, [rel const_absmask]
    movsd [rbp-96], xmm10        # tau
    
    # Compute weights c_k = 1 + tau/(b_k + 1e-36)
    movsd xmm7, xmm10            # tau
    movsd xmm8, [rel const_eps]
    
    movsd xmm10, [rbp-72]        # b1
    addsd xmm10, xmm8
    movsd xmm11, xmm7
    divsd xmm11, xmm10
    addsd xmm11, [rel const_1]   # c1
    movsd [rbp-104], xmm11
    
    movsd xmm10, [rbp-80]        # b2
    addsd xmm10, xmm8
    movsd xmm11, xmm7
    divsd xmm11, xmm10
    addsd xmm11, [rel const_1]   # c2
    movsd [rbp-112], xmm11
    
    movsd xmm10, [rbp-88]        # b3
    addsd xmm10, xmm8
    movsd xmm11, xmm7
    divsd xmm11, xmm10
    addsd xmm11, [rel const_1]   # c3
    movsd [rbp-120], xmm11
    
    # Compute right face candidates
    # p1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd xmm2, [rbp-32]         # s0
    movsd xmm3, [rbp-40]         # s1
    movsd xmm4, [rbp-48]         # s2
    
    movsd xmm7, xmm2
    addsd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    divsd xmm7, [rel const_6]
    movsd [rbp-128], xmm7        # p1
    
    # p2 = (-s1 + 5*s2 + 2*s3)/6
    movsd xmm5, [rbp-56]         # s3
    movsd xmm8, xmm3
    negsd xmm8
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm5
    addsd xmm8, xmm5
    divsd xmm8, [rel const_6]
    movsd [rbp-136], xmm8        # p2
    
    # p3 = (2*s2 + 5*s3 - s4)/6
    movsd xmm6, [rbp-64]         # s4
    movsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm5
    addsd xmm9, xmm5
    addsd xmm9, xmm5
    addsd xmm9, xmm5
    addsd xmm9, xmm5
    subsd xmm9, xmm6
    divsd xmm9, [rel const_6]
    movsd [rbp-144], xmm9        # p3
    
    # Weighted sum for right face with weights 0.1*c1, 0.6*c2, 0.3*c3
    movsd xmm11, [rbp-104]       # c1
    mulsd xmm11, [rel const_0_1]
    movsd xmm12, [rbp-112]       # c2
    mulsd xmm12, [rel const_0_6]
    movsd xmm13, [rbp-120]       # c3
    mulsd xmm13, [rel const_0_3]
    
    movsd xmm14, xmm11
    addsd xmm14, xmm12
    addsd xmm14, xmm13           # sum of weights
    
    movsd xmm7, [rbp-128]        # p1
    mulsd xmm7, xmm11
    movsd xmm8, [rbp-136]        # p2
    mulsd xmm8, xmm12
    addsd xmm7, xmm8
    movsd xmm9, [rbp-144]        # p3
    mulsd xmm9, xmm13
    addsd xmm7, xmm9
    divsd xmm7, xmm14            # qp_raw
    movsd [rbp-152], xmm7
    
    # Compute left face candidates
    # q1 = (-s0 + 5*s1 + 2*s2)/6
    movsd xmm2, [rbp-32]         # s0
    movsd xmm3, [rbp-40]         # s1
    movsd xmm4, [rbp-48]         # s2
    
    movsd xmm7, xmm2
    negsd xmm7
    addsd xmm7, xmm3
    addsd xmm7, xmm3
    addsd xmm7, xmm3
    addsd xmm7, xmm3
    addsd xmm7, xmm3
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    divsd xmm7, [rel const_6]
    movsd [rbp-160], xmm7        # q1
    
    # q2 = (2*s1 + 5*s2 - s3)/6
    movsd xmm5, [rbp-56]         # s3
    movsd xmm8, xmm3
    addsd xmm8, xmm3
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    subsd xmm8, xmm5
    divsd xmm8, [rel const_6]
    movsd [rbp-168], xmm8        # q2
    
    # q3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd xmm6, [rbp-64]         # s4
    movsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    subsd xmm9, xmm5
    subsd xmm9, xmm5
    subsd xmm9, xmm5
    subsd xmm9, xmm5
    subsd xmm9, xmm5
    subsd xmm9, xmm5
    subsd xmm9, xmm5
    addsd xmm9, xmm6
    addsd xmm9, xmm6
    divsd xmm9, [rel const_6]
    movsd [rbp-176], xmm9        # q3
    
    # Weighted sum for left face with weights 0.3*c1, 0.6*c2, 0.1*c3
    movsd xmm11, [rbp-104]       # c1
    mulsd xmm11, [rel const_0_3]
    movsd xmm12, [rbp-112]       # c2
    mulsd xmm12, [rel const_0_6]
    movsd xmm13, [rbp-120]       # c3
    mulsd xmm13, [rel const_0_1]
    
    movsd xmm14, xmm11
    addsd xmm14, xmm12
    addsd xmm14, xmm13           # sum of weights
    
    movsd xmm7, [rbp-160]        # q1
    mulsd xmm7, xmm11
    movsd xmm8, [rbp-168]        # q2
    mulsd xmm8, xmm12
    addsd xmm7, xmm8
    movsd xmm9, [rbp-176]        # q3
    mulsd xmm9, xmm13
    addsd xmm7, xmm9
    divsd xmm7, xmm14            # qm_raw
    movsd [rbp-184], xmm7
    
    # Mix with flat[i]
    mov rax, r12
    movsd xmm10, [rdx+rax*8]     # flat[i]
    
    movsd xmm7, [rbp-152]        # qp_raw
    mulsd xmm7, xmm10
    movsd xmm4, [rbp-48]         # s2
    movsd xmm8, [rel const_1]
    subsd xmm8, xmm10
    mulsd xmm4, xmm8
    addsd xmm7, xmm4             # qp_mixed
    movsd [rbp-192], xmm7
    
    movsd xmm7, [rbp-184]        # qm_raw
    mulsd xmm7, xmm10
    movsd xmm4, [rbp-48]         # s2
    movsd xmm8, [rel const_1]
    subsd xmm8, xmm10
    mulsd xmm4, xmm8
    addsd xmm7, xmm4             # qm_mixed
    movsd [rbp-200], xmm7
    
    # Store to qm and qp
    mov rax, r12
    imul rax, 7
    add rax, r13
    
    mov r10, [rbp-56]            # qp from stack
    movsd xmm7, [rbp-200]
    movsd [r9+rax*8], xmm7       # qm[7*i+v]
    movsd xmm7, [rbp-192]
    movsd [r10+rax*8], xmm7      # qp[7*i+v]
    
    inc r13
    jmp .var_loop
    
.end_var_loop:
    # Monotonicity check and minimum enforcement for cell i
    xor r13, r13                 # v = 0
    
.mono_loop:
    cmp r13, 7
    jge .enforce_limits
    
    mov rax, r12
    imul rax, 7
    add rax, r13
    
    mov r10, [rbp-56]            # qp
    movsd xmm3, [r9+rax*8]       # qm[7*i+v]
    movsd xmm4, [r10+rax*8]      # qp[7*i+v]
    
    mov rax, r12
    add rax, 2
    imul rax, 7
    add rax, r13
    movsd xmm2, [rsi+rax*8]      # s2 = cell value
    
    # Check (qp - s2) * (s2 - qm) <= 0
    movsd xmm5, xmm4
    subsd xmm5, xmm2             # qp - s2
    movsd xmm6, xmm2
    subsd xmm6, xmm3             # s2 - qm
    mulsd xmm5, xmm6             # product
    
    xorpd xmm7, xmm7
    cmpsd xmm5, xmm7, 2          # check if <= 0 (less than or equal)
    
    # If true, set both to s2
    mov rax, r12
    imul rax, 7
    add rax, r13
    mov r10, [rbp-56]
    
    # Conditionally move (using the comparison result)
    movapd xmm8, xmm2
    movapd xmm8, xmm3            # default qm
    blendvpd xmm8, xmm2, xmm7    # blend if condition
    movsd [r9+rax*8], xmm8
    
    movapd xmm9, xmm2
    movapd xmm9, xmm4            # default qp
    blendvpd xmm9, xmm2, xmm7
    movsd [r10+rax*8], xmm9
    
    inc r13
    jmp .mono_loop
    
.enforce_limits:
    # Enforce minimum density and pressure
    xor r13, r13
    
.limit_loop:
    cmp r13, 7
    jge .next_cell_end
    
    mov rax, r12
    imul rax, 7
    
    mov r10, [rbp-56]
    
    # For qm
    cmp r13, 0
    jne .qm_check_pressure
    
    # Density (variable 0)
    movsd xmm0, [r9+rax*8]
    movsd xmm1, [rbp-8]
    maxsd xmm0, xmm1
    movsd [r9+rax*8], xmm0
    
    movsd xmm0, [r10+rax*8]
    movsd xmm1, [rbp-8]
    maxsd xmm0, xmm1
    movsd [r10+rax*8], xmm0
    
    jmp .limit_loop
    
.qm_check_pressure:
    cmp r13, 4
    jne .limit_loop
    
    # Pressure (variable 4)
    movsd xmm0, [r9+rax*8]
    movsd xmm1, [rbp-16]
    maxsd xmm0, xmm1
    movsd [r9+rax*8], xmm0
    
    movsd xmm0, [r10+rax*8]
    movsd xmm1, [rbp-16]
    maxsd xmm0, xmm1
    movsd [r10+rax*8], xmm0
    
    jmp .limit_loop
    
.next_cell_end:
    inc r12
    jmp .cell_loop
    
.done_cells:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    mov rsp, rbp
    pop rbp
    ret

.section .rodata
.align 8
const_1:         .double 1.0
const_6:         .double 6.0
const_0_1:       .double 0.1
const_0_3:       .double 0.3
const_0_6:       .double 0.6
const_13_12:     .double 1.083333333333333
const_1_4:       .double 0.25
const_eps:       .double 1e-36
const_absmask:   .quad 0x7fffffffffffffff
