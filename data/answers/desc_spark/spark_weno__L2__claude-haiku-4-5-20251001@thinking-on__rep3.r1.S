.section .rodata
# Constants for WENO-Z
c_1_3:      .double 0.33333333333333331
c_7_6:      .double 1.16666666666666663
c_11_6:     .double 1.83333333333333337
c_5_6:      .double 0.83333333333333337
c_1_6:      .double 0.16666666666666666
c_13_12:    .double 1.08333333333333337
c_1_4:      .double 0.25
c_2:        .double 2.0
c_3:        .double 3.0
c_4:        .double 4.0
c_1:        .double 1.0
c_0:        .double 0.0
c_eps:      .double 1e-36
c_g1p:      .double 0.1
c_g2p:      .double 0.6
c_g3p:      .double 0.3
c_g1m:      .double 0.3
c_g2m:      .double 0.6
c_g3m:      .double 0.1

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
    sub $256, %rsp
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    movsd %xmm0, -32(%rbp)
    movsd %xmm1, -40(%rbp)
    mov %rcx, -48(%rbp)
    mov %r8, -56(%rbp)
    
    xor %r10, %r10
.Lcell_loop:
    mov -8(%rbp), %rax
    cmp %r10, %rax
    jle .Ldone
    
    mov -24(%rbp), %rsi
    movsd (%rsi, %r10, 8), %xmm4
    
    mov %r10, %rax
    imul $56, %rax
    mov %r10, %rbx
    imul $56, %rbx
    mov -48(%rbp), %r12
    mov -56(%rbp), %r13
    
    xor %r11, %r11
.Lvar_loop:
    cmp $7, %r11
    jge .Lnext_cell
    
    mov -16(%rbp), %rsi
    lea (%rsi, %rax, 1), %r14
    mov %r11, %rcx
    imul $8, %rcx
    
    movsd (%r14, %rcx, 1), %xmm5
    movsd 56(%r14, %rcx, 1), %xmm6
    movsd 112(%r14, %rcx, 1), %xmm7
    movsd 168(%r14, %rcx, 1), %xmm8
    movsd 224(%r14, %rcx, 1), %xmm9
    
    # P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i
    movsd c_1_3(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd c_7_6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd c_11_6(%rip), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)
    
    # P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1}
    # Rewritten as: (5/6) q_i + (1/3) q_{i+1} - (1/6) q_{i-1}
    movsd c_5_6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    movsd c_1_3(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd c_1_6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)
    
    # P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2}
    movsd c_1_3(%rip), %xmm0
    mulsd %xmm7, %xmm0
    movsd c_5_6(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd c_1_6(%rip), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)
    
    # M1 = -(1/6) q_{i-2} + (5/6) q_{i-1} + (1/3) q_i
    # Rewritten as: (5/6) q_{i-1} + (1/3) q_i - (1/6) q_{i-2}
    movsd c_5_6(%rip), %xmm0
    mulsd %xmm6, %xmm0
    movsd c_1_3(%rip), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd c_1_6(%rip), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)
    
    # M2 = (1/3) q_{i-1} + (5/6) q_i - (1/6) q_{i+1}
    movsd c_1_3(%rip), %xmm0
    mulsd %xmm6, %xmm0
    movsd c_5_6(%rip), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd c_1_6(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    # M3 = (11/6) q_i - (7/6) q_{i+1} + (1/3) q_{i+2}
    movsd c_11_6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    movsd c_7_6(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd c_1_3(%rip), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)
    
    # beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2
    movsd %xmm5, %xmm0
    movsd c_2(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm7, %xmm0
    mulsd %xmm0, %xmm0
    movsd c_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd %xmm5, %xmm0
    movsd c_4(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd c_3(%rip), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd c_1_4(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    # beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2
    movsd %xmm6, %xmm0
    movsd c_2(%rip), %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd c_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    movsd %xmm6, %xmm0
    subsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd c_1_4(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2
    movsd %xmm7, %xmm0
    movsd c_2(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0
    movsd c_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd c_3(%rip), %xmm0
    mulsd %xmm7, %xmm0
    movsd c_4(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0
    movsd c_1_4(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    # tau5 = |beta1 - beta3|
    movsd -112(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movq %xmm0, %r15
    mov $0x7fffffffffffffff, %r14
    and %r14, %r15
    movq %r15, %xmm0
    movsd %xmm0, -136(%rbp)
    
    # Compute alpha+ and omega+ weights
    movsd c_eps(%rip), %xmm10
    movsd c_1(%rip), %xmm11
    
    # alpha+_1
    movsd -112(%rbp), %xmm0
    addsd %xmm10, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm11, %xmm1
    movsd c_g1p(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # alpha+_2
    movsd -120(%rbp), %xmm0
    addsd %xmm10, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm11, %xmm1
    movsd c_g2p(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # alpha+_3
    movsd -128(%rbp), %xmm0
    addsd %xmm10, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm11, %xmm1
    movsd c_g3p(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # omega+ weights
    movsd -144(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)
    
    movsd -144(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    
    movsd -152(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    
    movsd -160(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    
    # Compute alpha- and omega- weights
    # alpha-_1 = gamma-_1 * (1 + tau5 / (beta1 + eps))
    movsd -112(%rbp), %xmm0
    addsd %xmm10, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm11, %xmm1
    movsd c_g1m(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)
    
    # alpha-_2 = gamma-_2 * (1 + tau5 / (beta2 + eps))
    movsd -120(%rbp), %xmm0
    addsd %xmm10, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm11, %xmm1
    movsd c_g2m(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)
    
    # alpha-_3 = gamma-_3 * (1 + tau5 / (beta3 + eps))
    movsd -128(%rbp), %xmm0
    addsd %xmm10, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm11, %xmm1
    movsd c_g3m(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)
    
    # omega- weights
    movsd -176(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
    movsd -176(%rbp), %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -184(%rbp), %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -192(%rbp), %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    
    # u+ = f * sum(omega+_k * P_k) + (1-f) * q_i
    movsd -64(%rbp), %xmm0
    mulsd -144(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd c_1(%rip), %xmm1
    subsd %xmm4, %xmm1
    mulsd %xmm7, %xmm1
    
    mulsd %xmm4, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    # u- = f * sum(omega-_k * M_k) + (1-f) * q_i
    movsd -88(%rbp), %xmm0
    mulsd -176(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd -192(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd c_1(%rip), %xmm1
    subsd %xmm4, %xmm1
    mulsd %xmm7, %xmm1
    
    mulsd %xmm4, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    # Monotonicity correction
    # If (u+ - q_i)(q_i - u-) <= 0, then u+ = u- = q_i
    movsd -208(%rbp), %xmm0
    movsd -216(%rbp), %xmm1
    subsd %xmm7, %xmm0
    movsd %xmm7, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    ja .Lno_correction
    
    movsd %xmm7, -208(%rbp)
    movsd %xmm7, -216(%rbp)
    
.Lno_correction:
    # Store results
    movsd -208(%rbp), %xmm0
    movsd %xmm0, (%r13, %rbx, 1)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, (%r12, %rbx, 1)
    
    # Clamp density and pressure
    cmp $0, %r11
    jne .Lnot_dens
    
    mov -32(%rbp), %r9
    movsd (%r9), %xmm1
    
    movsd (%r13, %rbx, 1), %xmm0
    comisd %xmm1, %xmm0
    jae .Ldens_qp_ok
    movsd %xmm1, (%r13, %rbx, 1)
    
.Ldens_qp_ok:
    movsd (%r12, %rbx, 1), %xmm0
    comisd %xmm1, %xmm0
    jae .Lnot_dens
    movsd %xmm1, (%r12, %rbx, 1)
    
.Lnot_dens:
    cmp $4, %r11
    jne .Lnot_pres
    
    mov -40(%rbp), %r9
    movsd (%r9), %xmm2
    
    movsd (%r13, %rbx, 1), %xmm0
    comisd %xmm2, %xmm0
    jae .Lpres_qp_ok
    movsd %xmm2, (%r13, %rbx, 1)
    
.Lpres_qp_ok:
    movsd (%r12, %rbx, 1), %xmm0
    comisd %xmm2, %xmm0
    jae .Lnot_pres
    movsd %xmm2, (%r12, %rbx, 1)
    
.Lnot_pres:
    add $8, %rbx
    inc %r11
    jmp .Lvar_loop
    
.Lnext_cell:
    inc %r10
    jmp .Lcell_loop
    
.Ldone:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
