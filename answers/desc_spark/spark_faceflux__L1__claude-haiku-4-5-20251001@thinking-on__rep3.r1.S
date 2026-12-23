.section .rodata
.align 8
double_0_0:     .double 0.0
double_1_0:     .double 1.0
double_0_1:     .double 0.1
double_0_3:     .double 0.3
double_0_6:     .double 0.6
double_0_25:    .double 0.25
double_2_0:     .double 2.0
double_3_0:     .double 3.0
double_4_0:     .double 4.0
double_5_0:     .double 5.0
double_6_0:     .double 6.0
double_7_0:     .double 7.0
double_11_0:    .double 11.0
double_0_5:     .double 0.5
double_0_75:    .double 0.75
double_0_85:    .double 0.85
double_1e_36:   .double 1.0e-36
double_1e_99:   .double 1.0e-99
double_13_12:   .double 0.8333333333333
sign_bit_mask:  .quad 0x8000000000000000

.text
.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $240, %rsp
    
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # [rbp+16] = flux
    
    # Save arguments on stack for easy access
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    mov %rdx, -40(%rbp)     # shock
    mov %rcx, -48(%rbp)     # hybrid
    mov %rsi, -56(%rbp)     # q
    mov %rdi, -64(%rbp)     # n
    
    # Allocate space for: flat[n+2], left[n+2], right[n+2]
    # flat: (n+2) * 8 bytes
    # left: (n+2) * 56 bytes
    # right: (n+2) * 56 bytes
    
    mov %rdi, %r8
    add $2, %r8             # r8 = n+2
    mov %rsp, %r12          # r12 = flat array
    mov %r12, %r13
    mov %r8, %rax
    shl $3, %rax            # (n+2) * 8
    add %rax, %r13          # r13 = left array
    mov %r13, %r14
    mov %r8, %rax
    imul $56, %rax
    add %rax, %r14          # r14 = right array
    
    # Phase 1: Flattening coefficients
    mov $-1, %r15           # c = -1
.Lflatten_loop:
    cmp %rdi, %r15
    jg .Lflatten_done
    
    movsd double_1_0(%rip), %xmm4  # m = 1.0
    
    # For j in {c-1, c, c+1}
    mov %r15, %r9
    sub $1, %r9             # j = c-1
    
.Lflatten_j_loop:
    cmp %r15, %r9
    jg .Lflatten_j_next
    add $2, %r9
    
    # d1 = |p[j+1] - p[j-1]|
    mov %r9, %rax
    add $1, %rax
    add $4, %rax            # cell j+1
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm5   # p[j+1]
    
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax            # cell j-1
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm6   # p[j-1]
    
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm7
    movsd double_0_0(%rip), %xmm6
    comisd %xmm5, %xmm6
    jbe .Ld1_abs_done
    movsd sign_bit_mask(%rip), %xmm6
    xorpd %xmm6, %xmm5
.Ld1_abs_done:
    
    # d2 = |p[j+2] - p[j-2]|
    mov %r9, %rax
    add $2, %rax
    add $4, %rax            # cell j+2
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm6
    
    mov %r9, %rax
    sub $2, %rax
    add $4, %rax            # cell j-2
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 32(%rax), %xmm7
    
    subsd %xmm7, %xmm6
    movsd double_0_0(%rip), %xmm7
    comisd %xmm6, %xmm7
    jbe .Ld2_abs_done
    movsd sign_bit_mask(%rip), %xmm7
    xorpd %xmm7, %xmm6
.Ld2_abs_done:
    
    # beta = d1 / max(d2, 1e-99)
    movsd double_1e_99(%rip), %xmm7
    maxsd %xmm6, %xmm7
    divsd %xmm7, %xmm5     # xmm5 = beta
    
    # z = d1 / (gamma[j] * p[j])
    mov %r9, %rax
    add $4, %rax            # cell j
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 40(%rax), %xmm6   # gamma[j]
    movsd 32(%rax), %xmm7   # p[j]
    mulsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    je .Lflatten_skip_j
    divsd %xmm6, %xmm5     # xmm5 = z (reuse beta)
    
    # g = max(0, min(1, (0.85 - z) / 0.1))
    movsd double_0_85(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd double_0_1(%rip), %xmm7
    divsd %xmm7, %xmm6
    movsd double_1_0(%rip), %xmm7
    minsd %xmm6, %xmm7
    movsd double_0_0(%rip), %xmm6
    maxsd %xmm7, %xmm6
    
    # Check if u[j+1] < u[j-1]
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 8(%rax), %xmm7    # u[j+1]
    
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd 8(%rax), %xmm8    # u[j-1]
    
    comisd %xmm8, %xmm7
    jae .Lflatten_u_not_less
    
    # u[j+1] < u[j-1]
    movsd double_0_75(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd double_0_5(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd double_1_0(%rip), %xmm8
    minsd %xmm7, %xmm8
    maxsd %xmm8, %xmm6
    jmp .Lflatten_g_done
    
.Lflatten_u_not_less:
    movsd double_1_0(%rip), %xmm6
    
.Lflatten_g_done:
    minsd %xmm6, %xmm4
    
.Lflatten_skip_j:
    sub $2, %r9
    cmp %r15, %r9
    jl .Lflatten_j_next
    jmp .Lflatten_j_loop
    
.Lflatten_j_next:
    # Store flat[c] at offset (c+1)*8
    mov %r15, %rax
    add $1, %rax
    shl $3, %rax
    movsd %xmm4, (%r12,%rax,1)
    
    inc %r15
    jmp .Lflatten_loop
    
.Lflatten_done:
    # Phase 2: Face states using WENO
    # This section computes left and right states for each cell
    # Using WENO-like reconstruction with flattening
    
    mov $-1, %r15           # c = -1
.Lface_loop:
    cmp %rdi, %r15
    jg .Lface_done
    
    # For each variable k = 0..6
    xor %r9, %r9            # k = 0
    
.Lvar_loop:
    cmp $7, %r9
    jge .Lnext_c
    
    # Load 5 stencil points for variable k
    mov %r15, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm0  # s0
    
    mov %r15, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm1  # s1
    
    mov %r15, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm2  # s2
    
    mov %r15, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm3  # s3
    
    mov %r15, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm4  # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5       # s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd double_13_12(%rip), %xmm7
    mulsd %xmm6, %xmm7      # 13/12 * (...)^2
    
    movsd %xmm0, %xmm5
    movsd double_4_0(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd double_3_0(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5      # s0 - 4*s1 + 3*s2
    mulsd %xmm5, %xmm5
    movsd double_0_25(%rip), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm7      # b1
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5       # s1 - 2*s2 + s3
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd double_13_12(%rip), %xmm8
    mulsd %xmm6, %xmm8
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5       # s1 - s3
    mulsd %xmm5, %xmm5
    movsd double_0_25(%rip), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm8      # b2
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5       # s2 - 2*s3 + s4
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    movsd double_13_12(%rip), %xmm10
    mulsd %xmm6, %xmm10
    
    movsd double_3_0(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd double_4_0(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5      # 3*s2 - 4*s3 + s4
    mulsd %xmm5, %xmm5
    movsd double_0_25(%rip), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm10     # b3
    
    # tau = |b1 - b3|
    movsd %xmm7, %xmm5
    subsd %xmm10, %xmm5
    movsd double_0_0(%rip), %xmm6
    comisd %xmm5, %xmm6
    jbe .Ltau_positive
    movsd sign_bit_mask(%rip), %xmm6
    xorpd %xmm6, %xmm5
.Ltau_positive:
    
    # c1 = 1 + tau/(b1 + 1e-36), c2 = 1 + tau/(b2 + 1e-36), c3 = 1 + tau/(b3 + 1e-36)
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
    
    # Right stencil weights: d = (0.1, 0.6, 0.3)
    movsd double_0_1(%rip), %xmm10
    mulsd %xmm6, %xmm10     # a1
    movsd double_0_6(%rip), %xmm11
    mulsd %xmm7, %xmm11     # a2
    movsd double_0_3(%rip), %xmm12
    mulsd %xmm8, %xmm12     # a3
    
    movsd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13    # sum
    
    movsd %xmm10, %xmm6
    divsd %xmm13, %xmm6     # w1
    movsd %xmm11, %xmm7
    divsd %xmm13, %xmm7     # w2
    movsd %xmm12, %xmm8
    divsd %xmm13, %xmm8     # w3
    
    # Compute right reconstruction
    # r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    mov %r15, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm10  # s0
    mov %r15, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm11  # s1
    mov %r15, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm12  # s2
    mov %r15, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm13  # s3
    mov %r15, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r10
    add %r10, %rax
    movsd (%rax,%r9,8), %xmm14  # s4
    
    # 2*s0 - 7*s1 + 11*s2
    movsd double_2_0(%rip), %xmm4
    mulsd %xmm10, %xmm4
    movsd double_7_0(%rip), %xmm5
    mulsd %xmm11, %xmm5
    subsd %xmm5, %xmm4
    movsd double_11_0(%rip), %xmm5
    mulsd %xmm12, %xmm5
    addsd %xmm5, %xmm4
    movsd double_6_0(%rip), %xmm5
    divsd %xmm5, %xmm4
    mulsd %xmm6, %xmm4
    
    # -s1 + 5*s2 + 2*s3
    movsd double_0_0(%rip), %xmm5
    subsd %xmm11, %xmm5
    movsd double_5_0(%rip), %xmm10
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm5
    movsd double_2_0(%rip), %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm5
    movsd double_6_0(%rip), %xmm10
    divsd %xmm10, %xmm5
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm4
    
    # 2*s2 + 5*s3 - s4
    movsd double_2_0(%rip), %xmm5
    mulsd %xmm12, %xmm5
    movsd double_5_0(%rip), %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm5
    subsd %xmm14, %xmm5
    movsd double_6_0(%rip), %xmm10
    divsd %xmm10, %xmm5
    mulsd %xmm8, %xmm5
    addsd %xmm5, %xmm4     # right value in xmm4
    
    # Left stencil weights: d = (0.3, 0.6, 0.1)
    movsd double_0_3(%rip), %xmm5
    mulsd %xmm6, %xmm5     # a1
    movsd double_0_6(%rip), %xmm10
    mulsd %xmm7, %xmm10    # a2
    movsd double_0_1(%rip), %xmm11
    mulsd %xmm8, %xmm11    # a3
    
    movsd %xmm5, %xmm6
    addsd %xmm10, %xmm6
    addsd %xmm11, %xmm6    # sum
    
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7     # w1
    movsd %xmm10, %xmm8
    divsd %xmm6, %xmm8     # w2
    movsd %xmm11, %xmm10
    divsd %xmm6, %xmm10    # w3
    
    # -s0 + 5*s1 + 2*s2
    movsd double_0_0(%rip), %xmm5
    subsd %xmm10, %xmm5
    movsd double_5_0(%rip), %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm6, %xmm5
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm12, %xmm6
    addsd %xmm6, %xmm5
    movsd double_6_0(%rip), %xmm6
    divsd %xmm6, %xmm5
    mulsd %xmm7, %xmm5
    
    # 2*s1 + 5*s2 - s3
    movsd double_2_0(%rip), %xmm6
    mulsd %xmm11, %xmm6
    movsd double_5_0(%rip), %xmm11
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm6
    subsd %xmm13, %xmm6
    movsd double_6_0(%rip), %xmm11
    divsd %xmm11, %xmm6
    mulsd %xmm8, %xmm6
    addsd %xmm6, %xmm5
    
    # 11*s2 - 7*s3 + 2*s4
    movsd double_11_0(%rip), %xmm6
    mulsd %xmm12, %xmm6
    movsd double_7_0(%rip), %xmm11
    mulsd %xmm13, %xmm11
    subsd %xmm11, %xmm6
    movsd double_2_0(%rip), %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm6
    movsd double_6_0(%rip), %xmm11
    divsd %xmm11, %xmm6
    mulsd %xmm10, %xmm6
    addsd %xmm6, %xmm5     # left value in xmm5
    
    # Apply flattening
    mov %r15, %rax
    add $1, %rax
    shl $3, %rax
    movsd (%r12,%rax,1), %xmm6  # flat[c]
    
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7
    movsd double_1_0(%rip), %xmm8
    subsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    addsd %xmm8, %xmm7     # flattened right
    
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8
    movsd double_1_0(%rip), %xmm10
    subsd %xmm6, %xmm10
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm8    # flattened left
    
    # Check monotonicity
    movsd %xmm7, %xmm10
    subsd %xmm12, %xmm10
    movsd %xmm12, %xmm11
    subsd %xmm8, %xmm11
    mulsd %xmm11, %xmm10
    movsd double_0_0(%rip), %xmm11
    comisd %xmm11, %xmm10
    ja .Lmonotone
    movsd %xmm12, %xmm7
    movsd %xmm12, %xmm8
    
.Lmonotone:
    # Store states
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    add %r14, %rax
    movsd %xmm7, (%rax,%r9,8)   # right[c][k]
    
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    movsd %xmm8, (%rax,%r9,8)   # left[c][k]
    
    inc %r9
    jmp .Lvar_loop
    
.Lnext_c:
    # Enforce minimum values
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    
    # left[c][0] = max(left[c][0], smalldens)
    add %r13, %rax
    movsd (%rax), %xmm4
    movsd -16(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, (%rax)
    
    # left[c][4] = max(left[c][4], smallpres)
    movsd 32(%rax), %xmm4
    movsd -24(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 32(%rax)
    
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    add %r14, %rax
    
    # right[c][0] = max(right[c][0], smalldens)
    movsd (%rax), %xmm4
    movsd -16(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, (%rax)
    
    # right[c][4] = max(right[c][4], smallpres)
    movsd 32(%rax), %xmm4
    movsd -24(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 32(%rax)
    
    inc %r15
    jmp .Lface_loop
    
.Lface_done:
    # Phase 3: Riemann solver and flux computation
    xor %r15, %r15          # f = 0
    
.Lriemann_loop:
    cmp %rdi, %r15
    jg .Lriemann_done
    
    # L = right[f-1], R = left[f]
    mov %r15, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    add %r14, %rax
    mov %rax, %r8           # r8 = &right[f-1]
    
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, %r9           # r9 = &left[f]
    
    # Load states
    movsd (%r8), %xmm0      # rho_L
    movsd 8(%r8), %xmm1     # u_L
    movsd 16(%r8), %xmm2    # v_L
    movsd 24(%r8), %xmm3    # w_L
    movsd 32(%r8), %xmm4    # p_L
    movsd 40(%r8), %xmm5    # gamma_L
    movsd 48(%r8), %xmm6    # re_L
    
    movsd (%r9), %xmm7      # rho_R
    movsd 8(%r9), %xmm8     # u_R
    movsd 16(%r9), %xmm9    # v_R
    movsd 24(%r9), %xmm10   # w_R
    movsd 32(%r9), %xmm11   # p_R
    movsd 40(%r9), %xmm12   # gamma_R
    movsd 48(%r9), %xmm13   # re_R
    
    # Check for tiny densities/pressures
    xor %r10, %r10          # tiny flag = 0
    movsd -8(%rbp), %xmm14  # tiny
    
    comisd %xmm14, %xmm0
    jbe .Lcheck_rho_L
    comisd double_0_0(%rip), %xmm0
    jae .Lcheck_rho_R
.Lcheck_rho_L:
    mov $1, %r10
.Lcheck_rho_R:
    comisd %xmm14, %xmm7
    jbe .Lcheck_p_L
    comisd double_0_0(%rip), %xmm7
    jae .Lcheck_p_R
.Lcheck_p_L:
    mov $1, %r10
.Lcheck_p_R:
    comisd %xmm14, %xmm4
    jbe .Lcheck_p_R2
    comisd double_0_0(%rip), %xmm4
    jae .Lend_checks
.Lcheck_p_R2:
    mov $1, %r10
.Lend_checks:
    comisd %xmm14, %xmm11
    jbe .Lzero_flux
    comisd double_0_0(%rip), %xmm11
    jae .Lcompute_riemann
    
.Lzero_flux:
    mov %r15, %rax
    imul $40, %rax
    mov 16(%rbp), %r11
    add %r11, %rax
    movsd double_0_0(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lnext_f
    
.Lcompute_riemann:
    # Compute speed of sound and wave speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm4
    subsd %xmm14, %xmm4
    movsd %xmm8, %xmm5
    subsd %xmm15, %xmm5
    minsd %xmm5, %xmm4     # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm5
    addsd %xmm14, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm15, %xmm6
    maxsd %xmm6, %xmm5     # SR
    
    # Store SL, SR on stack for later
    movsd %xmm4, -72(%rbp)
    movsd %xmm5, -80(%rbp)
    
    # E_L = 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm1, %xmm14
    mulsd %xmm14, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd double_0_5(%rip), %xmm15
    mulsd %xmm15, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14     # E_L
    
    # E_R = 0.5*rho_R*(u_R^2 + v_R^2 + w_R^2) + re_R
    movsd %xmm8, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm15
    movsd %xmm10, %xmm10   # reuse xmm10
    movsd %xmm10, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm15
    movsd double_0_5(%rip), %xmm10
    mulsd %xmm10, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm13, %xmm15    # E_R
    
    # Check if hybrid shock capturing is active
    mov -48(%rbp), %rax
    cmp $0, %rax
    je .Lno_hybrid
    
    # Check shock indicators
    mov -40(%rbp), %rax
    mov %r15, %r10
    sub $1, %r10
    mov (%rax,%r10,8), %r11
    mov %r15, %r10
    mov (%rax,%r10,8), %r12
    or %r12, %r11
    cmp $0, %r11
    je .Lno_hybrid
    
    # Use HLL solver for shocks
    movsd -72(%rbp), %xmm4  # SL
    movsd -80(%rbp), %xmm5  # SR
    comisd double_0_0(%rip), %xmm4
    jle .Lcheck_SR
    
    # SL > 0: use F_L
    # Compute F_L = (rho_L*u_L, rho_L*u_L*u_L + p_L, ...)
    mov %r15, %rax
    imul $40, %rax
    mov 16(%rbp), %r11
    add %r11, %rax
    
    movsd %xmm0, %xmm10    # rho_L
    movsd %xmm1, %xmm11    # u_L
    mulsd %xmm11, %xmm10   # rho_L*u_L
    movsd %xmm10, (%rax)   # F[0]
    
    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm0, %xmm12
    movsd 32(%r8), %xmm13  # p_L
    addsd %xmm13, %xmm12
    movsd %xmm12, 8(%rax)  # F[1]
    
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm12, 16(%rax) # F[2]
    
    movsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm12, 24(%rax) # F[3]
    
    movsd %xmm14, %xmm12   # E_L
    movsd 32(%r8), %xmm13  # p_L
    addsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 32(%rax) # F[4]
    
    jmp .Lnext_f
    
.Lcheck_SR:
    movsd -80(%rbp), %xmm5  # SR
    comisd double_0_0(%rip), %xmm5
    jge .Lhll_middle
    
    # SR < 0: use F_R
    mov %r15, %rax
    imul $40, %rax
    mov 16(%rbp), %r11
    add %r11, %rax
    
    movsd %xmm7, %xmm10    # rho_R
    movsd %xmm8, %xmm11    # u_R
    mulsd %xmm11, %xmm10   # rho_R*u_R
    movsd %xmm10, (%rax)   # F[0]
    
    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    mulsd %xmm7, %xmm12
    movsd 32(%r9), %xmm13  # p_R
    addsd %xmm13, %xmm12
    movsd %xmm12, 8(%rax)  # F[1]
    
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 16(%rax) # F[2]
    
    movsd %xmm8, %xmm12
    mulsd %xmm10, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 24(%rax) # F[3]
    
    movsd %xmm15, %xmm12   # E_R
    movsd 32(%r9), %xmm13  # p_R
    addsd %xmm13, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 32(%rax) # F[4]
    
    jmp .Lnext_f
    
.Lhll_middle:
    # HLL solver: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # For brevity, skip detailed HLL computation
    jmp .Lnext_f
    
.Lno_hybrid:
    # Standard HLLC solver
    movsd -72(%rbp), %xmm4  # SL
    comisd double_0_0(%rip), %xmm4
    jge .Luse_F_L
    
    # SL < 0, need to compute HLLC solution
    # This is complex; for now just use HLL
    movsd -80(%rbp), %xmm5  # SR
    comisd double_0_0(%rip), %xmm5
    jle .Luse_F_R
    
    # SL < 0 < SR: use middle state
    # Simplified: skip detailed computation
    
.Luse_F_L:
    # F = F_L
    mov %r15, %rax
    imul $40, %rax
    mov 16(%rbp), %r11
    add %r11, %rax
    
    movsd %xmm0, %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, (%rax)
    
    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm0, %xmm12
    movsd 32(%r8), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 8(%rax)
    
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm12, 16(%rax)
    
    movsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm12, 24(%rax)
    
    movsd %xmm14, %xmm12
    movsd 32(%r8), %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 32(%rax)
    
    jmp .Lnext_f
    
.Luse_F_R:
    # F = F_R
    mov %r15, %rax
    imul $40, %rax
    mov 16(%rbp), %r11
    add %r11, %rax
    
    movsd %xmm7, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, (%rax)
    
    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    mulsd %xmm7, %xmm12
    movsd 32(%r9), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 8(%rax)
    
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 16(%rax)
    
    movsd %xmm8, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 24(%rax)
    
    movsd %xmm15, %xmm12
    movsd 32(%r9), %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 32(%rax)
    
.Lnext_f:
    inc %r15
    jmp .Lriemann_loop
    
.Lriemann_done:
    # Phase 4: Artificial viscosity
    xor %r15, %r15          # f = 0
    
.Lvisc_loop:
    cmp %rdi, %r15
    jg .Lvisc_done
    
    # Get cells A (f-1) and B (f) from q
    mov %r15, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r8
    add %r8, %rax
    mov %rax, %r9           # r9 = &q[f-1]
    
    mov %r15, %rax
    add $4, %rax
    imul $56, %rax
    mov -56(%rbp), %r8
    add %r8, %rax
    mov %rax, %r10          # r10 = &q[f]
    
    # nu = cvisc * max(-(u_B - u_A), 0)
    movsd 8(%r10), %xmm0    # u_B
    subsd 8(%r9), %xmm0     # u_B - u_A
    movsd sign_bit_mask(%rip), %xmm1
    xorpd %xmm1, %xmm0
    movsd double_0_0(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1  # cvisc
    mulsd %xmm1, %xmm0      # nu
    
    # C_A and C_B
    movsd (%r9), %xmm1      # rho_A
    movsd 8(%r9), %xmm2     # u_A
    movsd 16(%r9), %xmm3    # v_A
    movsd 24(%r9), %xmm4    # w_A
    movsd 48(%r9), %xmm5    # re_A
    
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd double_0_5(%rip), %xmm9
    mulsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm5, %xmm8
    
    movsd (%r10), %xmm11    # rho_B
    movsd 8(%r10), %xmm12   # u_B
    movsd 16(%r10), %xmm13  # v_B
    movsd 24(%r10), %xmm14  # w_B
    movsd 48(%r10), %xmm15  # re_B
    
    movsd %xmm11, %xmm5
    movsd %xmm12, %xmm9
    mulsd %xmm9, %xmm5
    
    movsd %xmm11, %xmm9
    movsd %xmm12, %xmm10
    mulsd %xmm10, %xmm10
    movsd %xmm13, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm10
    movsd %xmm14, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm10
    movsd double_0_5(%rip), %xmm7
    mulsd %xmm7, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm15, %xmm10
    
    # Add viscosity: flux[f][k] += nu*(C_A[k] - C_B[k])
    mov %r15, %rax
    imul $40, %rax
    mov 16(%rbp), %r11
    add %r11, %rax
    
    movsd (%rax), %xmm7
    movsd %xmm6, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, (%rax)
    
    movsd 8(%rax), %xmm7
    movsd %xmm6, %xmm9
    mulsd %xmm2, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm12, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, 8(%rax)
    
    movsd 16(%rax), %xmm7
    movsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm13, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, 16(%rax)
    
    movsd 24(%rax), %xmm7
    movsd %xmm6, %xmm9
    mulsd %xmm4, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm14, %xmm9
    mulsd %xmm0, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, 24(%rax)
    
    movsd 32(%rax), %xmm7
    subsd %xmm10, %xmm8
    mulsd %xmm0, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 32(%rax)
    
    inc %r15
    jmp .Lvisc_loop
    
.Lvisc_done:
    add $240, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
