.section .rodata
.align 8
const_13_12: .double 1.08333333333333333333
const_1_4: .double 0.25
const_0_1: .double 0.1
const_0_6: .double 0.6
const_0_3: .double 0.3
const_6_inv: .double 0.16666666666666666667
const_1e_36: .double 1.0e-36
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0

.text
.globl spark_weno
.align 16

spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    movsd %xmm0, -8(%rbp)    # smalldens
    movsd %xmm1, -16(%rbp)   # smallpres
    mov %rcx, %r9            # r9 = qm
    mov %r8, %r10            # r10 = qp
    
    xor %r11d, %r11d         # i = 0
    
.L_cell_loop:
    cmp %r11d, %r12d
    jge .L_done_cells
    
    xor %rbx, %rbx           # v = 0
    
.L_var_loop:
    cmp $7, %rbx
    jge .L_done_vars
    
    # Load s0 = q[7*i+v]
    mov %r11d, %eax
    imul $7, %eax
    add %ebx, %eax
    movsd (%r13, %rax, 8), %xmm0    # s0
    
    # Load s1 = q[7*(i+1)+v]
    mov %r11d, %eax
    add $1, %eax
    imul $7, %eax
    add %ebx, %eax
    movsd (%r13, %rax, 8), %xmm1    # s1
    
    # Load s2 = q[7*(i+2)+v]
    mov %r11d, %eax
    add $2, %eax
    imul $7, %eax
    add %ebx, %eax
    movsd (%r13, %rax, 8), %xmm2    # s2
    
    # Load s3 = q[7*(i+3)+v]
    mov %r11d, %eax
    add $3, %eax
    imul $7, %eax
    add %ebx, %eax
    movsd (%r13, %rax, 8), %xmm3    # s3
    
    # Load s4 = q[7*(i+4)+v]
    mov %r11d, %eax
    add $4, %eax
    imul $7, %eax
    add %ebx, %eax
    movsd (%r13, %rax, 8), %xmm4    # s4
    
    movsd %xmm2, -24(%rbp)          # save s2
    
    # Compute b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    movsd %xmm0, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5              # xmm5 = s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_13_12(%rip), %xmm6  # first term of b1
    
    movsd %xmm0, %xmm5
    movsd const_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm5
    movsd const_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5              # xmm5 = s0 - 4*s1 + 3*s2
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd const_1_4(%rip), %xmm7    # second term of b1
    addsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)          # b1
    
    # Compute b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5              # xmm5 = s1 - 2*s2 + s3
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_13_12(%rip), %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5              # xmm5 = s1 - s3
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)          # b2
    
    # Compute b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5              # xmm5 = s2 - 2*s3 + s4
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd const_13_12(%rip), %xmm6
    
    movsd const_3(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_4(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5              # xmm5 = 3*s2 - 4*s3 + s4
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)          # b3
    
    # Compute tau = |b1 - b3|
    movsd -32(%rbp), %xmm5
    movsd -48(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd const_1e_36(%rip), %xmm6
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jae .L_tau_positive
    movsd -32(%rbp), %xmm5
    movsd -48(%rbp), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
.L_tau_positive:
    movsd %xmm5, -56(%rbp)          # tau
    
    # Compute c1, c2, c3: c_k = 1 + tau / (b_k + 1e-36)
    movsd const_1e_36(%rip), %xmm7
    movsd -56(%rbp), %xmm5
    
    movsd -32(%rbp), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8
    movsd const_1(%rip), %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -64(%rbp)          # c1
    
    movsd -40(%rbp), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8
    movsd const_1(%rip), %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -72(%rbp)          # c2
    
    movsd -48(%rbp), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8
    movsd const_1(%rip), %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -80(%rbp)          # c3
    
    # Right face candidates
    movsd const_2(%rip), %xmm5
    mulsd %xmm0, %xmm5              # 2*s0
    movsd const_7(%rip), %xmm6
    mulsd %xmm1, %xmm6              # 7*s1
    subsd %xmm6, %xmm5
    movsd const_11(%rip), %xmm6
    mulsd %xmm2, %xmm6              # 11*s2
    addsd %xmm6, %xmm5
    mulsd const_6_inv(%rip), %xmm5
    movsd %xmm5, -88(%rbp)          # right_cand1
    
    movsd const_1(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd const_1(%rip), %xmm6
    subsd %xmm5, %xmm6              # -s1
    movsd const_5(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6              # -s1+5*s2
    movsd const_2(%rip), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    mulsd const_6_inv(%rip), %xmm6
    movsd %xmm6, -96(%rbp)          # right_cand2
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5              # 2*s2
    movsd const_5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5              # 2*s2+5*s3-s4
    mulsd const_6_inv(%rip), %xmm5
    movsd %xmm5, -104(%rbp)         # right_cand3
    
    # Compute weighted right face
    movsd -64(%rbp), %xmm5
    mulsd const_0_1(%rip), %xmm5    # 0.1*c1
    movsd %xmm5, %xmm6
    mulsd -88(%rbp), %xmm6          # 0.1*c1*cand1
    
    movsd -72(%rbp), %xmm5
    mulsd const_0_6(%rip), %xmm5    # 0.6*c2
    movsd %xmm5, %xmm7
    mulsd -96(%rbp), %xmm7          # 0.6*c2*cand2
    addsd %xmm7, %xmm6
    
    movsd -80(%rbp), %xmm5
    mulsd const_0_3(%rip), %xmm5    # 0.3*c3
    movsd %xmm5, %xmm7
    mulsd -104(%rbp), %xmm7         # 0.3*c3*cand3
    addsd %xmm7, %xmm6
    movsd %xmm6, -112(%rbp)         # weighted sum
    
    movsd -64(%rbp), %xmm5
    mulsd const_0_1(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd const_0_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -80(%rbp), %xmm6
    mulsd const_0_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)         # weight sum
    
    movsd -112(%rbp), %xmm6
    divsd -120(%rbp), %xmm6
    movsd %xmm6, -112(%rbp)         # right_face
    
    # Left face candidates
    movsd const_1(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd const_1(%rip), %xmm6
    subsd %xmm5, %xmm6              # -s0
    movsd const_5(%rip), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm6              # -s0+5*s1
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    mulsd const_6_inv(%rip), %xmm6
    movsd %xmm6, -128(%rbp)         # left_cand1
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm1, %xmm5              # 2*s1
    movsd const_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5              # 2*s1+5*s2
    subsd %xmm3, %xmm5              # 2*s1+5*s2-s3
    mulsd const_6_inv(%rip), %xmm5
    movsd %xmm5, -136(%rbp)         # left_cand2
    
    movsd const_11(%rip), %xmm5
    mulsd %xmm2, %xmm5              # 11*s2
    movsd const_7(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5              # 11*s2-7*s3
    movsd const_2(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd const_6_inv(%rip), %xmm5
    movsd %xmm5, -144(%rbp)         # left_cand3
    
    # Compute weighted left face
    movsd -64(%rbp), %xmm5
    mulsd const_0_3(%rip), %xmm5
    movsd %xmm5, %xmm6
    mulsd -128(%rbp), %xmm6         # 0.3*c1*cand1
    
    movsd -72(%rbp), %xmm5
    mulsd const_0_6(%rip), %xmm5
    movsd %xmm5, %xmm7
    mulsd -136(%rbp), %xmm7         # 0.6*c2*cand2
    addsd %xmm7, %xmm6
    
    movsd -80(%rbp), %xmm5
    mulsd const_0_1(%rip), %xmm5
    movsd %xmm5, %xmm7
    mulsd -144(%rbp), %xmm7         # 0.1*c3*cand3
    addsd %xmm7, %xmm6
    movsd %xmm6, -152(%rbp)         # weighted sum
    
    movsd -64(%rbp), %xmm5
    mulsd const_0_3(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd const_0_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -80(%rbp), %xmm6
    mulsd const_0_1(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -160(%rbp)         # weight sum
    
    movsd -152(%rbp), %xmm6
    divsd -160(%rbp), %xmm6
    movsd %xmm6, -152(%rbp)         # left_face
    
    # Mix with flat[i]
    movsd (%r14, %r11, 8), %xmm5    # flat[i]
    movsd const_1(%rip), %xmm6
    subsd %xmm5, %xmm6              # 1-flat[i]
    movsd -24(%rbp), %xmm7
    mulsd %xmm6, %xmm7              # (1-flat[i])*s2
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6              # flat[i]*right
    addsd %xmm7, %xmm6
    movsd %xmm6, -112(%rbp)         # mixed right
    
    movsd (%r14, %r11, 8), %xmm5
    movsd const_1(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    movsd -152(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -152(%rbp)         # mixed left
    
    # Monotonicity check: (right - s2) * (s2 - left)
    movsd -112(%rbp), %xmm5
    movsd -24(%rbp), %xmm6
    subsd %xmm6, %xmm5              # right - s2
    movsd -24(%rbp), %xmm6
    movsd -152(%rbp), %xmm7
    subsd %xmm7, %xmm6              # s2 - left
    mulsd %xmm6, %xmm5              # product
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jg .L_keep_faces
    
    movsd -24(%rbp), %xmm5
    movsd %xmm5, -112(%rbp)
    movsd %xmm5, -152(%rbp)
    
.L_keep_faces:
    # Write to output
    mov %r11d, %eax
    imul $7, %eax
    add %ebx, %eax
    movsd -152(%rbp), %xmm5
    movsd %xmm5, (%r9, %rax, 8)
    movsd -112(%rbp), %xmm5
    movsd %xmm5, (%r10, %rax, 8)
    
    inc %rbx
    jmp .L_var_loop
    
.L_done_vars:
    # Enforce density minimums (v=0)
    mov %r11d, %eax
    imul $7, %eax
    movsd (%r9, %rax, 8), %xmm5
    movsd -8(%rbp), %xmm6
    comisd %xmm6, %xmm5
    jge .L_qm_dens_ok
    movsd %xmm6, (%r9, %rax, 8)
.L_qm_dens_ok:
    movsd (%r10, %rax, 8), %xmm5
    comisd %xmm6, %xmm5
    jge .L_qp_dens_ok
    movsd %xmm6, (%r10, %rax, 8)
.L_qp_dens_ok:
    
    # Enforce pressure minimums (v=4)
    mov %r11d, %eax
    imul $7, %eax
    add $4, %eax
    movsd (%r9, %rax, 8), %xmm5
    movsd -16(%rbp), %xmm6
    comisd %xmm6, %xmm5
    jge .L_qm_pres_ok
    movsd %xmm6, (%r9, %rax, 8)
.L_qm_pres_ok:
    movsd (%r10, %rax, 8), %xmm5
    comisd %xmm6, %xmm5
    jge .L_qp_pres_ok
    movsd %xmm6, (%r10, %rax, 8)
.L_qp_pres_ok:
    
    inc %r11d
    jmp .L_cell_loop
    
.L_done_cells:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    add $256, %rsp
    pop %rbp
    ret
