.section .rodata
.align 8
const_13_12: .double 1.08333333333333
const_1_4: .double 0.25
const_0_1: .double 0.1
const_0_6: .double 0.6
const_0_3: .double 0.3
const_6_inv: .double 0.166666666667
const_1e_36: .double 1.0e-36
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0
const_neg1: .double -1.0
const_0: .double 0.0

.text
.globl spark_weno
.align 16

spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $152, %rsp
    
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
    jle .L_done_cells
    
    xor %rbx, %rbx           # v = 0
    
.L_var_loop:
    cmp $7, %rbx
    jge .L_done_vars
    
    mov %r11d, %eax
    imul $7, %eax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2    # s0 = q[7*i+v]
    
    mov %r11d, %eax
    add $1, %eax
    imul $7, %eax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm3    # s1 = q[7*(i+1)+v]
    
    mov %r11d, %eax
    add $2, %eax
    imul $7, %eax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm4    # s2 = q[7*(i+2)+v]
    
    mov %r11d, %eax
    add $3, %eax
    imul $7, %eax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm5    # s3 = q[7*(i+3)+v]
    
    mov %r11d, %eax
    add $4, %eax
    imul $7, %eax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm6    # s4 = q[7*(i+4)+v]
    
    movsd %xmm4, -24(%rbp)          # s2
    
    # Compute b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    movsd %xmm2, %xmm7
    movsd const_2(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8
    
    movsd %xmm2, %xmm7
    movsd const_4(%rip), %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm7
    movsd const_3(%rip), %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -32(%rbp)  # b1
    
    # Compute b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd %xmm3, %xmm7
    movsd const_2(%rip), %xmm8
    mulsd %xmm4, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -40(%rbp)  # b2
    
    # Compute b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd %xmm4, %xmm7
    movsd const_2(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8
    
    movsd const_3(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd const_4(%rip), %xmm9
    mulsd %xmm5, %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -48(%rbp)  # b3
    
    # Compute tau = |b1 - b3|
    movsd -32(%rbp), %xmm7
    movsd -48(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm7
    jge .L_no_negate
    movsd const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
.L_no_negate:
    movsd %xmm7, -56(%rbp)  # tau
    
    # Compute c1, c2, c3
    movsd const_1e_36(%rip), %xmm8
    movsd -56(%rbp), %xmm9
    
    movsd -32(%rbp), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm9, %xmm10
    divsd %xmm7, %xmm10
    addsd const_1(%rip), %xmm10
    movsd %xmm10, -64(%rbp) # c1
    
    movsd -40(%rbp), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm9, %xmm10
    divsd %xmm7, %xmm10
    addsd const_1(%rip), %xmm10
    movsd %xmm10, -72(%rbp) # c2
    
    movsd -48(%rbp), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm9, %xmm10
    divsd %xmm7, %xmm10
    addsd const_1(%rip), %xmm10
    movsd %xmm10, -80(%rbp) # c3
    
    # Right face candidates
    movsd const_2(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd const_7(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd const_11(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    mulsd const_6_inv(%rip), %xmm7
    movsd %xmm7, -88(%rbp)  # right_cand1
    
    movsd const_neg1(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd const_5(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd const_2(%rip), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    mulsd const_6_inv(%rip), %xmm7
    movsd %xmm7, -96(%rbp)  # right_cand2
    
    movsd const_2(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd const_5(%rip), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    mulsd const_6_inv(%rip), %xmm7
    movsd %xmm7, -104(%rbp) # right_cand3
    
    # Weighted right face
    movsd -64(%rbp), %xmm7
    mulsd const_0_1(%rip), %xmm7
    mulsd -88(%rbp), %xmm7
    
    movsd -72(%rbp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    mulsd -96(%rbp), %xmm8
    addsd %xmm8, %xmm7
    
    movsd -80(%rbp), %xmm8
    mulsd const_0_3(%rip), %xmm8
    mulsd -104(%rbp), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -112(%rbp) # numerator
    
    movsd -64(%rbp), %xmm7
    mulsd const_0_1(%rip), %xmm7
    movsd -72(%rbp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd -80(%rbp), %xmm8
    mulsd const_0_3(%rip), %xmm8
    addsd %xmm8, %xmm7
    
    movsd -112(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd %xmm8, -112(%rbp) # right_face
    
    # Left face candidates
    movsd const_neg1(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd const_5(%rip), %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    movsd const_2(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    mulsd const_6_inv(%rip), %xmm7
    movsd %xmm7, -120(%rbp) # left_cand1
    
    movsd const_2(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd const_5(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    mulsd const_6_inv(%rip), %xmm7
    movsd %xmm7, -128(%rbp) # left_cand2
    
    movsd const_11(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd const_7(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    movsd const_2(%rip), %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    mulsd const_6_inv(%rip), %xmm7
    movsd %xmm7, -136(%rbp) # left_cand3
    
    # Weighted left face
    movsd -64(%rbp), %xmm7
    mulsd const_0_3(%rip), %xmm7
    mulsd -120(%rbp), %xmm7
    
    movsd -72(%rbp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    mulsd -128(%rbp), %xmm8
    addsd %xmm8, %xmm7
    
    movsd -80(%rbp), %xmm8
    mulsd const_0_1(%rip), %xmm8
    mulsd -136(%rbp), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp) # numerator
    
    movsd -64(%rbp), %xmm7
    mulsd const_0_3(%rip), %xmm7
    movsd -72(%rbp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd -80(%rbp), %xmm8
    mulsd const_0_1(%rip), %xmm8
    addsd %xmm8, %xmm7
    
    movsd -144(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd %xmm8, -144(%rbp) # left_face
    
    # Mix with flat[i]
    movsd (%r14, %r11, 8), %xmm8
    movsd const_1(%rip), %xmm9
    subsd %xmm8, %xmm9
    movsd -24(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    movsd -112(%rbp), %xmm9
    mulsd (%r14, %r11, 8), %xmm9
    addsd %xmm10, %xmm9
    movsd %xmm9, -112(%rbp)
    
    movsd (%r14, %r11, 8), %xmm8
    movsd const_1(%rip), %xmm9
    subsd %xmm8, %xmm9
    movsd -24(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    movsd -144(%rbp), %xmm9
    mulsd (%r14, %r11, 8), %xmm9
    addsd %xmm10, %xmm9
    movsd %xmm9, -144(%rbp)
    
    # Monotonicity check
    movsd -112(%rbp), %xmm7
    movsd -24(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd -24(%rbp), %xmm8
    movsd -144(%rbp), %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm7
    jg .L_keep_faces
    
    movsd -24(%rbp), %xmm7
    movsd %xmm7, -112(%rbp)
    movsd %xmm7, -144(%rbp)
    
.L_keep_faces:
    # Write to output
    mov %r11d, %eax
    imul $7, %eax
    add %rbx, %rax
    movsd -144(%rbp), %xmm7
    movsd %xmm7, (%r9, %rax, 8)
    movsd -112(%rbp), %xmm7
    movsd %xmm7, (%r10, %rax, 8)
    
    inc %rbx
    jmp .L_var_loop
    
.L_done_vars:
    # Enforce density minimums
    mov %r11d, %eax
    imul $7, %eax
    movsd (%r9, %rax, 8), %xmm7
    movsd -8(%rbp), %xmm8
    comisd %xmm8, %xmm7
    jge .L_qm_dens_ok
    movsd %xmm8, (%r9, %rax, 8)
.L_qm_dens_ok:
    movsd (%r10, %rax, 8), %xmm7
    comisd %xmm8, %xmm7
    jge .L_qp_dens_ok
    movsd %xmm8, (%r10, %rax, 8)
.L_qp_dens_ok:
    
    # Enforce pressure minimums
    mov %r11d, %eax
    imul $7, %eax
    add $4, %rax
    movsd (%r9, %rax, 8), %xmm7
    movsd -16(%rbp), %xmm8
    comisd %xmm8, %xmm7
    jge .L_qm_pres_ok
    movsd %xmm8, (%r9, %rax, 8)
.L_qm_pres_ok:
    movsd (%r10, %rax, 8), %xmm7
    comisd %xmm8, %xmm7
    jge .L_qp_pres_ok
    movsd %xmm8, (%r10, %rax, 8)
.L_qp_pres_ok:
    
    inc %r11d
    jmp .L_cell_loop
    
.L_done_cells:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    add $152, %rsp
    pop %rbp
    ret
