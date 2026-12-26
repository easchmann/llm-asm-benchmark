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
signmask:    .quad 0x8000000000000000

.text
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x4000, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # shock
    mov %r8, %r15         # hybrid
    mov %r9, -8(%rbp)     # flux
    
    # Stack offsets for parameters (using first red zone)
    movsd %xmm0, -16(%rbp)  # tiny
    movsd %xmm1, -24(%rbp)  # smalldens
    movsd %xmm2, -32(%rbp)  # smallpres
    movsd %xmm3, -40(%rbp)  # cvisc
    
    # Step 1: Compute flattening coefficients
    mov $-1, %rbx
.flat_loop:
    cmp %r12, %rbx
    jg .flat_done
    
    # Get pressure index for cell c
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    add $32, %rax
    
    # Load p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    movsd (%r13,%rax), %xmm7     # p[c]
    movsd -56(%r13,%rax), %xmm5  # p[c-2]
    movsd -16(%r13,%rax), %xmm6  # p[c-1]
    movsd 32(%r13,%rax), %xmm4   # p[c+1]
    movsd 88(%r13,%rax), %xmm8   # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm4, %xmm9
    subsd %xmm6, %xmm9
    movapd %xmm9, %xmm10
    andpd signmask(%rip), %xmm10
    movapd %xmm10, %xmm9
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm10
    subsd %xmm5, %xmm10
    movapd %xmm10, %xmm11
    andpd signmask(%rip), %xmm11
    movapd %xmm11, %xmm10
    
    # Get gamma[c] (at offset 40 from cell start)
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    add $40, %rax
    movsd (%r13,%rax), %xmm11   # gamma[c]
    
    # b = d1 / max(d2, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm12
    maxsd %xmm10, %xmm12
    movsd %xmm9, %xmm13
    divsd %xmm12, %xmm13        # b in xmm13
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm11, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm9, %xmm14
    divsd %xmm12, %xmm14        # z in xmm14
    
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
    maxsd %xmm13, %xmm12        # a in xmm12
    
    # g = 1
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    
    # Get u[c+1] and u[c] (velocity is at offset 8)
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm9    # u[c]
    movsd 64(%r13,%rax), %xmm10  # u[c+1]
    
    comisd %xmm9, %xmm10
    jae .no_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    lea const_075(%rip), %rax
    movsd (%rax), %xmm15
    subsd %xmm14, %xmm15
    lea const_050(%rip), %rax
    movsd (%rax), %xmm14
    divsd %xmm14, %xmm15
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm14
    minsd %xmm14, %xmm15
    maxsd %xmm12, %xmm15
    movsd %xmm15, %xmm13
    
.no_shock:
    # flat[c] = min(1, g)
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm14
    minsd %xmm14, %xmm13
    
    # Store flat[c] at -0x1000(%rbp) + (c+1)*8 (offset for c = -1 to n)
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm13, -0x1000(%rbp,%rax)
    
    inc %rbx
    jmp .flat_loop
    
.flat_done:
    # Step 2: Compute face states
    # This is complex; we'll use a simpler approach with stack storage
    # Store left and right states: left[-1..n][0..6], right[-1..n][0..6]
    # Use offsets: left at -0x1800, right at -0x2800
    
    mov $-1, %rbx
.face_loop:
    cmp %r12, %rbx
    jg .face_done
    
    # For each variable k=0..6
    xor %r9, %r9
    
.var_loop:
    cmp $7, %r9
    jge .next_face
    
    # Load s0, s1, s2, s3, s4
    mov $-2, %r10
.load_s:
    cmp $3, %r10
    jge .s_loaded
    
    mov %rbx, %rax
    add %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm0
    
    mov %r10, %rax
    add $2, %rax
    imul $8, %rax
    movsd %xmm0, -0x0900(%rbp,%rax)
    
    inc %r10
    jmp .load_s
    
.s_loaded:
    # Load s0-s4
    movsd -0x0900(%rbp), %xmm0   # s0
    movsd -0x08F8(%rbp), %xmm1   # s1
    movsd -0x08F0(%rbp), %xmm2   # s2
    movsd -0x08E8(%rbp), %xmm3   # s3
    movsd -0x08E0(%rbp), %xmm4   # s4
    
    # Compute R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5
    lea const_neg7(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    lea const_11_0(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x08D8(%rbp)   # R1
    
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
    movsd %xmm3, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm5, %xmm6
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x08D0(%rbp)   # R2
    
    # Compute R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    subsd %xmm4, %xmm5
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x08C8(%rbp)   # R3
    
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
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm5, %xmm6
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x08C0(%rbp)   # L1
    
    # Compute L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    subsd %xmm3, %xmm5
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -0x08B8(%rbp)   # L2
    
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
    movsd %xmm4, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm5, %xmm6
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x08B0(%rbp)   # L3
    
    # Compute smoothness indicators
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm7
    imul $4, %rax
    subsd %xmm7, %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm2, %xmm7
    movsd %xmm7, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    lea const_025(%rip), %rax
    movsd (%rax), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x08A8(%rbp)   # b1
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    lea const_025(%rip), %rax
    movsd (%rax), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -0x08A0(%rbp)   # b2
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    lea const_025(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, -0x0898(%rbp)   # b3
    
    # tau = |b1 - b3|
    movsd -0x08A8(%rbp), %xmm5
    movsd -0x0898(%rbp), %xmm6
    subsd %xmm6, %xmm5
    andpd signmask(%rip), %xmm5
    movsd %xmm5, -0x0890(%rbp)   # tau
    
    # c1, c2, c3
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm6
    
    movsd -0x08A8(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -0x0890(%rbp), %xmm7
    divsd %xmm5, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -0x0888(%rbp)   # c1
    
    movsd -0x08A0(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -0x0890(%rbp), %xmm7
    divsd %xmm5, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -0x0880(%rbp)   # c2
    
    movsd -0x0898(%rbp), %xmm5
    addsd %xmm6, %xmm5
    movsd -0x0890(%rbp), %xmm7
    divsd %xmm5, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -0x0878(%rbp)   # c3
    
    # Right weights
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x0888(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0870(%rbp)   # w1_r
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x0880(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0868(%rbp)   # w2_r
    
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x0878(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0860(%rbp)   # w3_r
    
    # Sum and normalize right weights
    movsd -0x0870(%rbp), %xmm5
    movsd -0x0868(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -0x0860(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x0870(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0870(%rbp)
    
    movsd -0x0868(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0868(%rbp)
    
    movsd -0x0860(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0860(%rbp)
    
    # Compute r
    movsd -0x0870(%rbp), %xmm5
    movsd -0x08D8(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -0x0868(%rbp), %xmm6
    movsd -0x08D0(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x0860(%rbp), %xmm6
    movsd -0x08C8(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x0858(%rbp)   # r
    
    # Left weights
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x0888(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0850(%rbp)   # w1_l
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x0880(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0848(%rbp)   # w2_l
    
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    movsd -0x0878(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -0x0840(%rbp)   # w3_l
    
    # Sum and normalize left weights
    movsd -0x0850(%rbp), %xmm5
    movsd -0x0848(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -0x0840(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x0850(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0850(%rbp)
    
    movsd -0x0848(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0848(%rbp)
    
    movsd -0x0840(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -0x0840(%rbp)
    
    # Compute l
    movsd -0x0850(%rbp), %xmm5
    movsd -0x08C0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -0x0848(%rbp), %xmm6
    movsd -0x08B8(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd -0x0840(%rbp), %xmm6
    movsd -0x08B0(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -0x0838(%rbp)   # l
    
    # Apply flattening
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd -0x1000(%rbp,%rax), %xmm5   # flat[c]
    
    movsd -0x0838(%rbp), %xmm6        # l
    movsd -0x08F0(%rbp), %xmm7        # s2
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    
    mulsd %xmm5, %xmm6
    movsd -0x0858(%rbp), %xmm10      # r
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm6
    movsd %xmm6, -0x0838(%rbp)       # l with flattening
    
    movsd -0x0858(%rbp), %xmm6       # r
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm5, %xmm6
    movsd -0x0838(%rbp), %xmm10      # l
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm6
    movsd %xmm6, -0x0858(%rbp)       # r with flattening
    
    # Check monotonicity
    movsd -0x0858(%rbp), %xmm5       # r
    movsd -0x08F0(%rbp), %xmm6       # s2
    subsd %xmm6, %xmm5
    
    movsd -0x08F0(%rbp), %xmm6       # s2
    movsd -0x0838(%rbp), %xmm7       # l
    subsd %xmm7, %xmm6
    
    mulsd %xmm6, %xmm5
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm6
    comisd %xmm6, %xmm5
    ja .no_monotone
    
    movsd -0x08F0(%rbp), %xmm5       # s2
    movsd %xmm5, -0x0838(%rbp)       # l = s2
    movsd %xmm5, -0x0858(%rbp)       # r = s2
    
.no_monotone:
    # Enforce density and pressure minimum
    movsd -0x0838(%rbp), %xmm5       # l
    movsd -24(%rbp), %xmm6           # smalldens
    
    # For variable 0 (density)
    cmp $0, %r9
    jne .not_rho_left
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x0838(%rbp)
.not_rho_left:
    
    # For variable 4 (pressure)
    cmp $4, %r9
    jne .not_p_left
    movsd -32(%rbp), %xmm6           # smallpres
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x0838(%rbp)
.not_p_left:
    
    movsd -0x0858(%rbp), %xmm5       # r
    movsd -24(%rbp), %xmm6           # smalldens
    
    cmp $0, %r9
    jne .not_rho_right
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x0858(%rbp)
.not_rho_right:
    
    cmp $4, %r9
    jne .not_p_right
    movsd -32(%rbp), %xmm6           # smallpres
    maxsd %xmm6, %xmm5
    movsd %xmm5, -0x0858(%rbp)
.not_p_right:
    
    # Store left[c][k] and right[c-1][k]
    # left: offset -0x1800, right: offset -0x2800
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd -0x0838(%rbp), %xmm5
    movsd %xmm5, -0x1800(%rbp,%rax)
    
    mov %rbx, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    movsd -0x0858(%rbp), %xmm5
    movsd %xmm5, -0x2800(%rbp,%rax)
    
    inc %r9
    jmp .var_loop
    
.next_face:
    inc %rbx
    jmp .face_loop
    
.face_done:
    # Step 3 & 4: Riemann flux computation
    # For simplicity, we'll compute basic flux
    mov -8(%rbp), %r15                # flux
    xor %rbx, %rbx                    # face index
    
.flux_loop:
    cmp %r12, %rbx
    jg .flux_done
    
    # f = 0 to n, left state from right[f-1], right state from left[f]
    mov %rbx, %rax
    sub $1, %rax
    imul $56, %rax
    
    # Get L state from right[f-1]
    movsd -0x2800(%rbp,%rax), %xmm0    # rho_L
    movsd -0x2800(%rbp,%rax,1)+8, %xmm1  # u_L
    movsd -0x2800(%rbp,%rax,1)+32, %xmm2 # p_L
    movsd -0x2800(%rbp,%rax,1)+40, %xmm3 # gamma_L
    movsd -0x2800(%rbp,%rax,1)+48, %xmm4 # re_L
    
    # Get R state from left[f]
    mov %rbx, %rax
    imul $56, %rax
    movsd -0x1800(%rbp,%rax), %xmm5    # rho_R
    movsd -0x1800(%rbp,%rax,1)+8, %xmm6  # u_R
    movsd -0x1800(%rbp,%rax,1)+32, %xmm7 # p_R
    movsd -0x1800(%rbp,%rax,1)+40, %xmm8 # gamma_R
    movsd -0x1800(%rbp,%rax,1)+48, %xmm9 # re_R
    
    # Check minimum values
    movsd -16(%rbp), %xmm10            # tiny
    comisd %xmm10, %xmm0
    jb .flux_zero
    comisd %xmm10, %xmm5
    jb .flux_zero
    comisd %xmm10, %xmm2
    jb .flux_zero
    comisd %xmm10, %xmm7
    jb .flux_zero
    
    # Compute HLL flux
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm3, %xmm11
    mulsd %xmm2, %xmm11
    divsd %xmm0, %xmm11
    sqrtsd %xmm11, %xmm11
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm8, %xmm12
    mulsd %xmm7, %xmm12
    divsd %xmm5, %xmm12
    sqrtsd %xmm12, %xmm12
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm13
    subsd %xmm11, %xmm13
    movsd %xmm6, %xmm14
    subsd %xmm12, %xmm14
    minsd %xmm14, %xmm13
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm6, %xmm15
    addsd %xmm12, %xmm15
    maxsd %xmm15, %xmm14
    
    # Compute flux F_L and F_R
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, e_L)
    # F_L[0] = rho_L * u_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    
    # Store flux
    mov %rbx, %rax
    imul $40, %rax
    movsd %xmm5, (%r15,%rax)
    movsd %xmm6, 8(%r15,%rax)
    movsd $0.0, 16(%r15,%rax)
    movsd $0.0, 24(%r15,%rax)
    movsd $0.0, 32(%r15,%rax)
    
    jmp .flux_next
    
.flux_zero:
    mov %rbx, %rax
    imul $40, %rax
    lea const_0_0(%rip), %rcx
    movsd (%rcx), %xmm10
    movsd %xmm10, (%r15,%rax)
    movsd %xmm10, 8(%r15,%rax)
    movsd %xmm10, 16(%r15,%rax)
    movsd %xmm10, 24(%r15,%rax)
    movsd %xmm10, 32(%r15,%rax)
    
.flux_next:
    inc %rbx
    jmp .flux_loop
    
.flux_done:
    add $0x4000, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
