.section .rodata
.align 8

const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_6: .double 6.0
const_7: .double 7.0
const_11: .double 11.0
const_13_12: .double 1.08333333333333333
const_0_25: .double 0.25
const_1_6: .double 0.16666666666666667
const_1e_neg_36: .double 1e-36
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1: .double 1.0
const_0: .double 0.0

.globl spark_weno
.text

spark_weno:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 160
    
    mov r12, rdi          # r12 = n
    mov r13, rsi          # r13 = q pointer
    mov r14, rdx          # r14 = flat pointer
    movsd [rsp + 0], xmm0 # smalldens
    movsd [rsp + 8], xmm1 # smallpres
    mov r15, rcx          # r15 = qm pointer
    mov rbx, r8           # rbx = qp pointer
    
    xor r9, r9            # r9 = i (cell index)
    
.L_i_loop:
    cmp r9, r12
    jge .L_i_loop_end
    
    # Get flat[i]
    movsd xmm15, [r14 + r9*8]
    
    xor r10, r10          # r10 = v (variable index)
    
.L_v_loop:
    cmp r10, 7
    jge .L_v_loop_end
    
    # Load stencil values: s0, s1, s2, s3, s4
    mov rax, r9
    imul rax, 56          # offset = i * 7 * 8
    add rax, r10
    shl rax, 3            # multiply index by 8 (for doubles)
    
    movsd xmm2, [r13 + rax]              # s0 = q[7*i + v]
    movsd xmm3, [r13 + rax + 56]         # s1 = q[7*(i+1) + v]
    movsd xmm4, [r13 + rax + 112]        # s2 = q[7*(i+2) + v]
    movsd xmm5, [r13 + rax + 168]        # s3 = q[7*(i+3) + v]
    movsd xmm6, [r13 + rax + 224]        # s4 = q[7*(i+4) + v]
    
    # Compute smoothness measure b1
    movapd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    addsd xmm7, xmm4     # s0 - 2*s1 + s2
    movapd xmm8, xmm7
    mulsd xmm8, xmm7     # (s0 - 2*s1 + s2)^2
    mulsd xmm8, [rel const_13_12]
    
    movapd xmm7, xmm2
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    subsd xmm7, xmm3
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4     # s0 - 4*s1 + 3*s2
    movapd xmm9, xmm7
    mulsd xmm9, xmm7     # (s0 - 4*s1 + 3*s2)^2
    mulsd xmm9, [rel const_0_25]
    
    addsd xmm8, xmm9     # b1
    movsd [rsp + 16], xmm8
    
    # Compute smoothness measure b2
    movapd xmm7, xmm3
    subsd xmm7, xmm4
    subsd xmm7, xmm4
    addsd xmm7, xmm5     # s1 - 2*s2 + s3
    movapd xmm8, xmm7
    mulsd xmm8, xmm7     # (s1 - 2*s2 + s3)^2
    mulsd xmm8, [rel const_13_12]
    
    movapd xmm7, xmm3
    subsd xmm7, xmm5     # s1 - s3
    movapd xmm9, xmm7
    mulsd xmm9, xmm7     # (s1 - s3)^2
    mulsd xmm9, [rel const_0_25]
    
    addsd xmm8, xmm9     # b2
    movsd [rsp + 24], xmm8
    
    # Compute smoothness measure b3
    movapd xmm7, xmm4
    subsd xmm7, xmm5
    subsd xmm7, xmm5
    addsd xmm7, xmm6     # s2 - 2*s3 + s4
    movapd xmm8, xmm7
    mulsd xmm8, xmm7     # (s2 - 2*s3 + s4)^2
    mulsd xmm8, [rel const_13_12]
    
    movapd xmm7, xmm4
    addsd xmm7, xmm4
    addsd xmm7, xmm4
    subsd xmm7, xmm5
    subsd xmm7, xmm5
    subsd xmm7, xmm5
    subsd xmm7, xmm5
    addsd xmm7, xmm6     # 3*s2 - 4*s3 + s4
    movapd xmm9, xmm7
    mulsd xmm9, xmm7     # (3*s2 - 4*s3 + s4)^2
    mulsd xmm9, [rel const_0_25]
    
    addsd xmm8, xmm9     # b3
    movsd [rsp + 32], xmm8
    
    # Compute tau = |b1 - b3|
    movsd xmm7, [rsp + 16]
    movsd xmm8, [rsp + 32]
    subsd xmm7, xmm8
    xorpd xmm8, xmm8
    comisd xmm7, xmm8
    jae .L_tau_positive
    negsd xmm7
.L_tau_positive:
    movsd [rsp + 40], xmm7
    
    # Compute weights c1, c2, c3
    movsd xmm7, [rsp + 16]
    addsd xmm7, [rel const_1e_neg_36]
    movsd xmm8, [rsp + 40]
    divsd xmm8, xmm7
    addsd xmm8, [rel const_1]
    movsd [rsp + 48], xmm8  # c1
    
    movsd xmm7, [rsp + 24]
    addsd xmm7, [rel const_1e_neg_36]
    movsd xmm8, [rsp + 40]
    divsd xmm8, xmm7
    addsd xmm8, [rel const_1]
    movsd [rsp + 56], xmm8  # c2
    
    movsd xmm7, [rsp + 32]
    addsd xmm7, [rel const_1e_neg_36]
    movsd xmm8, [rsp + 40]
    divsd xmm8, xmm7
    addsd xmm8, [rel const_1]
    movsd [rsp + 64], xmm8  # c3
    
    # Compute right face value
    # cand1 = (2*s0 - 7*s1 + 11*s2) / 6
    movapd xmm7, xmm2
    mulsd xmm7, [rel const_2]
    movapd xmm8, xmm3
    mulsd xmm8, [rel const_7]
    subsd xmm7, xmm8
    movapd xmm8, xmm4
    mulsd xmm8, [rel const_11]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rsp + 72], xmm7
    
    # cand2 = (-s1 + 5*s2 + 2*s3) / 6
    movapd xmm7, xmm3
    negsd xmm7
    movapd xmm8, xmm4
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    movapd xmm8, xmm5
    mulsd xmm8, [rel const_2]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rsp + 80], xmm7
    
    # cand3 = (2*s2 + 5*s3 - s4) / 6
    movapd xmm7, xmm4
    mulsd xmm7, [rel const_2]
    movapd xmm8, xmm5
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    subsd xmm7, xmm6
    mulsd xmm7, [rel const_1_6]
    movsd [rsp + 88], xmm7
    
    # Weighted sum for right face
    movsd xmm7, [rsp + 48]  # c1
    mulsd xmm7, [rel const_0_1]
    movsd xmm8, [rsp + 56]  # c2
    mulsd xmm8, [rel const_0_6]
    movsd xmm9, [rsp + 64]  # c3
    mulsd xmm9, [rel const_0_3]
    
    movapd xmm10, xmm7
    addsd xmm10, xmm8
    addsd xmm10, xmm9      # sum of weights
    
    movsd xmm7, [rsp + 72]
    mulsd xmm7, [rsp + 48]
    mulsd xmm7, [rel const_0_1]
    movsd xmm8, [rsp + 80]
    mulsd xmm8, [rsp + 56]
    mulsd xmm8, [rel const_0_6]
    addsd xmm7, xmm8
    movsd xmm8, [rsp + 88]
    mulsd xmm8, [rsp + 64]
    mulsd xmm8, [rel const_0_3]
    addsd xmm7, xmm8
    divsd xmm7, xmm10
    movsd [rsp + 96], xmm7  # right (unblended)
    
    # Compute left face value
    # cand1 = (-s0 + 5*s1 + 2*s2) / 6
    movapd xmm7, xmm2
    negsd xmm7
    movapd xmm8, xmm3
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    movapd xmm8, xmm4
    mulsd xmm8, [rel const_2]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rsp + 72], xmm7
    
    # cand2 = (2*s1 + 5*s2 - s3) / 6
    movapd xmm7, xmm3
    mulsd xmm7, [rel const_2]
    movapd xmm8, xmm4
    mulsd xmm8, [rel const_5]
    addsd xmm7, xmm8
    subsd xmm7, xmm5
    mulsd xmm7, [rel const_1_6]
    movsd [rsp + 80], xmm7
    
    # cand3 = (11*s2 - 7*s3 + 2*s4) / 6
    movapd xmm7, xmm4
    mulsd xmm7, [rel const_11]
    movapd xmm8, xmm5
    mulsd xmm8, [rel const_7]
    subsd xmm7, xmm8
    movapd xmm8, xmm6
    mulsd xmm8, [rel const_2]
    addsd xmm7, xmm8
    mulsd xmm7, [rel const_1_6]
    movsd [rsp + 88], xmm7
    
    # Weighted sum for left face
    movsd xmm7, [rsp + 48]  # c1
    mulsd xmm7, [rel const_0_3]
    movsd xmm8, [rsp + 56]  # c2
    mulsd xmm8, [rel const_0_6]
    movsd xmm9, [rsp + 64]  # c3
    mulsd xmm9, [rel const_0_1]
    
    movapd xmm10, xmm7
    addsd xmm10, xmm8
    addsd xmm10, xmm9      # sum of weights
    
    movsd xmm7, [rsp + 72]
    mulsd xmm7, [rsp + 48]
    mulsd xmm7, [rel const_0_3]
    movsd xmm8, [rsp + 80]
    mulsd xmm8, [rsp + 56]
    mulsd xmm8, [rel const_0_6]
    addsd xmm7, xmm8
    movsd xmm8, [rsp + 88]
    mulsd xmm8, [rsp + 64]
    mulsd xmm8, [rel const_0_1]
    addsd xmm7, xmm8
    divsd xmm7, xmm10
    movsd [rsp + 104], xmm7  # left (unblended)
    
    # Apply flat blending
    movsd xmm7, [rsp + 96]   # right
    movsd xmm8, xmm15       # flat[i]
    movsd xmm9, [rel const_1]
    subsd xmm9, xmm8        # 1 - flat[i]
    mulsd xmm7, xmm8        # right * flat[i]
    movapd xmm10, xmm4      # s2
    mulsd xmm10, xmm9       # s2 * (1 - flat[i])
    addsd xmm7, xmm10       # blended right
    
    movsd xmm11, [rsp + 104]  # left
    mulsd xmm11, xmm8        # left * flat[i]
    movapd xmm10, xmm4
    mulsd xmm10, xmm9        # s2 * (1 - flat[i])
    addsd xmm11, xmm10       # blended left
    
    # Apply monotonicity constraint
    movapd xmm12, xmm7
    subsd xmm12, xmm4       # right - s2
    movapd xmm13, xmm4
    subsd xmm13, xmm11      # s2 - left
    mulsd xmm12, xmm13      # (right - s2) * (s2 - left)
    xorpd xmm13, xmm13
    comisd xmm12, xmm13
    ja .L_not_monotonic
    movapd xmm7, xmm4       # right = s2
    movapd xmm11, xmm4      # left = s2
    
.L_not_monotonic:
    # Store left and right values
    movsd [rsp + 96], xmm7   # final right
    movsd [rsp + 104], xmm11 # final left
    
    # Write to output arrays
    mov rax, r9
    imul rax, 56
    add rax, r10
    shl rax, 3
    
    movsd xmm7, [rsp + 104]
    movsd [r15 + rax], xmm7  # qm[7*i + v] = left
    
    movsd xmm7, [rsp + 96]
    movsd [rbx + rax], xmm7  # qp[7*i + v] = right
    
    inc r10
    jmp .L_v_loop
    
.L_v_loop_end:
    # Apply density and pressure floors
    mov rax, r9
    imul rax, 56
    
    # qm density floor
    mov r11, [rsp + 0]       # smalldens
    movsd xmm7, [r15 + rax]
    comisd xmm7, r11
    jae .L_qm_dens_ok
    movsd [r15 + rax], r11
.L_qm_dens_ok:
    
    # qp density floor
    movsd xmm7, [rbx + rax]
    movsd xmm8, [rsp + 0]
    comisd xmm7, xmm8
    jae .L_qp_dens_ok
    movsd [rbx + rax], xmm8
.L_qp_dens_ok:
    
    # qm pressure floor (variable 4)
    mov rax, r9
    imul rax, 56
    add rax, 32
    
    movsd xmm7, [r15 + rax]
    movsd xmm8, [rsp + 8]
    comisd xmm7, xmm8
    jae .L_qm_pres_ok
    movsd [r15 + rax], xmm8
.L_qm_pres_ok:
    
    # qp pressure floor
    movsd xmm7, [rbx + rax]
    movsd xmm8, [rsp + 8]
    comisd xmm7, xmm8
    jae .L_qp_pres_ok
    movsd [rbx + rax], xmm8
.L_qp_pres_ok:
    
    inc r9
    jmp .L_i_loop
    
.L_i_loop_end:
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
