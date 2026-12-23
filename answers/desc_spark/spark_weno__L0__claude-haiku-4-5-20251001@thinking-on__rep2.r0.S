.section .rodata
const_0_25:         .double 0.25
const_13_12:        .double 1.0833333333333333
const_neg_1_6:      .double -0.16666666666666666
const_2_6:          .double 0.33333333333333333
const_5_6:          .double 0.83333333333333333
const_neg_7_6:      .double -1.16666666666666667
const_11_6:         .double 1.83333333333333333
const_0_1:          .double 0.1
const_0_3:          .double 0.3
const_0_6:          .double 0.6
const_1_0:          .double 1.0
const_1e36:         .double 1e-36

.text
.globl spark_weno
spark_weno:
    # Arguments:
    # rdi = n, rsi = q, rdx = flat
    # xmm0 = smalldens, xmm1 = smallpres
    # r9 = qm, [rsp+8] = qp

    sub rsp, 128
    movsd [rsp], xmm0          # smalldens
    movsd [rsp+8], xmm1        # smallpres
    mov r10, [rsp+136]         # qp
    
    xor r11, r11               # i = 0
.cell_loop:
    cmp r11, rdi
    jge .done_cells
    
    movsd xmm15, [rdx + r11*8]  # xmm15 = f = flat[i]
    
    xor r12, r12               # v = 0
.var_loop:
    cmp r12, 7
    jge .var_done
    
    # Compute base address: rsi + (7*i + v)*8
    mov rax, r11
    imul rax, 7
    add rax, r12
    imul rax, 8
    add rax, rsi
    
    # Load s0-s4
    movsd xmm2, [rax]          # s0
    movsd xmm3, [rax+56]       # s1
    movsd xmm4, [rax+112]      # s2
    movsd xmm5, [rax+168]      # s3
    movsd xmm6, [rax+224]      # s4
    
    # Save s2 for later (monotonicity check)
    movsd [rsp+16], xmm4
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    addsd xmm7, xmm4           # xmm7 = t = s0-2*s1+s2
    
    movsd xmm8, xmm2
    subsd xmm8, xmm3
    subsd xmm8, xmm3
    subsd xmm8, xmm3
    subsd xmm8, xmm3
    movsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm9, xmm4
    addsd xmm8, xmm9           # xmm8 = u = s0-4*s1+3*s2
    
    movsd xmm9, xmm7
    mulsd xmm9, xmm7
    mulsd xmm9, [rip+const_13_12]
    movsd xmm10, xmm8
    mulsd xmm10, xmm8
    mulsd xmm10, [rip+const_0_25]
    addsd xmm9, xmm10
    movsd [rsp+24], xmm9       # b1
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd xmm7, xmm3
    subsd xmm7, xmm4
    subsd xmm7, xmm4
    addsd xmm7, xmm5           # xmm7 = t = s1-2*s2+s3
    
    movsd xmm8, xmm3
    subsd xmm8, xmm5           # xmm8 = u = s1-s3
    
    movsd xmm9, xmm7
    mulsd xmm9, xmm7
    mulsd xmm9, [rip+const_13_12]
    movsd xmm10, xmm8
    mulsd xmm10, xmm8
    mulsd xmm10, [rip+const_0_25]
    addsd xmm9, xmm10
    movsd [rsp+32], xmm9       # b2
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd xmm7, xmm4
    subsd xmm7, xmm5
    subsd xmm7, xmm5
    addsd xmm7, xmm6           # xmm7 = t = s2-2*s3+s4
    
    movsd xmm8, xmm4
    addsd xmm8, xmm4
    addsd xmm8, xmm4
    movsd xmm9, xmm5
    addsd xmm9, xmm5
    addsd xmm9, xmm5
    addsd xmm9, xmm5
    subsd xmm8, xmm9
    addsd xmm8, xmm6           # xmm8 = u = 3*s2-4*s3+s4
    
    movsd xmm9, xmm7
    mulsd xmm9, xmm7
    mulsd xmm9, [rip+const_13_12]
    movsd xmm10, xmm8
    mulsd xmm10, xmm8
    mulsd xmm10, [rip+const_0_25]
    addsd xmm9, xmm10
    movsd [rsp+40], xmm9       # b3
    
    # Compute tau = |b1 - b3|
    movsd xmm7, [rsp+24]       # b1
    movsd xmm8, [rsp+40]       # b3
    subsd xmm7, xmm8
    xorpd xmm9, xmm9
    comisd xmm7, xmm9
    jae .tau_positive
    xorpd xmm10, xmm10
    subsd xmm10, xmm7
    movsd xmm7, xmm10
.tau_positive:
    movsd [rsp+48], xmm7       # tau
    
    # Update b1, b2, b3 with weight formula: b = 1 + tau/(b + 1e-36)
    movsd xmm7, [rsp+24]
    addsd xmm7, [rip+const_1e36]
    movsd xmm8, [rsp+48]
    divsd xmm8, xmm7
    addsd xmm8, [rip+const_1_0]
    movsd [rsp+24], xmm8
    
    movsd xmm7, [rsp+32]
    addsd xmm7, [rip+const_1e36]
    movsd xmm8, [rsp+48]
    divsd xmm8, xmm7
    addsd xmm8, [rip+const_1_0]
    movsd [rsp+32], xmm8
    
    movsd xmm7, [rsp+40]
    addsd xmm7, [rip+const_1e36]
    movsd xmm8, [rsp+48]
    divsd xmm8, xmm7
    addsd xmm8, [rip+const_1_0]
    movsd [rsp+40], xmm8
    
    # Compute a1, a2, a3 for up and their sum
    movsd xmm7, [rsp+24]
    mulsd xmm7, [rip+const_0_1]
    movsd xmm8, [rsp+32]
    mulsd xmm8, [rip+const_0_6]
    movsd xmm9, [rsp+40]
    mulsd xmm9, [rip+const_0_3]
    movsd xmm10, xmm7
    addsd xmm10, xmm8
    addsd xmm10, xmm9
    movsd [rsp+56], xmm10      # sum for up
    
    # Compute inv = 1 / sum
    movsd xmm11, [rip+const_1_0]
    divsd xmm11, xmm10
    movsd [rsp+64], xmm11      # inv for up
    
    # Compute up stencil
    # a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
    movsd xmm10, xmm2
    mulsd xmm10, [rip+const_2_6]
    movsd xmm11, xmm3
    mulsd xmm11, [rip+const_neg_7_6]
    addsd xmm10, xmm11
    movsd xmm11, xmm4
    mulsd xmm11, [rip+const_11_6]
    addsd xmm10, xmm11
    mulsd xmm10, xmm7          # multiply by a1
    
    # a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
    movsd xmm11, xmm3
    mulsd xmm11, [rip+const_neg_1_6]
    movsd xmm12, xmm4
    mulsd xmm12, [rip+const_5_6]
    addsd xmm11, xmm12
    movsd xmm12, xmm5
    mulsd xmm12, [rip+const_2_6]
    addsd xmm11, xmm12
    mulsd xmm11, xmm8          # multiply by a2
    addsd xmm10, xmm11
    
    # a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd xmm11, xmm4
    mulsd xmm11, [rip+const_2_6]
    movsd xmm12, xmm5
    mulsd xmm12, [rip+const_5_6]
    addsd xmm11, xmm12
    movsd xmm12, xmm6
    mulsd xmm12, [rip+const_neg_1_6]
    addsd xmm11, xmm12
    mulsd xmm11, xmm9          # multiply by a3
    addsd xmm10, xmm11
    
    # Multiply by inv
    mulsd xmm10, [rsp+64]
    
    # Blend: up = f*up + (1-f)*s2
    movsd xmm11, xmm15        # f
    movsd xmm12, xmm10
    mulsd xmm12, xmm11
    movsd xmm13, [rip+const_1_0]
    subsd xmm13, xmm11
    mulsd xmm13, xmm4         # s2
    addsd xmm12, xmm13
    movsd [rsp+72], xmm12      # up
    
    # Compute a1, a2, a3 for um (different coefficients)
    movsd xmm7, [rsp+24]
    mulsd xmm7, [rip+const_0_3]
    movsd xmm8, [rsp+32]
    mulsd xmm8, [rip+const_0_6]
    movsd xmm9, [rsp+40]
    mulsd xmm9, [rip+const_0_1]
    movsd xmm10, xmm7
    addsd xmm10, xmm8
    addsd xmm10, xmm9
    
    # Compute inv for um = 1 / sum
    movsd xmm11, [rip+const_1_0]
    divsd xmm11, xmm10
    
    # Compute um stencil
    # a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2)
    movsd xmm10, xmm2
    mulsd xmm10, [rip+const_neg_1_6]
    movsd xmm12, xmm3
    mulsd xmm12, [rip+const_5_6]
    addsd xmm10, xmm12
    movsd xmm12, xmm4
    mulsd xmm12, [rip+const_2_6]
    addsd xmm10, xmm12
    mulsd xmm10, xmm7          # multiply by a1
    
    # a2 * (2/6*s1 + 5/6*s2 - 1/6*s3)
    movsd xmm12, xmm3
    mulsd xmm12, [rip+const_2_6]
    movsd xmm13, xmm4
    mulsd xmm13, [rip+const_5_6]
    addsd xmm12, xmm13
    movsd xmm13, xmm5
    mulsd xmm13, [rip+const_neg_1_6]
    addsd xmm12, xmm13
    mulsd xmm12, xmm8          # multiply by a2
    addsd xmm10, xmm12
    
    # a3 * (11/6*s2 - 7/6*s3 + 2/6*s4)
    movsd xmm12, xmm4
    mulsd xmm12, [rip+const_11_6]
    movsd xmm13, xmm5
    mulsd xmm13, [rip+const_neg_7_6]
    addsd xmm12, xmm13
    movsd xmm13, xmm6
    mulsd xmm13, [rip+const_2_6]
    addsd xmm12, xmm13
    mulsd xmm12, xmm9          # multiply by a3
    addsd xmm10, xmm12
    
    # Multiply by inv
    mulsd xmm10, xmm11
    
    # Blend: um = f*um + (1-f)*s2
    movsd xmm11, xmm15        # f
    movsd xmm12, xmm10
    mulsd xmm12, xmm11
    movsd xmm13, [rip+const_1_0]
    subsd xmm13, xmm11
    mulsd xmm13, xmm4         # s2
    addsd xmm12, xmm13
    movsd [rsp+80], xmm12      # um
    
    # Monotonicity constraint: if (up-s2)*(s2-um) <= 0 then up=s2, um=s2
    movsd xmm7, [rsp+72]       # up
    movsd xmm8, [rsp+16]       # s2
    movsd xmm9, [rsp+80]       # um
    
    subsd xmm7, xmm8
    movsd xmm10, xmm8
    subsd xmm10, xmm9
    mulsd xmm7, xmm10
    
    xorpd xmm11, xmm11
    comisd xmm7, xmm11
    ja .mono_ok
    
    # Apply constraint
    movsd [rsp+72], xmm8       # up = s2
    movsd [rsp+80], xmm8       # um = s2
    
.mono_ok:
    # Store qp[7*i+v] = up and qm[7*i+v] = um
    mov rax, r11
    imul rax, 7
    add rax, r12
    imul rax, 8
    
    movsd xmm10, [rsp+72]
    movsd [r10 + rax], xmm10
    movsd xmm10, [rsp+80]
    movsd [r9 + rax], xmm10
    
    inc r12
    jmp .var_loop
    
.var_done:
    # Enforce minimum density and pressure
    mov rax, r11
    imul rax, 7
    
    # qp[7*i + DENS]
    movsd xmm10, [r10 + rax]
    movsd xmm11, [rsp]
    comisd xmm10, xmm11
    jge .qp_dens_ok
    movsd [r10 + rax], xmm11
.qp_dens_ok:
    
    # qp[7*i + PRES]
    movsd xmm10, [r10 + rax + 32]
    movsd xmm11, [rsp+8]
    comisd xmm10, xmm11
    jge .qp_pres_ok
    movsd [r10 + rax + 32], xmm11
.qp_pres_ok:
    
    # qm[7*i + DENS]
    movsd xmm10, [r9 + rax]
    movsd xmm11, [rsp]
    comisd xmm10, xmm11
    jge .qm_dens_ok
    movsd [r9 + rax], xmm11
.qm_dens_ok:
    
    # qm[7*i + PRES]
    movsd xmm10, [r9 + rax + 32]
    movsd xmm11, [rsp+8]
    comisd xmm10, xmm11
    jge .qm_pres_ok
    movsd [r9 + rax + 32], xmm11
.qm_pres_ok:
    
    inc r11
    jmp .cell_loop
    
.done_cells:
    add rsp, 128
    ret
