.section .rodata
.align 8
double_0_0:     .double 0.0
double_1_0:     .double 1.0
double_0_1:     .double 0.1
double_0_25:    .double 0.25
double_0_3:     .double 0.3
double_0_5:     .double 0.5
double_0_6:     .double 0.6
double_0_75:    .double 0.75
double_0_85:    .double 0.85
double_2_0:     .double 2.0
double_3_0:     .double 3.0
double_4_0:     .double 4.0
double_5_0:     .double 5.0
double_6_0:     .double 6.0
double_7_0:     .double 7.0
double_11_0:    .double 11.0
double_13_12:   .double 1.083333333333333
double_1e_36:   .double 1.0e-36
double_1e_99:   .double 1.0e-99
sign_bit_mask:  .quad 0x8000000000000000

.text
.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    # Save arguments on stack
    mov %r8, -8(%rbp)       # flux pointer
    mov %rcx, -16(%rbp)     # hybrid
    mov %rdx, -24(%rbp)     # shock pointer
    mov %rsi, -32(%rbp)     # q pointer
    mov %rdi, -40(%rbp)     # n
    movsd %xmm3, -48(%rbp)  # cvisc
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm1, -64(%rbp)  # smalldens
    movsd %xmm0, -72(%rbp)  # tiny
    
    # Setup working arrays on stack
    # flat array: at rsp
    # left array: at rsp + (n+2)*8
    # right array: at rsp + (n+2)*8 + (n+2)*56
    mov %rdi, %rax
    add $2, %rax            # n+2
    mov %rax, -80(%rbp)     # save n+2
    
    mov %rsp, %r12          # r12 = flat
    mov %rsp, %r13
    mov %rax, %rcx
    shl $3, %rcx
    add %rcx, %r13          # r13 = left
    mov %r13, %r14
    mov %rax, %rcx
    imul $56, %rcx
    add %rcx, %r14          # r14 = right
    
    # Phase 1: Flattening
    mov $-1, %r8            # c = -1
.L_flatten_c_loop:
    mov -40(%rbp), %rax
    cmp %rax, %r8
    jg .L_flatten_c_done
    
    movsd double_1_0(%rip), %xmm0  # m = 1.0
    
    # j loop: j = c-1, c, c+1
    mov %r8, %r9
    sub $1, %r9             # j = c-1
    mov %r8, %rcx
    add $2, %rcx            # loop until j > c+1
    
.L_flatten_j_loop:
    cmp %rcx, %r9
    jg .L_flatten_j_done
    
    # Get pressure values
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm1   # p[j]
    
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm2   # p[j+1]
    
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm3   # p[j-1]
    
    mov %r9, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm4   # p[j+2]
    
    mov %r9, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm5   # p[j-2]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    movsd %xmm6, %xmm7
    movsd double_0_0(%rip), %xmm8
    comisd %xmm7, %xmm8
    jbe .L_d1_positive
    movsd sign_bit_mask(%rip), %xmm8
    xorpd %xmm8, %xmm6
.L_d1_positive:
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm8
    movsd double_0_0(%rip), %xmm9
    comisd %xmm8, %xmm9
    jbe .L_d2_positive
    movsd sign_bit_mask(%rip), %xmm9
    xorpd %xmm9, %xmm7
.L_d2_positive:
    
    # beta = d1 / max(d2, 1e-99)
    movsd double_1e_99(%rip), %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm6, %xmm9
    divsd %xmm8, %xmm9      # xmm9 = beta
    
    # z = d1 / (gamma[j] * p[j])
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 40(%rax), %xmm7   # gamma[j]
    mulsd %xmm1, %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8      # xmm8 = z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movsd double_0_85(%rip), %xmm7
    subsd %xmm9, %xmm7
    movsd double_0_1(%rip), %xmm9
    divsd %xmm9, %xmm7
    movsd double_1_0(%rip), %xmm9
    minsd %xmm7, %xmm9
    movsd double_0_0(%rip), %xmm7
    maxsd %xmm9, %xmm7      # xmm7 = g
    
    # Check u[j+1] < u[j-1]
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 8(%rax), %xmm9    # u[j+1]
    
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd 8(%rax), %xmm10   # u[j-1]
    
    comisd %xmm10, %xmm9
    jae .L_u_not_less
    
    # u[j+1] < u[j-1]
    movsd double_0_75(%rip), %xmm9
    subsd %xmm8, %xmm9
    movsd double_0_5(%rip), %xmm10
    divsd %xmm10, %xmm9
    movsd double_1_0(%rip), %xmm10
    minsd %xmm9, %xmm10
    maxsd %xmm10, %xmm7
    jmp .L_g_computed
    
.L_u_not_less:
    movsd double_1_0(%rip), %xmm7
    
.L_g_computed:
    minsd %xmm7, %xmm0
    
    inc %r9
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store flat[c]
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    movsd %xmm0, (%r12,%rax,1)
    
    inc %r8
    jmp .L_flatten_c_loop
    
.L_flatten_c_done:
    # Phase 2: Face states (WENO reconstruction)
    mov $-1, %r8            # c = -1
.L_face_c_loop:
    mov -40(%rbp), %rax
    cmp %rax, %r8
    jg .L_face_c_done
    
    xor %r9, %r9            # k = 0
.L_face_var_loop:
    cmp $7, %r9
    jge .L_face_c_next
    
    # Load stencil points s0..s4
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm0  # s0
    
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm1  # s1
    
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm2  # s2
    
    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm3  # s3
    
    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm4  # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd double_13_12(%rip), %xmm7
    mulsd %xmm6, %xmm7
    
    movsd %xmm0, %xmm5
    movsd double_4_0(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd double_3_0(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm5, %xmm5
    movsd double_0_25(%rip), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm7      # b1 in xmm7
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd double_13_12(%rip), %xmm8
    mulsd %xmm6, %xmm8
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd double_0_25(%rip), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm8      # b2 in xmm8
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd double_13_12(%rip), %xmm10
    mulsd %xmm6, %xmm10
    
    movsd double_3_0(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd double_4_0(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd double_0_25(%rip), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm10     # b3 in xmm10
    
    # tau = |b1 - b3|
    movsd %xmm7, %xmm5
    subsd %xmm10, %xmm5
    movsd double_0_0(%rip), %xmm6
    comisd %xmm5, %xmm6
    jbe .L_tau_positive
    movsd sign_bit_mask(%rip), %xmm6
    xorpd %xmm6, %xmm5
.L_tau_positive:
    
    # c1, c2, c3 = 1 + tau/(b_k + eps)
    movsd double_1e_36(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm5, %xmm6
    divsd %xmm7, %xmm6
    movsd double_1_0(%rip), %xmm7
    addsd %xmm7, %xmm6      # c1
    
    movsd double_1e_36(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm7
    divsd %xmm8, %xmm7
    movsd double_1_0(%rip), %xmm8
    addsd %xmm8, %xmm7      # c2
    
    movsd double_1e_36(%rip), %xmm8
    addsd %xmm8, %xmm10
    movsd %xmm5, %xmm8
    divsd %xmm10, %xmm8
    movsd double_1_0(%rip), %xmm10
    addsd %xmm10, %xmm8     # c3
    
    # Right weights: d = (0.1, 0.6, 0.3)
    movsd double_0_1(%rip), %xmm10
    mulsd %xmm6, %xmm10     # a1
    movsd double_0_6(%rip), %xmm11
    mulsd %xmm7, %xmm11     # a2
    movsd double_0_3(%rip), %xmm12
    mulsd %xmm8, %xmm12     # a3
    
    movsd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13
    
    movsd %xmm10, %xmm6
    divsd %xmm13, %xmm6     # w1
    movsd %xmm11, %xmm7
    divsd %xmm13, %xmm7     # w2
    movsd %xmm12, %xmm8
    divsd %xmm13, %xmm8     # w3
    
    # Right reconstruction: r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    movsd double_2_0(%rip), %xmm10
    mulsd %xmm0, %xmm10
    movsd double_7_0(%rip), %xmm11
    mulsd %xmm1, %xmm11
    subsd %xmm11, %xmm10
    movsd double_11_0(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd double_6_0(%rip), %xmm11
    divsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    
    movsd double_0_0(%rip), %xmm11
    subsd %xmm1, %xmm11
    movsd double_5_0(%rip), %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    movsd double_2_0(%rip), %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11
    movsd double_6_0(%rip), %xmm12
    divsd %xmm12, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    
    movsd double_2_0(%rip), %xmm11
    mulsd %xmm2, %xmm11
    movsd double_5_0(%rip), %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11
    subsd %xmm4, %xmm11
    movsd double_6_0(%rip), %xmm12
    divsd %xmm12, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10    # right in xmm10
    
    # Left weights: d = (0.3, 0.6, 0.1)
    movsd double_0_3(%rip), %xmm6
    movsd double_0_6(%rip), %xmm7
    movsd double_0_1(%rip), %xmm8
    
    movsd %xmm6, %xmm11
    movsd %xmm7, %xmm12
    movsd %xmm8, %xmm13
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    
    divsd %xmm14, %xmm11    # w1 = 0.3/sum
    divsd %xmm14, %xmm12    # w2 = 0.6/sum
    divsd %xmm14, %xmm13    # w3 = 0.1/sum
    
    # Left reconstruction
    movsd double_0_0(%rip), %xmm6
    subsd %xmm0, %xmm6
    movsd double_5_0(%rip), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm6
    movsd double_2_0(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd double_6_0(%rip), %xmm7
    divsd %xmm7, %xmm6
    mulsd %xmm11, %xmm6
    
    movsd double_2_0(%rip), %xmm7
    mulsd %xmm1, %xmm7
    movsd double_5_0(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm7
    subsd %xmm3, %xmm7
    movsd double_6_0(%rip), %xmm14
    divsd %xmm14, %xmm7
    mulsd %xmm12, %xmm7
    addsd %xmm7, %xmm6
    
    movsd double_11_0(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd double_7_0(%rip), %xmm14
    mulsd %xmm3, %xmm14
    subsd %xmm14, %xmm7
    movsd double_2_0(%rip), %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm7
    movsd double_6_0(%rip), %xmm14
    divsd %xmm14, %xmm7
    mulsd %xmm13, %xmm7
    addsd %xmm7, %xmm6     # left in xmm6
    
    # Apply flattening
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    movsd (%r12,%rax,1), %xmm7  # flat[c]
    
    movsd %xmm10, %xmm11
    mulsd %xmm7, %xmm11
    movsd double_1_0(%rip), %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11   # right flattened
    
    movsd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    movsd double_1_0(%rip), %xmm13
    subsd %xmm7, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12   # left flattened
    
    # Monotonicity check
    movsd %xmm11, %xmm7
    subsd %xmm2, %xmm7
    movsd %xmm2, %xmm13
    subsd %xmm12, %xmm13
    mulsd %xmm13, %xmm7
    movsd double_0_0(%rip), %xmm13
    comisd %xmm13, %xmm7
    ja .L_monotone
    movsd %xmm2, %xmm11
    movsd %xmm2, %xmm12
.L_monotone:
    
    # Store states
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r14, %rax
    movsd %xmm11, (%rax,%r9,8)  # right[c][k]
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    movsd %xmm12, (%rax,%r9,8)  # left[c][k]
    
    inc %r9
    jmp .L_face_var_loop
    
.L_face_c_next:
    # Enforce minimums for left and right
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    add %r13, %rax          # left[c]
    movsd (%rax), %xmm0
    movsd -64(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 32(%rax), %xmm0
    movsd -56(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r14, %rax          # right[c]
    
    movsd (%rax), %xmm0
    movsd -64(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 32(%rax), %xmm0
    movsd -56(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
    inc %r8
    jmp .L_face_c_loop
    
.L_face_c_done:
    # Phase 3: Riemann solver
    xor %r8, %r8            # f = 0
.L_riemann_loop:
    mov -40(%rbp), %rax
    cmp %rax, %r8
    jg .L_riemann_done
    
    # L = right[f-1], R = left[f]
    mov %r8, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    add %r14, %rax
    
    # Load left state
    movsd (%rax), %xmm0     # rho_L
    movsd 8(%rax), %xmm1    # u_L
    movsd 16(%rax), %xmm2   # v_L
    movsd 24(%rax), %xmm3   # w_L
    movsd 32(%rax), %xmm4   # p_L
    movsd 40(%rax), %xmm5   # gamma_L
    movsd 48(%rax), %xmm6   # re_L
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    
    # Load right state
    movsd (%rax), %xmm7     # rho_R
    movsd 8(%rax), %xmm8    # u_R
    movsd 16(%rax), %xmm9   # v_R
    movsd 24(%rax), %xmm10  # w_R
    movsd 32(%rax), %xmm11  # p_R
    movsd 40(%rax), %xmm12  # gamma_R
    movsd 48(%rax), %xmm13  # re_R
    
    # Check tiny values
    movsd -72(%rbp), %xmm14
    xor %r9, %r9
    
    comisd %xmm14, %xmm0
    jbe .L_zero_flux
    comisd double_0_0(%rip), %xmm0
    jbe .L_zero_flux
    comisd %xmm14, %xmm7
    jbe .L_zero_flux
    comisd double_0_0(%rip), %xmm7
    jbe .L_zero_flux
    comisd %xmm14, %xmm4
    jbe .L_zero_flux
    comisd double_0_0(%rip), %xmm4
    jbe .L_zero_flux
    comisd %xmm14, %xmm11
    jbe .L_zero_flux
    comisd double_0_0(%rip), %xmm11
    jbe .L_zero_flux
    
    # Compute wave speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14   # c_L
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15   # c_R
    
    movsd %xmm1, %xmm4
    subsd %xmm14, %xmm4
    movsd %xmm8, %xmm5
    subsd %xmm15, %xmm5
    minsd %xmm5, %xmm4      # SL
    
    movsd %xmm1, %xmm5
    addsd %xmm14, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm15, %xmm6
    maxsd %xmm6, %xmm5      # SR
    
    # Store wave speeds
    movsd %xmm4, -88(%rbp)
    movsd %xmm5, -96(%rbp)
    
    # For simplified version, use F_L if SL >= 0, else F_R
    comisd double_0_0(%rip), %xmm4
    jle .L_check_SR
    
    # SL > 0: use F_L
    mov %r8, %rax
    imul $40, %rax
    mov -8(%rbp), %r9
    add %r9, %rax
    
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm4     # rho*u
    movsd %xmm4, (%rax)
    
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm0, %xmm4
    movsd 32(%r14 + %r8*56 - %r8*56 + 56), %xmm5
    movsd double_0_0(%rip), %xmm5
    cmp $0, %r8
    je .L_skip_p
    mov %r8, %r10
    sub $1, %r10
    add $1, %r10
    imul $56, %r10
    add %r14, %r10
    movsd 32(%r10), %xmm5
.L_skip_p:
    addsd %xmm5, %xmm4     # rho*u^2 + p
    movsd %xmm4, 8(%rax)
    
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, 16(%rax)
    
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, 24(%rax)
    
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm5
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm5
    movsd double_0_5(%rip), %xmm9
    mulsd %xmm9, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm6, %xmm5
    
    movsd double_0_0(%rip), %xmm4
    cmp $0, %r8
    je .L_skip_p2
    mov %r8, %r10
    sub $1, %r10
    add $1, %r10
    imul $56, %r10
    add %r14, %r10
    movsd 32(%r10), %xmm4
.L_skip_p2:
    addsd %xmm4, %xmm5
    movsd %xmm1, %xmm4
    mulsd %xmm5, %xmm4
    movsd %xmm4, 32(%rax)
    
    jmp .L_next_f
    
.L_check_SR:
    movsd -96(%rbp), %xmm5
    comisd double_0_0(%rip), %xmm5
    jge .L_hll_middle
    
    # SR < 0: use F_R
    mov %r8, %rax
    imul $40, %rax
    mov -8(%rbp), %r9
    add %r9, %rax
    
    movsd %xmm7, %xmm4
    movsd %xmm8, %xmm5
    mulsd %xmm5, %xmm4
    movsd %xmm4, (%rax)
    
    movsd %xmm8, %xmm4
    mulsd %xmm8, %xmm4
    mulsd %xmm7, %xmm4
    movsd 32(%r13 + %r8*56 + 56), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 8(%rax)
    
    movsd %xmm8, %xmm4
    mulsd %xmm9, %xmm4
    mulsd %xmm7, %xmm4
    movsd %xmm4, 16(%rax)
    
    movsd %xmm8, %xmm4
    mulsd %xmm10, %xmm4
    mulsd %xmm7, %xmm4
    movsd %xmm4, 24(%rax)
    
    movsd %xmm7, %xmm4
    movsd %xmm8, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm5
    movsd %xmm10, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm5
    movsd double_0_5(%rip), %xmm10
    mulsd %xmm10, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm13, %xmm5
    
    movsd 32(%r13 + %r8*56 + 56), %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm8, %xmm4
    mulsd %xmm5, %xmm4
    movsd %xmm4, 32(%rax)
    
    jmp .L_next_f
    
.L_hll_middle:
    # Middle state - simplified HLL
    mov %r8, %rax
    imul $40, %rax
    mov -8(%rbp), %r9
    add %r9, %rax
    
    movsd double_0_0(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
    jmp .L_next_f
    
.L_zero_flux:
    mov %r8, %rax
    imul $40, %rax
    mov -8(%rbp), %r9
    add %r9, %rax
    
    movsd double_0_0(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
.L_next_f:
    inc %r8
    jmp .L_riemann_loop
    
.L_riemann_done:
    # Phase 4: Artificial viscosity
    xor %r8, %r8            # f = 0
.L_visc_loop:
    mov -40(%rbp), %rax
    cmp %rax, %r8
    jg .L_visc_done
    
    # Get cells
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -32(%rbp), %r9
    add %r9, %rax
    
    mov %r8, %r9
    add $4, %r9
    imul $56, %r9
    mov -32(%rbp), %r10
    add %r10, %r9
    
    # nu = cvisc * max(-(u_B - u_A), 0)
    movsd 8(%r9), %xmm0
    subsd 8(%rax), %xmm0
    movsd sign_bit_mask(%rip), %xmm1
    xorpd %xmm1, %xmm0
    movsd double_0_0(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # nu
    
    # Add viscosity contribution
    mov %r8, %r9
    imul $40, %r9
    mov -8(%rbp), %r10
    add %r10, %r9
    
    movsd (%rax), %xmm1     # rho_A
    movsd 8(%rax), %xmm2    # u_A
    movsd 48(%rax), %xmm3   # re_A
    
    movsd (%r9), %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    subsd (%r9), %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r9)
    
    inc %r8
    jmp .L_visc_loop
    
.L_visc_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
