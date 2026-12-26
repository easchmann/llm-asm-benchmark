.intel_syntax noprefix
.globl spark_weno

# rdi = n
# rsi = q
# rdx = flat
# xmm0 = smalldens (doubles are passed in xmm registers)
# xmm1 = smallpres
# rcx = qm
# r8 = qp

# Stack layout for locals:
# We need temp space for various computations

spark_weno:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 128  # Local storage space
    
    # Save arguments
    mov r12, rdi           # n
    mov r13, rsi           # q
    mov r14, rdx           # flat
    movsd [rsp], xmm0      # smalldens
    movsd [rsp+8], xmm1    # smallpres
    mov r15, rcx           # qm
    mov rbx, r8            # qp
    
    # Process each cell i from 0 to n-1
    xor r10, r10           # i = 0
    
.cell_loop:
    cmp r10, r12
    jge .done
    
    # For each of 7 variables
    xor r11, r11           # variable index v = 0
    
.var_loop:
    cmp r11, 7
    jge .next_cell
    
    # Get values s0, s1, s2, s3, s4 for variable v in cells i-2, i-1, i, i+1, i+2
    # Cell indices: i-2=-2+i, i-1=-1+i, i=i, i+1=1+i, i+2=2+i
    # In q array: cell index j corresponds to q[7*(j+2)+v]
    
    mov rax, r10
    sub rax, 2             # i-2
    add rax, 2             # j+2 for cell i-2
    imul rax, 7
    add rax, r11           # add v
    movsd xmm2, [r13 + rax*8]  # s0
    
    mov rax, r10
    sub rax, 1             # i-1
    add rax, 2             # j+2
    imul rax, 7
    add rax, r11
    movsd xmm3, [r13 + rax*8]  # s1
    
    mov rax, r10           # i
    add rax, 2             # j+2
    imul rax, 7
    add rax, r11
    movsd xmm4, [r13 + rax*8]  # s2
    
    mov rax, r10
    add rax, 1             # i+1
    add rax, 2             # j+2
    imul rax, 7
    add rax, r11
    movsd xmm5, [r13 + rax*8]  # s3
    
    mov rax, r10
    add rax, 2             # i+2
    add rax, 2             # j+2
    imul rax, 7
    add rax, r11
    movsd xmm6, [r13 + rax*8]  # s4
    
    # Compute smoothness measures b1, b2, b3
    # b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    
    movsd xmm7, xmm2       # s0
    movsd xmm8, xmm3
    addsd xmm8, xmm3       # 2*s1
    subsd xmm7, xmm8
    addsd xmm7, xmm4       # s0 - 2*s1 + s2
    movsd xmm9, xmm7
    mulsd xmm9, xmm9       # (s0 - 2*s1 + s2)^2
    movsd xmm10, [rip + .c13_12]
    mulsd xmm9, xmm10      # 13/12 * ...
    
    movsd xmm7, xmm2       # s0
    movsd xmm8, xmm3
    mulsd xmm8, [rip + .c4]  # 4*s1
    subsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [rip + .c3]  # 3*s2
    addsd xmm7, xmm8       # s0 - 4*s1 + 3*s2
    mulsd xmm7, xmm7       # ^2
    movsd xmm8, [rip + .c0_25]
    mulsd xmm7, xmm8       # 1/4 * ...
    addsd xmm9, xmm7       # b1
    movsd [rsp + 16], xmm9
    
    # b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd xmm7, xmm3       # s1
    movsd xmm8, xmm4
    addsd xmm8, xmm8       # 2*s2
    subsd xmm7, xmm8
    addsd xmm7, xmm5       # s1 - 2*s2 + s3
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    movsd xmm10, [rip + .c13_12]
    mulsd xmm9, xmm10
    
    movsd xmm7, xmm3       # s1
    subsd xmm7, xmm5       # s1 - s3
    mulsd xmm7, xmm7
    movsd xmm8, [rip + .c0_25]
    mulsd xmm7, xmm8
    addsd xmm9, xmm7       # b2
    movsd [rsp + 24], xmm9
    
    # b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd xmm7, xmm4       # s2
    movsd xmm8, xmm5
    addsd xmm8, xmm8       # 2*s3
    subsd xmm7, xmm8
    addsd xmm7, xmm6       # s2 - 2*s3 + s4
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    movsd xmm10, [rip + .c13_12]
    mulsd xmm9, xmm10
    
    movsd xmm7, xmm4
    mulsd xmm7, [rip + .c3]  # 3*s2
    movsd xmm8, xmm5
    mulsd xmm8, [rip + .c4]  # 4*s3
    subsd xmm7, xmm8
    addsd xmm7, xmm6       # 3*s2 - 4*s3 + s4
    mulsd xmm7, xmm7
    movsd xmm8, [rip + .c0_25]
    mulsd xmm7, xmm8
    addsd xmm9, xmm7       # b3
    movsd [rsp + 32], xmm9
    
    # Compute tau = |b1 - b3|
    movsd xmm7, [rsp + 16]  # b1
    movsd xmm8, [rsp + 32]  # b3
    subsd xmm7, xmm8
    movsd xmm10, [rip + .c_neg1]
    xorpd xmm9, xmm9
    cmpnltsd xmm9, xmm7    # if negative, set to all 1s
    andpd xmm7, xmm9
    andnpd xmm9, xmm10
    orpd xmm7, xmm9        # absolute value
    movsd [rsp + 40], xmm7 # tau
    
    # Compute c_k = 1 + tau / (b_k + eps)
    movsd xmm9, [rip + .eps]  # 1e-36
    
    movsd xmm7, [rsp + 16]  # b1
    addsd xmm7, xmm9
    movsd xmm8, [rsp + 40]  # tau
    divsd xmm8, xmm7
    movsd xmm10, [rip + .c1]
    addsd xmm8, xmm10      # 1 + tau/b1
    movsd [rsp + 48], xmm8  # c1
    
    movsd xmm7, [rsp + 24]  # b2
    addsd xmm7, xmm9
    movsd xmm8, [rsp + 40]  # tau
    divsd xmm8, xmm7
    addsd xmm8, [rip + .c1]  # 1 + tau/b2
    movsd [rsp + 56], xmm8  # c2
    
    movsd xmm7, [rsp + 32]  # b3
    addsd xmm7, xmm9
    movsd xmm8, [rsp + 40]  # tau
    divsd xmm8, xmm7
    addsd xmm8, [rip + .c1]  # 1 + tau/b3
    movsd [rsp + 64], xmm8  # c3
    
    # Compute right-face candidates
    # cr1 = (2 s0 - 7 s1 + 11 s2)/6
    movsd xmm7, xmm2
    mulsd xmm7, [rip + .c2]
    movsd xmm8, xmm3
    mulsd xmm8, [rip + .c7]
    subsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [rip + .c11]
    addsd xmm7, xmm8
    movsd xmm8, [rip + .c1_6]
    mulsd xmm7, xmm8
    movsd [rsp + 72], xmm7  # cr1
    
    # cr2 = (-s1 + 5 s2 + 2 s3)/6
    movsd xmm7, xmm3
    movsd xmm8, [rip + .c_neg1]
    mulsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [rip + .c5]
    addsd xmm7, xmm8
    movsd xmm8, xmm5
    mulsd xmm8, [rip + .c2]
    addsd xmm7, xmm8
    mulsd xmm7, [rip + .c1_6]
    movsd [rsp + 80], xmm7  # cr2
    
    # cr3 = (2 s2 + 5 s3 - s4)/6
    movsd xmm7, xmm4
    mulsd xmm7, [rip + .c2]
    movsd xmm8, xmm5
    mulsd xmm8, [rip + .c5]
    addsd xmm7, xmm8
    movsd xmm8, xmm6
    movsd xmm9, [rip + .c_neg1]
    mulsd xmm8, xmm9
    addsd xmm7, xmm8
    mulsd xmm7, [rip + .c1_6]
    movsd [rsp + 88], xmm7  # cr3
    
    # Compute left-face candidates
    # cl1 = (-s0 + 5 s1 + 2 s2)/6
    movsd xmm7, xmm2
    movsd xmm8, [rip + .c_neg1]
    mulsd xmm7, xmm8
    movsd xmm8, xmm3
    mulsd xmm8, [rip + .c5]
    addsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [rip + .c2]
    addsd xmm7, xmm8
    mulsd xmm7, [rip + .c1_6]
    movsd [rsp + 96], xmm7  # cl1
    
    # cl2 = (2 s1 + 5 s2 - s3)/6
    movsd xmm7, xmm3
    mulsd xmm7, [rip + .c2]
    movsd xmm8, xmm4
    mulsd xmm8, [rip + .c5]
    addsd xmm7, xmm8
    movsd xmm8, xmm5
    movsd xmm9, [rip + .c_neg1]
    mulsd xmm8, xmm9
    addsd xmm7, xmm8
    mulsd xmm7, [rip + .c1_6]
    movsd [rsp + 104], xmm7  # cl2
    
    # cl3 = (11 s2 - 7 s3 + 2 s4)/6
    movsd xmm7, xmm4
    mulsd xmm7, [rip + .c11]
    movsd xmm8, xmm5
    mulsd xmm8, [rip + .c7]
    subsd xmm7, xmm8
    movsd xmm8, xmm6
    mulsd xmm8, [rip + .c2]
    addsd xmm7, xmm8
    mulsd xmm7, [rip + .c1_6]
    movsd [rsp + 112], xmm7  # cl3
    
    # Compute weighted averages for right face
    movsd xmm7, [rsp + 48]  # c1
    mulsd xmm7, [rip + .w_r1]  # 0.1
    movsd xmm8, [rsp + 56]  # c2
    mulsd xmm8, [rip + .w_r2]  # 0.6
    addsd xmm7, xmm8
    movsd xmm8, [rsp + 64]  # c3
    mulsd xmm8, [rip + .w_r3]  # 0.3
    addsd xmm7, xmm8
    movsd [rsp + 120], xmm7  # sum of weights
    
    movsd xmm7, [rsp + 72]  # cr1
    movsd xmm8, [rsp + 48]  # c1
    mulsd xmm7, xmm8
    mulsd xmm7, [rip + .w_r1]
    movsd xmm8, [rsp + 80]  # cr2
    movsd xmm9, [rsp + 56]  # c2
    mulsd xmm8, xmm9
    mulsd xmm8, [rip + .w_r2]
    addsd xmm7, xmm8
    movsd xmm8, [rsp + 88]  # cr3
    movsd xmm9, [rsp + 64]  # c3
    mulsd xmm8, xmm9
    mulsd xmm8, [rip + .w_r3]
    addsd xmm7, xmm8
    divsd xmm7, [rsp + 120]  # right face value
    movsd xmm10, xmm7
    
    # Compute weighted averages for left face
    movsd xmm7, [rsp + 96]  # cl1
    movsd xmm8, [rsp + 48]  # c1
    mulsd xmm7, xmm8
    mulsd xmm7, [rip + .w_l1]  # 0.3
    movsd xmm8, [rsp + 104]  # cl2
    movsd xmm9, [rsp + 56]  # c2
    mulsd xmm8, xmm9
    mulsd xmm8, [rip + .w_l2]  # 0.6
    addsd xmm7, xmm8
    movsd xmm8, [rsp + 112]  # cl3
    movsd xmm9, [rsp + 64]  # c3
    mulsd xmm8, xmm9
    mulsd xmm8, [rip + .w_l3]  # 0.1
    addsd xmm7, xmm8
    divsd xmm7, [rsp + 120]  # left face value
    movsd xmm11, xmm7
    
    # Mix with flat parameter
    movsd xmm7, [r14 + r10*8]  # flat[i]
    movsd xmm8, [rip + .c1]
    subsd xmm8, xmm7        # 1 - flat[i]
    
    # right = flat[i] * right + (1 - flat[i]) * s2
    movsd xmm9, xmm10
    mulsd xmm9, xmm7
    movsd xmm12, xmm4
    mulsd xmm12, xmm8
    addsd xmm9, xmm12       # right mixed
    
    # left = flat[i] * left + (1 - flat[i]) * s2
    movsd xmm13, xmm11
    mulsd xmm13, xmm7
    movsd xmm12, xmm4
    mulsd xmm12, xmm8
    addsd xmm13, xmm12      # left mixed
    
    # Check monotonicity: if (right - s2) * (s2 - left) <= 0, use s2 for both
    movsd xmm7, xmm9       # right
    subsd xmm7, xmm4       # right - s2
    movsd xmm8, xmm4       # s2
    subsd xmm8, xmm13      # s2 - left
    mulsd xmm7, xmm8       # (right - s2) * (s2 - left)
    
    xorpd xmm14, xmm14
    cmpltsd xmm14, xmm7    # if > 0
    movsd xmm12, xmm4
    blendvpd xmm9, xmm12   # if not > 0, use s2 for right
    blendvpd xmm13, xmm12  # if not > 0, use s2 for left
    
    # Store left and right face values
    mov rax, r10
    imul rax, 7
    add rax, r11
    movsd [r15 + rax*8], xmm13  # qm[7*i+v] = left
    movsd [rbx + rax*8], xmm9   # qp[7*i+v] = right
    
    inc r11
    jmp .var_loop
    
.next_cell:
    # Apply density and pressure floors
    mov rax, r10
    imul rax, 7
    
    # Check and fix density in qm
    movsd xmm7, [r15 + rax*8]
    movsd xmm8, [rsp]       # smalldens
    cmpltsd xmm7, xmm8
    blendvpd xmm7, xmm8
    movsd [r15 + rax*8], xmm7
    
    # Check and fix density in qp
    movsd xmm7, [rbx + rax*8]
    movsd xmm8, [rsp]       # smalldens
    cmpltsd xmm7, xmm8
    blendvpd xmm7, xmm8
    movsd [rbx + rax*8], xmm7
    
    # Check and fix pressure in qm (variable 4)
    movsd xmm7, [r15 + rax*8 + 32]
    movsd xmm8, [rsp + 8]   # smallpres
    cmpltsd xmm7, xmm8
    blendvpd xmm7, xmm8
    movsd [r15 + rax*8 + 32], xmm7
    
    # Check and fix pressure in qp (variable 4)
    movsd xmm7, [rbx + rax*8 + 32]
    movsd xmm8, [rsp + 8]   # smallpres
    cmpltsd xmm7, xmm8
    blendvpd xmm7, xmm8
    movsd [rbx + rax*8 + 32], xmm7
    
    inc r10
    jmp .cell_loop
    
.done:
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.c_neg1:  .double -1.0
.c1:      .double 1.0
.c2:      .double 2.0
.c3:      .double 3.0
.c4:      .double 4.0
.c5:      .double 5.0
.c7:      .double 7.0
.c11:     .double 11.0
.c0_25:   .double 0.25
.c13_12:  .double 1.08333333333333333
.c1_6:    .double 0.16666666666666667
.eps:     .double 1e-36
.w_r1:    .double 0.1
.w_r2:    .double 0.6
.w_r3:    .double 0.3
.w_l1:    .double 0.3
.w_l2:    .double 0.6
.w_l3:    .double 0.1
