.section .rodata
.align 8
const_13_12:   .double 1.0833333333333333
const_1_4:     .double 0.25
const_1:       .double 1.0
const_2:       .double 2.0
const_3:       .double 3.0
const_4:       .double 4.0
const_5:       .double 5.0
const_6:       .double 6.0
const_7:       .double 7.0
const_11:      .double 11.0
const_1e_36:   .double 1.0e-36
const_d1:      .double 0.1
const_d2:      .double 0.6
const_d3:      .double 0.3
const_d1_left: .double 0.3
const_d3_left: .double 0.1

.text
.globl spark_weno
.align 16
spark_weno:
    # Arguments (System V AMD64 ABI):
    # rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $280, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = flat
    mov %rcx, %r15              # r15 = qm (corrected from r8)
    mov %r8, %r10               # r10 = qp (corrected from r9)
    movsd %xmm0, -48(%rbp)      # smalldens
    movsd %xmm1, -56(%rbp)      # smallpres
    
    xor %rbx, %rbx              # rbx = i
.Louter_loop:
    cmp %rbx, %r12
    jge .Ldone_all
    
    # Load flat[i]
    mov %rbx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm14  # xmm14 = f
    
    xor %r11, %r11              # r11 = v
.Linner_loop:
    cmp $7, %r11
    jge .Linner_done
    
    # Base offset: (7*i + v)*8
    mov %rbx, %rax
    imul $7, %rax
    add %r11, %rax
    shl $3, %rax                # rax = base offset
    
    # Load s0, s1, s2, s3, s4 with offsets 0, 56, 112, 168, 224
    movsd (%r13, %rax), %xmm0       # s0
    movsd 56(%r13, %rax), %xmm1     # s1
    movsd 112(%r13, %rax), %xmm2    # s2
    movsd 168(%r13, %rax), %xmm3    # s3
    movsd 224(%r13, %rax), %xmm4    # s4
    
    # Save base offset and values for later
    mov %rax, -64(%rbp)
    movsd %xmm0, -72(%rbp)
    movsd %xmm1, -80(%rbp)
    movsd %xmm2, -88(%rbp)
    movsd %xmm3, -96(%rbp)
    movsd %xmm4, -104(%rbp)
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd const_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6          # 2*s1
    movsd %xmm0, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm2, %xmm7          # s0-2*s1+s2
    movsd %xmm7, %xmm6
    mulsd %xmm7, %xmm6          # squared
    mulsd const_13_12(%rip), %xmm6
    
    movsd const_4(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7          # 4*s1
    movsd %xmm0, %xmm5
    subsd %xmm7, %xmm5          # s0-4*s1
    movsd const_3(%rip), %xmm7
    mulsd %xmm2, %xmm7          # 3*s2
    addsd %xmm7, %xmm5          # s0-4*s1+3*s2
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -112(%rbp)     # b1
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd const_2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm3, %xmm7
    movsd %xmm7, %xmm6
    mulsd %xmm7, %xmm6
    mulsd const_13_12(%rip), %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -120(%rbp)     # b2
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd const_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm2, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm6
    mulsd %xmm7, %xmm6
    mulsd const_13_12(%rip), %xmm6
    
    movsd const_3(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7          # 3*s2
    movsd const_4(%rip), %xmm5
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8          # 4*s3
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm5
    mulsd %xmm7, %xmm5
    mulsd const_1_4(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)     # b3
    
    # Compute tau = |b1 - b3|
    movsd -112(%rbp), %xmm5
    movsd -128(%rbp), %xmm6
    subsd %xmm6, %xmm5
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)     # tau
    
    # Compute ck = 1 + tau/(bk + 1e-36)
    movsd const_1e_36(%rip), %xmm7
    movsd const_1(%rip), %xmm8
    
    movsd -112(%rbp), %xmm5     # b1
    addsd %xmm7, %xmm5
    movsd -136(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -144(%rbp)     # c1
    
    movsd -120(%rbp), %xmm5     # b2
    addsd %xmm7, %xmm5
    movsd -136(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -152(%rbp)     # c2
    
    movsd -128(%rbp), %xmm5     # b3
    addsd %xmm7, %xmm5
    movsd -136(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -160(%rbp)     # c3
    
    # Right face weights: ak = dk*ck with (d1,d2,d3)=(0.1,0.6,0.3)
    movsd const_d1(%rip), %xmm5
    movsd -144(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -168(%rbp)     # a1
    
    movsd const_d2(%rip), %xmm5
    movsd -152(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -176(%rbp)     # a2
    
    movsd const_d3(%rip), %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -184(%rbp)     # a3
    
    # Normalize weights for right face
    movsd -168(%rbp), %xmm5
    movsd -176(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -184(%rbp), %xmm6
    addsd %xmm6, %xmm5          # sum
    
    movsd -168(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -192(%rbp)     # w1
    movsd -176(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -200(%rbp)     # w2
    movsd -184(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -208(%rbp)     # w3
    
    # Right face: r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd const_7(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd const_11(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd const_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -192(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -216(%rbp)     # term1
    
    movsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd const_5(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    movsd const_2(%rip), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    movsd const_6(%rip), %xmm5
    divsd %xmm5, %xmm6
    movsd -200(%rbp), %xmm5
    mulsd %xmm5, %xmm6
    movsd %xmm6, -224(%rbp)     # term2
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd const_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -208(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -232(%rbp)     # term3
    
    movsd -216(%rbp), %xmm5
    movsd -224(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -232(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -240(%rbp)     # r (unflattened)
    
    # Left face weights: (d1,d2,d3)=(0.3,0.6,0.1)
    movsd const_d1_left(%rip), %xmm5
    movsd -144(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -248(%rbp)     # a1_left
    
    movsd const_d2(%rip), %xmm5
    movsd -152(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -256(%rbp)     # a2_left
    
    movsd const_d3_left(%rip), %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -264(%rbp)     # a3_left
    
    # Normalize weights for left face
    movsd -248(%rbp), %xmm5
    movsd -256(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -264(%rbp), %xmm6
    addsd %xmm6, %xmm5          # sum
    
    movsd -248(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -272(%rbp)     # w1_left
    movsd -256(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -280(%rbp)     # w2_left
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -288(%rbp)     # w3_left
    
    # Left face: l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6
    movsd %xmm0, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd const_5(%rip), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm6
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    movsd const_6(%rip), %xmm5
    divsd %xmm5, %xmm6
    movsd -272(%rbp), %xmm5
    mulsd %xmm5, %xmm6
    movsd %xmm6, -296(%rbp)     # l_term1
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd const_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd const_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -280(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd -296(%rbp), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -304(%rbp)     # l_term1+term2
    
    movsd const_11(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_7(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd const_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -288(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd -304(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, -312(%rbp)     # l (complete)
    
    # Apply flattening: r <- f*r + (1-f)*s2, l <- f*l + (1-f)*s2
    movsd -240(%rbp), %xmm5     # r
    movsd %xmm14, %xmm6         # f
    movsd const_1(%rip), %xmm7
    subsd %xmm6, %xmm7          # 1-f
    movsd -88(%rbp), %xmm8      # s2
    mulsd %xmm7, %xmm8
    mulsd %xmm6, %xmm5
    addsd %xmm8, %xmm5
    movsd %xmm5, -240(%rbp)
    
    movsd -312(%rbp), %xmm5     # l
    movsd %xmm14, %xmm6         # f
    movsd const_1(%rip), %xmm7
    subsd %xmm6, %xmm7          # 1-f
    movsd -88(%rbp), %xmm8      # s2
    mulsd %xmm7, %xmm8
    mulsd %xmm6, %xmm5
    addsd %xmm8, %xmm5
    movsd %xmm5, -312(%rbp)
    
    # Monotonicity constraint: if (r-s2)*(s2-l) <= 0: r = l = s2
    movsd -240(%rbp), %xmm5     # r
    movsd -88(%rbp), %xmm6      # s2
    subsd %xmm6, %xmm5          # r - s2
    
    movsd -88(%rbp), %xmm6      # s2
    movsd -312(%rbp), %xmm7     # l
    subsd %xmm7, %xmm6          # s2 - l
    
    mulsd %xmm6, %xmm5          # (r-s2) * (s2-l)
    
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    ja .Lmono_skip
    
    movsd -88(%rbp), %xmm5
    movsd %xmm5, -240(%rbp)
    movsd %xmm5, -312(%rbp)
    
.Lmono_skip:
    # Store qp[7*i+v] and qm[7*i+v]
    mov -64(%rbp), %rax
    movsd -240(%rbp), %xmm5
    movsd %xmm5, (%r10, %rax)   # qp[7*i+v]
    
    movsd -312(%rbp), %xmm5
    movsd %xmm5, (%r15, %rax)   # qm[7*i+v]
    
    inc %r11
    jmp .Linner_loop
    
.Linner_done:
    # Clamp density and pressure
    mov %rbx, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd -48(%rbp), %xmm5      # smalldens
    movsd (%r15, %rax), %xmm6   # qm density
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r15, %rax)
    
    movsd -56(%rbp), %xmm5      # smallpres
    movsd 32(%r15, %rax), %xmm6 # qm pressure (var 4, offset 4*8=32)
    maxsd %xmm5, %xmm6
    movsd %xmm6, 32(%r15, %rax)
    
    movsd -48(%rbp), %xmm5      # smalldens
    movsd (%r10, %rax), %xmm6   # qp density
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r10, %rax)
    
    movsd -56(%rbp), %xmm5      # smallpres
    movsd 32(%r10, %rax), %xmm6 # qp pressure
    maxsd %xmm5, %xmm6
    movsd %xmm6, 32(%r10, %rax)
    
    inc %rbx
    jmp .Louter_loop
    
.Ldone_all:
    add $280, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
