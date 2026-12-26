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
    # rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, r8=qm, r9=qp
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = flat
    mov %r8, %r15               # r15 = qm
    mov %r9, -8(%rbp)           # -8(%rbp) = qp
    movsd %xmm0, -16(%rbp)      # smalldens
    movsd %xmm1, -24(%rbp)      # smallpres
    
    xor %r10, %r10              # r10 = i
.Louter_loop:
    cmp %r10, %r12
    jge .Ldone_all
    
    # Load flat[i]
    mov %r10, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm14  # xmm14 = f
    
    xor %r11, %r11              # r11 = v
.Linner_loop:
    cmp $7, %r11
    jge .Linner_done
    
    # Base offset: (7*i + v)*8
    mov %r10, %rax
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
    mov %rax, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movsd %xmm4, -72(%rbp)
    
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
    movsd %xmm6, -80(%rbp)      # b1
    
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
    movsd %xmm6, -88(%rbp)      # b2
    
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
    movsd %xmm6, -96(%rbp)      # b3
    
    # Compute tau = |b1 - b3|
    movsd -80(%rbp), %xmm5
    movsd -96(%rbp), %xmm6
    subsd %xmm6, %xmm5
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -104(%rbp)     # tau
    
    # Compute ck = 1 + tau/(bk + 1e-36)
    movsd const_1e_36(%rip), %xmm7
    movsd const_1(%rip), %xmm8
    
    movsd -80(%rbp), %xmm5      # b1
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -112(%rbp)     # c1
    
    movsd -88(%rbp), %xmm5      # b2
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -120(%rbp)     # c2
    
    movsd -96(%rbp), %xmm5      # b3
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -128(%rbp)     # c3
    
    # Right face weights: ak = dk*ck with (d1,d2,d3)=(0.1,0.6,0.3)
    movsd const_d1(%rip), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -136(%rbp)     # a1
    
    movsd const_d2(%rip), %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -144(%rbp)     # a2
    
    movsd const_d3(%rip), %xmm5
    movsd -128(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -152(%rbp)     # a3
    
    # Normalize weights for right face
    movsd -136(%rbp), %xmm5
    movsd -144(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm6
    addsd %xmm6, %xmm5          # sum
    
    movsd -136(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -160(%rbp)     # w1
    movsd -144(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -168(%rbp)     # w2
    movsd -152(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -176(%rbp)     # w3
    
    # Right face: r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -64(%rbp), %xmm3
    movsd -72(%rbp), %xmm4
    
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
    movsd -160(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)     # term1
    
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
    movsd -168(%rbp), %xmm5
    mulsd %xmm5, %xmm6
    movsd %xmm6, -192(%rbp)     # term2
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd const_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)     # term3
    
    movsd -184(%rbp), %xmm5
    movsd -192(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -200(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -208(%rbp)     # r (unflattened)
    
    # Left face weights: (d1,d2,d3)=(0.3,0.6,0.1)
    movsd const_d1_left(%rip), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -216(%rbp)     # a1_left
    
    movsd const_d2(%rip), %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -224(%rbp)     # a2_left
    
    movsd const_d3_left(%rip), %xmm5
    movsd -128(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -232(%rbp)     # a3_left
    
    # Normalize weights for left face
    movsd -216(%rbp), %xmm5
    movsd -224(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -232(%rbp), %xmm6
    addsd %xmm6, %xmm5          # sum
    
    movsd -216(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -240(%rbp)     # w1_left
    movsd -224(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -248(%rbp)     # w2_left
    movsd -232(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -256(%rbp)     # w3_left
    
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
    movsd -240(%rbp), %xmm5
    mulsd %xmm5, %xmm6
    movsd %xmm6, -264(%rbp)     # l_term1
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd const_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd const_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd -248(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm6          # add to previous xmm6
    movsd %xmm6, -272(%rbp)     # accumulate
    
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
    movsd -256(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd -264(%rbp), %xmm6
    movsd -272(%rbp), %xmm7
    addsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, -280(%rbp)     # l
    
    # Apply flattening
    movsd -208(%rbp), %xmm5     # r
    movsd %xmm14, %xmm6         # f
    movsd const_1(%rip), %xmm7
    subsd %xmm6, %xmm7          # 1-f
    movsd -56(%rbp), %xmm8      # s2
    mulsd %xmm7, %xmm8
    mulsd %xmm6, %xmm5
    addsd %xmm8, %xmm5
    movsd %xmm5, -208(%rbp)
    
    movsd -280(%rbp), %xmm5     # l
    movsd %xmm14, %xmm6         # f
    movsd const_1(%rip), %xmm7
    subsd %xmm6, %xmm7          # 1-f
    movsd -56(%rbp), %xmm8      # s2
    mulsd %xmm7, %xmm8
    mulsd %xmm6, %xmm5
    addsd %xmm8, %xmm5
    movsd %xmm5, -280(%rbp)
    
    # Monotonicity constraint
    movsd -208(%rbp), %xmm5     # r
    movsd -56(%rbp), %xmm6      # s2
    comisd %xmm6, %xmm5
    jb .Lmono_check_l           # if r < s2, check l
    # r >= s2
    movsd -56(%rbp), %xmm6
    movsd -280(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jb .Lmono_skip              # if s2 < l, don't activate
    jmp .Lmono_activate
.Lmono_check_l:
    movsd -56(%rbp), %xmm6
    movsd -280(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jae .Lmono_skip             # if s2 >= l, don't activate
.Lmono_activate:
    movsd -56(%rbp), %xmm5
    movsd %xmm5, -208(%rbp)
    movsd %xmm5, -280(%rbp)
.Lmono_skip:
    
    # Store qp[7*i+v] and qm[7*i+v]
    mov -32(%rbp), %rax
    mov -8(%rbp), %rdx
    movsd -208(%rbp), %xmm5
    movsd %xmm5, (%rdx, %rax)   # qp
    
    mov %r15, %rdx
    movsd -280(%rbp), %xmm5
    movsd %xmm5, (%rdx, %rax)   # qm
    
    inc %r11
    jmp .Linner_loop
    
.Linner_done:
    # Clamp density and pressure
    mov %r10, %rax
    imul $7, %rax
    shl $3, %rax
    
    mov %r15, %rdx
    movsd (%rdx, %rax), %xmm5   # qm density
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rdx, %rax)
    
    mov %r15, %rdx
    movsd 32(%rdx, %rax), %xmm5 # qm pressure (var 4)
    movsd -24(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%rdx, %rax)
    
    mov -8(%rbp), %rdx
    movsd (%rdx, %rax), %xmm5   # qp density
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rdx, %rax)
    
    mov -8(%rbp), %rdx
    movsd 32(%rdx, %rax), %xmm5 # qp pressure
    movsd -24(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%rdx, %rax)
    
    inc %r10
    jmp .Louter_loop
    
.Ldone_all:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
