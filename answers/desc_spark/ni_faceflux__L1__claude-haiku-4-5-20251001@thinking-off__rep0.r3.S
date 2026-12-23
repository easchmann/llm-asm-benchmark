.global ni_faceflux
.section .rodata
.align 8
const_1e99:  .double 1e-99
const_1e36:  .double 1e-36
const_085:   .double 0.85
const_010:   .double 0.10
const_075:   .double 0.75
const_050:   .double 0.50
const_1_0:   .double 1.0
const_0_0:   .double 0.0
const_2_0:   .double 2.0
const_neg1:  .double -1.0
const_neg2:  .double -2.0
const_neg4:  .double -4.0
const_neg7:  .double -7.0
const_3_0:   .double 3.0
const_5_0:   .double 5.0
const_6_0:   .double 6.0
const_11_0:  .double 11.0
const_025:   .double 0.25
const_13_12: .double 1.08333333333333
const_06:    .double 0.6
const_03:    .double 0.3
const_01:    .double 0.1
signmask:    .double -0.0

.text
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x10000, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # shock
    mov %r8, %r15         # hybrid
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    mov %rcx, -40(%rbp)     # flux
    
    # Step 1: Compute flattening coefficients
    mov $-1, %rbx
.flat_loop:
    cmp %r12, %rbx
    jg .flat_done
    
    # Get pressures p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    lea (%r13,%rax,8), %r8
    mov 32(%r8), %xmm4    # p[c+1]
    mov -56(%r8), %xmm5   # p[c-2]
    mov -16(%r8), %xmm6   # p[c-1]
    mov 0(%r8), %xmm7     # p[c]
    mov 40(%r8), %xmm8    # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm4, %xmm9
    subsd %xmm6, %xmm9
    movsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jae .d1_pos
    movsd signmask(%rip), %xmm11
    xorpd %xmm11, %xmm9
.d1_pos:
    movsd %xmm9, %xmm5
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm9
    subsd %xmm5, %xmm9
    movsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jae .d2_pos
    movsd signmask(%rip), %xmm11
    xorpd %xmm11, %xmm9
.d2_pos:
    movsd %xmm9, %xmm6
    
    # Get gamma[c]
    movsd (%r8), %xmm7     # gamma[c]
    
    # b = d1 / max(d2, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm10
    maxsd %xmm6, %xmm10
    movsd %xmm5, %xmm11
    divsd %xmm10, %xmm11
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm5, %xmm12
    divsd %xmm10, %xmm12
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    lea const_085(%rip), %rax
    movsd (%rax), %xmm10
    subsd %xmm11, %xmm10
    lea const_010(%rip), %rax
    movsd (%rax), %xmm11
    divsd %xmm11, %xmm10
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm11
    minsd %xmm11, %xmm10
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm11
    maxsd %xmm11, %xmm10
    
    # g = 1
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm11
    
    # Get u[c+1] and u[c]
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    lea (%r13,%rax,8), %r8
    movsd 8(%r8), %xmm4    # u[c+1]
    movsd -48(%r8), %xmm5  # u[c]
    
    comisd %xmm5, %xmm4
    jae .no_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    lea const_075(%rip), %rax
    movsd (%rax), %xmm13
    subsd %xmm12, %xmm13
    lea const_050(%rip), %rax
    movsd (%rax), %xmm14
    divsd %xmm14, %xmm13
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm14
    minsd %xmm14, %xmm13
    maxsd %xmm10, %xmm13
    movsd %xmm13, %xmm11
    
.no_shock:
    # flat[c] = min(1, g)
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    minsd %xmm13, %xmm11
    
    # Store flat[c] at offset based on c+1
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm11, -0x2000(%rbp,%rax)
    
    inc %rbx
    jmp .flat_loop
    
.flat_done:
    # Step 2: Compute face states (left and right interpolations)
    mov $-1, %rbx
    
.face_loop:
    cmp %r12, %rbx
    jg .face_done
    
    xor %r9, %r9            # variable index k = 0..6
    
.var_loop:
    cmp $7, %r9
    jge .next_face
    
    # Load s0, s1, s2, s3, s4 for this variable
    mov $-2, %r10
.get_s:
    cmp $3, %r10
    jge .s_ready
    
    mov %rbx, %rax
    add %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm0
    
    # Store at local stack
    mov %r10, %rax
    add $2, %rax
    imul $8, %rax
    movsd %xmm0, -0x1000(%rbp,%rax)
    
    inc %r10
    jmp .get_s
    
.s_ready:
    # Load s0-s4 from stack
    movsd -0x1000(%rbp), %xmm0   # s0
    movsd -0x0FF8(%rbp), %xmm1   # s1
    movsd -0x0FF0(%rbp), %xmm2   # s2
    movsd -0x0FE8(%rbp), %xmm3   # s3
    movsd -0x0FE0(%rbp), %xmm4   # s4
    
    # Compute R1 = (2*s0 - 7*s1 + 11*s2)/6
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_neg7(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_11_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0800(%rbp)   # R1
    
    # Compute R2 = (-s1 + 5*s2 + 2*s3)/6
    lea const_neg1(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x07F8(%rbp)   # R2
    
    # Compute R3 = (2*s2 + 5*s3 - s4)/6
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    subsd %xmm4, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x07F0(%rbp)   # R3
    
    # Compute L1 = (-s0 + 5*s1 + 2*s2)/6
    lea const_neg1(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x07E8(%rbp)   # L1
    
    # Compute L2 = (2*s1 + 5*s2 - s3)/6
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    subsd %xmm3, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x07E0(%rbp)   # L2
    
    # Compute L3 = (11*s2 - 7*s3 + 2*s4)/6
    lea const_11_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_neg7(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x07D8(%rbp)   # L3
    
    # Compute b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm0, %xmm7
    lea const_neg4(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm1, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    lea const_3_0(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, -0x07D0(%rbp)   # b1
    
    # Compute b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, -0x07C8(%rbp)   # b2
    
    # Compute b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    lea const_3_0(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    
    lea const_neg4(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm6
    movsd %xmm6, -0x07C0(%rbp)   # b3
    
    # tau = |b1 - b3|
    movsd -0x07D0(%rbp), %xmm5
    movsd -0x07C0(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jae .tau_pos
    movsd signmask(%rip), %xmm7
    xorpd %xmm7, %xmm5
.tau_pos:
    movsd %xmm5, -0x07B8(%rbp)   # tau
    
    # c1 = 1 + tau / (b1 + 1e-36)
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07D0(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x07B8(%rbp), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x07B0(%rbp)   # c1
    
    # c2 = 1 + tau / (b2 + 1e-36)
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07C8(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x07B8(%rbp), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x07A8(%rbp)   # c2
    
    # c3 = 1 + tau / (b3 + 1e-36)
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07C0(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x07B8(%rbp), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x07A0(%rbp)   # c3
    
    # Right weights before normalization
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07B0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0798(%rbp)   # w1_r
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07A8(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0790(%rbp)   # w2_r
    
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07A0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0788(%rbp)   # w3_r
    
    # Normalize right weights
    movsd -0x0798(%rbp), %xmm5
    movsd -0x0790(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -0x0788(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x0780(%rbp)   # sum_r
    
    movsd -0x0798(%rbp), %xmm5
    movsd -0x0780(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x0798(%rbp)
    
    movsd -0x0790(%rbp), %xmm5
    movsd -0x0780(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x0790(%rbp)
    
    movsd -0x0788(%rbp), %xmm5
    movsd -0x0780(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x0788(%rbp)
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd -0x0798(%rbp), %xmm5
    movsd -0x0800(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -0x0790(%rbp), %xmm6
    movsd -0x07F8(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x0788(%rbp), %xmm6
    movsd -0x07F0(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x0778(%rbp)   # r
    
    # Left weights before normalization
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07B0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0770(%rbp)   # w1_l
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07A8(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0768(%rbp)   # w2_l
    
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x07A0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0760(%rbp)   # w3_l
    
    # Normalize left weights
    movsd -0x0770(%rbp), %xmm5
    movsd -0x0768(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -0x0760(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x0758(%rbp)   # sum_l
    
    movsd -0x0770(%rbp), %xmm5
    movsd -0x0758(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x0770(%rbp)
    
    movsd -0x0768(%rbp), %xmm5
    movsd -0x0758(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x0768(%rbp)
    
    movsd -0x0760(%rbp), %xmm5
    movsd -0x0758(%rbp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x0760(%rbp)
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd -0x0770(%rbp), %xmm5
    movsd -0x07E8(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -0x0768(%rbp), %xmm6
    movsd -0x07E0(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x0760(%rbp), %xmm6
    movsd -0x07D8(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x0750(%rbp)   # l
    
    # Apply flattening
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd -0x2000(%rbp,%rax), %xmm5   # flat[c]
    
    movsd -0x0750(%rbp), %xmm6        # l
    movsd -0x0FF0(%rbp), %xmm7        # s2
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    
    mulsd %xmm5, %xmm6
    movsd -0x0778(%rbp), %xmm10       # r
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm6
    movsd %xmm6, -0x0750(%rbp)        # l with flattening
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    movsd -0x0778(%rbp), %xmm7        # r
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm5, %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm5, %xmm7
    movsd -0x0750(%rbp), %xmm9        # l
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -0x0778(%rbp)        # r with flattening
    
    # Check monotonicity: if (r - s2)*(s2 - l) <= 0: l <- s2, r <- s2
    movsd -0x0778(%rbp), %xmm5        # r
    movsd -0x0FF0(%rbp), %xmm6        # s2
    subsd %xmm6, %xmm5
    
    movsd -0x0FF0(%rbp), %xmm6        # s2
    movsd -0x0750(%rbp), %xmm7        # l
    subsd %xmm7, %xmm6
    
    mulsd %xmm6, %xmm5
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm6
    comisd %xmm6, %xmm5
    ja .no_monotone
    
    movsd -0x0FF0(%rbp), %xmm5        # s2
    movsd %xmm5, -0x0750(%rbp)        # l = s2
    movsd %xmm5, -0x0778(%rbp)        # r = s2
    
.no_monotone:
    # Store left[c][k]
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd -0x0750(%rbp), %xmm5
    movsd %xmm5, -0x4000(%rbp,%rax)
    
    # Store right[c-1][k] - actually need to store in right array for previous cell
    mov %rbx, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd -0x0778(%rbp), %xmm5
    movsd %xmm5, -0x3000(%rbp,%rax)
    
    inc %r9
    jmp .var_loop
    
.next_face:
    inc %rbx
    jmp .face_loop
    
.face_done:
    # Step 3 & 4: Riemann flux and artificial viscosity
    # Initialize flux to zero
    xor %rbx, %rbx
.flux_init:
    cmp %r12, %rbx
    jg .flux_init_done
    jmp .flux_init
.flux_init_done:
    
    # For now, initialize flux array to zero
    mov -40(%rbp), %r15             # flux array
    mov $0, %rbx
.init_loop:
    cmp %r12, %rbx
    jg .init_done
    
    mov %rbx, %rax
    imul $40, %rax
    
    lea const_0_0(%rip), %rcx
    movsd (%rcx), %xmm14
    
    movsd %xmm14, (%r15,%rax)
    movsd %xmm14, 8(%r15,%rax)
    movsd %xmm14, 16(%r15,%rax)
    movsd %xmm14, 24(%r15,%rax)
    movsd %xmm14, 32(%r15,%rax)
    
    inc %rbx
    jmp .init_loop
    
.init_done:
    add $0x10000, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
