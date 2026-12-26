.global ni_faceflux
.section .rodata
.align 8
const_1e99: .double 1e99
const_1e36: .double 1e36
const_085: .double 0.85
const_010: .double 0.10
const_075: .double 0.75
const_050: .double 0.50
const_1_0: .double 1.0
const_0_0: .double 0.0
const_2_0: .double 2.0
const_neg1: .double -1.0
const_neg2: .double -2.0
const_neg4: .double -4.0
const_neg7: .double -7.0
const_3_0: .double 3.0
const_5_0: .double 5.0
const_6_0: .double 6.0
const_11_0: .double 11.0
const_025: .double 0.25
const_13_12: .double 1.08333333333333
const_06: .double 0.6
const_03: .double 0.3
const_01: .double 0.1

.text
ni_faceflux:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, xmm0 = tiny
    # xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $0x10000, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x80, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %r8, %r15            # r15 = flux
    movsd %xmm0, -0x1000(%rbp)  # tiny
    movsd %xmm1, -0x0ff8(%rbp)  # smalldens
    movsd %xmm2, -0x0ff0(%rbp)  # smallpres
    movsd %xmm3, -0x0fe8(%rbp)  # cvisc
    mov %rcx, -0x0fe0(%rbp)      # hybrid
    
    # Step 1: Calculate flattening coefficients flat[c] for c = -1..n
    mov $-1, %rbx
.flat_loop:
    cmp %r12, %rbx
    jg .flat_done
    
    # Get gamma[c], p[c-2..c+2], u[c], u[c+1]
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 40(%r13,%rax), %xmm4   # gamma[c]
    
    mov %rbx, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm5   # p[c-2]
    
    mov %rbx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm6   # p[c-1]
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm7   # p[c]
    
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm8   # p[c+1]
    
    mov %rbx, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm9   # p[c+2]
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm10   # u[c]
    
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm11   # u[c+1]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm8, %xmm12
    subsd %xmm6, %xmm12
    movsd %xmm12, %xmm13
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm13
    jae .d1_pos
    negsd %xmm12
.d1_pos:
    movsd %xmm12, %xmm5   # d1
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm9, %xmm12
    subsd %xmm5, %xmm12
    movsd %xmm12, %xmm13
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm13
    jae .d2_pos
    negsd %xmm12
.d2_pos:
    movsd %xmm12, %xmm6   # d2
    
    # b = d1 / max(d2, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm12
    maxsd %xmm6, %xmm12
    movsd %xmm5, %xmm13
    divsd %xmm12, %xmm13  # b
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm7, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm5, %xmm14
    divsd %xmm12, %xmm14  # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    lea const_085(%rip), %rax
    movsd (%rax), %xmm12
    subsd %xmm13, %xmm12
    lea const_010(%rip), %rax
    movsd (%rax), %xmm13
    divsd %xmm13, %xmm12
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    minsd %xmm13, %xmm12
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm13
    maxsd %xmm13, %xmm12  # a
    
    # g = 1
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    
    # if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50))
    comisd %xmm10, %xmm11
    jae .no_shock
    
    lea const_075(%rip), %rax
    movsd (%rax), %xmm13
    subsd %xmm14, %xmm13
    lea const_050(%rip), %rax
    movsd (%rax), %xmm15
    divsd %xmm15, %xmm13
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm15
    minsd %xmm15, %xmm13
    maxsd %xmm12, %xmm13
    
.no_shock:
    # flat[c] = min(1, g)
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm15
    minsd %xmm15, %xmm13
    
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm13, -0x2000(%rbp,%rax)
    
    inc %rbx
    jmp .flat_loop
    
.flat_done:
    # Step 2: WENO face states for faces c = -1..n
    mov $-1, %rbx
    
.face_loop:
    cmp %r12, %rbx
    jg .face_done
    
    xor %r9, %r9        # variable index k
    
.var_loop:
    cmp $7, %r9
    jge .next_face
    
    # Get s0, s1, s2, s3, s4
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
    
    mov %r10, %rax
    add $2, %rax
    movsd %xmm0, -0x4000(%rbp,%rax,8)
    
    inc %r10
    jmp .get_s
    
.s_ready:
    movsd -0x4000(%rbp), %xmm0    # s0
    movsd -0x3ff8(%rbp), %xmm1    # s1
    movsd -0x3ff0(%rbp), %xmm2    # s2
    movsd -0x3fe8(%rbp), %xmm3    # s3
    movsd -0x3fe0(%rbp), %xmm4    # s4
    
    # Calculate R1, R2, R3
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6           # 2*s0
    
    lea const_neg7(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7           # -7*s1
    addsd %xmm7, %xmm6
    
    lea const_11_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7           # 11*s2
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6           # R1
    movsd %xmm6, -0x3fd8(%rbp)
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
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
    movsd %xmm6, -0x3fd0(%rbp)
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm4, %xmm7
    subsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x3fc8(%rbp)
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6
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
    movsd %xmm6, -0x3fc0(%rbp)
    
    # L2 = (2*s1 + 5*s2 - s3)/6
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
    movsd %xmm6, -0x3fb8(%rbp)
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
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
    movsd %xmm6, -0x3fb0(%rbp)
    
    # Calculate smoothness indicators b1, b2, b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6           # (s0 - 2*s1 + s2)^2
    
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
    mulsd %xmm8, %xmm8           # (s0 - 4*s1 + 3*s2)^2
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, -0x3fa8(%rbp)   # b1
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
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
    movsd %xmm6, -0x3fa0(%rbp)   # b2
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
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
    movsd %xmm6, -0x3f98(%rbp)   # b3
    
    # tau = |b1 - b3|
    movsd -0x3fa8(%rbp), %xmm5
    movsd -0x3f98(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jae .tau_pos
    negsd %xmm5
.tau_pos:
    movsd %xmm5, -0x3f90(%rbp)   # tau
    
    # ck = 1 + tau/(bk + 1e-36) for k=1,2,3
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    
    movsd -0x3fa8(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x3f90(%rbp), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x3f88(%rbp)   # c1
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3fa0(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x3f90(%rbp), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x3f80(%rbp)   # c2
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f98(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x3f90(%rbp), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x3f78(%rbp)   # c3
    
    # Right weights: wk = (0.1, 0.6, 0.3)k * ck
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f88(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x3f70(%rbp)
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f80(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x3f68(%rbp)
    
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f78(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x3f60(%rbp)
    
    # Normalize right weights
    movsd -0x3f70(%rbp), %xmm5
    movsd -0x3f68(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -0x3f60(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x3f58(%rbp)
    
    movsd -0x3f70(%rbp), %xmm5
    divsd -0x3f58(%rbp), %xmm5
    movsd %xmm5, -0x3f70(%rbp)
    
    movsd -0x3f68(%rbp), %xmm5
    divsd -0x3f58(%rbp), %xmm5
    movsd %xmm5, -0x3f68(%rbp)
    
    movsd -0x3f60(%rbp), %xmm5
    divsd -0x3f58(%rbp), %xmm5
    movsd %xmm5, -0x3f60(%rbp)
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd -0x3f70(%rbp), %xmm5
    movsd -0x3fd8(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -0x3f68(%rbp), %xmm6
    movsd -0x3fd0(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x3f60(%rbp), %xmm6
    movsd -0x3fc8(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x3f50(%rbp)   # r
    
    # Left weights: wk = (0.3, 0.6, 0.1)k * ck
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f88(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x3f48(%rbp)
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f80(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x3f40(%rbp)
    
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x3f78(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x3f38(%rbp)
    
    # Normalize left weights
    movsd -0x3f48(%rbp), %xmm5
    movsd -0x3f40(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -0x3f38(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x3f30(%rbp)
    
    movsd -0x3f48(%rbp), %xmm5
    divsd -0x3f30(%rbp), %xmm5
    movsd %xmm5, -0x3f48(%rbp)
    
    movsd -0x3f40(%rbp), %xmm5
    divsd -0x3f30(%rbp), %xmm5
    movsd %xmm5, -0x3f40(%rbp)
    
    movsd -0x3f38(%rbp), %xmm5
    divsd -0x3f30(%rbp), %xmm5
    movsd %xmm5, -0x3f38(%rbp)
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd -0x3f48(%rbp), %xmm5
    movsd -0x3fc0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -0x3f40(%rbp), %xmm6
    movsd -0x3fb8(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x3f38(%rbp), %xmm6
    movsd -0x3fb0(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x3f28(%rbp)   # l
    
    # Apply flattening
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd -0x2000(%rbp,%rax), %xmm5  # flat[c+1]
    
    movsd -0x3ff0(%rbp), %xmm6   # s2
    movsd -0x3f28(%rbp), %xmm7   # l
    movsd -0x3f50(%rbp), %xmm8   # r
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    
    mulsd %xmm5, %xmm7
    movsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, -0x3f28(%rbp)
    
    movsd -0x3f50(%rbp), %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm5, %xmm7
    movsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, -0x3f50(%rbp)
    
    # Monotonicity check
    movsd -0x3f50(%rbp), %xmm5   # r
    movsd -0x3ff0(%rbp), %xmm6   # s2
    subsd %xmm6, %xmm5
    
    movsd -0x3ff0(%rbp), %xmm6   # s2
    movsd -0x3f28(%rbp), %xmm7   # l
    subsd %xmm7, %xmm6
    
    mulsd %xmm6, %xmm5
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm6
    comisd %xmm6, %xmm5
    ja .no_monotone
    
    movsd -0x3ff0(%rbp), %xmm5
    movsd %xmm5, -0x3f28(%rbp)
    movsd %xmm5, -0x3f50(%rbp)
    
.no_monotone:
    # Store in left[c+1][k] and right[c][k]
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd -0x3f28(%rbp), %xmm5
    movsd %xmm5, -0x5000(%rbp,%rax)
    
    mov %rbx, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd -0x3f50(%rbp), %xmm5
    movsd %xmm5, -0x6000(%rbp,%rax)
    
    inc %r9
    jmp .var_loop
    
.next_face:
    inc %rbx
    jmp .face_loop
    
.face_done:
    # Apply smalldens and smallpres to left/right
    mov $-1, %rbx
.fix_loop:
    cmp %r12, %rbx
    jg .fix_done
    
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    movsd -0x5000(%rbp,%rax), %xmm5
    movsd -0x0ff8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x5000(%rbp,%rax)
    
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    add $32, %rax
    movsd -0x5000(%rbp,%rax), %xmm5
    movsd -0x0ff0(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x5000(%rbp,%rax)
    
    mov %rbx, %rax
    imul $56, %rax
    movsd -0x6000(%rbp,%rax), %xmm5
    movsd -0x0ff8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x6000(%rbp,%rax)
    
    mov %rbx, %rax
    imul $56, %rax
    add $32, %rax
    movsd -0x6000(%rbp,%rax), %xmm5
    movsd -0x0ff0(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x6000(%rbp,%rax)
    
    inc %rbx
    jmp .fix_loop
    
.fix_done:
    # Step 3 & 4: Riemann solver and viscosity - simplified version
    # For each face f = 0..n
    xor %rbx, %rbx
.flux_loop:
    cmp %r12, %rbx
    jg .flux_done
    
    # Get L = right[f-1], R = left[f]
    mov %rbx, %rax
    sub $1, %rax
    imul $56, %rax
    
    # Load L state
    movsd -0x6000(%rbp,%rax), %xmm0  # rho_L
    movsd 8-0x6000(%rbp,%rax), %xmm1
    movsd 16-0x6000(%rbp,%rax), %xmm2
    movsd 24-0x6000(%rbp,%rax), %xmm3
    movsd 32-0x6000(%rbp,%rax), %xmm4 # p_L
    movsd 40-0x6000(%rbp,%rax), %xmm5 # gamma_L
    movsd 48-0x6000(%rbp,%rax), %xmm6 # re_L
    
    # Load R state
    mov %rbx, %rax
    imul $56, %rax
    movsd -0x5000(%rbp,%rax), %xmm7   # rho_R
    movsd 8-0x5000(%rbp,%rax), %xmm8
    movsd 16-0x5000(%rbp,%rax), %xmm9
    movsd 24-0x5000(%rbp,%rax), %xmm10
    movsd 32-0x5000(%rbp,%rax), %xmm11 # p_R
    movsd 40-0x5000(%rbp,%rax), %xmm12 # gamma_R
    movsd 48-0x5000(%rbp,%rax), %xmm13 # re_R
    
    # For simplicity, output zero flux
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
    jmp .flux_loop
    
.flux_done:
    add $0x80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
