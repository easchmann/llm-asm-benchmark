.text
.globl spark_weno

spark_weno:
    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = q, rdx = flat
    # xmm0 = smalldens, xmm1 = smallpres
    # rcx = qm, r8 = qp
    
    push %rbp
    mov %rsp, %rbp
    sub $288, %rsp          # Allocate stack (must be 16-byte aligned after push)
    
    # Save parameters
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # q
    mov %rdx, -24(%rbp)     # flat
    mov %rcx, -32(%rbp)     # qm
    mov %r8, -40(%rbp)      # qp
    movsd %xmm0, -48(%rbp)  # smalldens
    movsd %xmm1, -56(%rbp)  # smallpres
    
    xor %r9, %r9            # i = 0
    
.L_cell_loop:
    mov -8(%rbp), %r10
    cmp %r10, %r9
    jge .L_done
    
    # Get flat[i]
    mov -24(%rbp), %rax
    movsd (%rax, %r9, 8), %xmm15   # flat[i]
    
    xor %r10, %r10          # v = 0
    
.L_var_loop:
    cmp $7, %r10
    jge .L_next_cell
    
    # Load stencil: s0, s1, s2, s3, s4 from cells i-2 to i+2
    mov -16(%rbp), %rsi     # q pointer
    mov %r9, %rax
    imul $7, %rax           # 7*i
    add %r10, %rax          # 7*i + v
    
    # Load from: 7*i, 7*(i+1), 7*(i+2), 7*(i+3), 7*(i+4)
    movsd (%rsi, %rax, 1), %xmm0       # s0
    movsd 56(%rsi, %rax, 1), %xmm1     # s1 (offset +7*8)
    movsd 112(%rsi, %rax, 1), %xmm2    # s2 (offset +14*8)
    movsd 168(%rsi, %rax, 1), %xmm3    # s3 (offset +21*8)
    movsd 224(%rsi, %rax, 1), %xmm4    # s4 (offset +28*8)
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6             # 2*s1
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5             # s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm5             # square
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd .LC_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    movsd .LC_3(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6             # s0 - 4*s1 + 3*s2
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm6             # square
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5             # b1
    movsd %xmm5, -64(%rbp)
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6             # 2*s2
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5             # s1 - 2*s2 + s3
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6             # s1 - s3
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm6
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5             # b2
    movsd %xmm5, -72(%rbp)
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6             # 2*s3
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5             # s2 - 2*s3 + s4
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm2, %xmm6
    movsd .LC_3(%rip), %xmm8
    mulsd %xmm8, %xmm6
    movsd %xmm3, %xmm7
    movsd .LC_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6             # 3*s2 - 4*s3 + s4
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm6
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5             # b3
    movsd %xmm5, -80(%rbp)
    
    # tau = |b1 - b3|
    movsd -64(%rbp), %xmm5
    movsd -80(%rbp), %xmm6
    subsd %xmm6, %xmm5
    # Take absolute value
    movsd .LC_abs_mask(%rip), %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -88(%rbp)
    
    # Compute c1, c2, c3: ck = 1 + tau/(bk + eps)
    movsd .LC_1e36(%rip), %xmm7
    movsd .LC_1(%rip), %xmm8
    movsd -88(%rbp), %xmm9          # tau
    
    movsd -64(%rbp), %xmm5          # b1
    addsd %xmm7, %xmm5
    movsd %xmm9, %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -96(%rbp)          # c1
    
    movsd -72(%rbp), %xmm5          # b2
    addsd %xmm7, %xmm5
    movsd %xmm9, %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -104(%rbp)         # c2
    
    movsd -80(%rbp), %xmm5          # b3
    addsd %xmm7, %xmm5
    movsd %xmm9, %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -112(%rbp)         # c3
    
    # Right face: d = (0.1, 0.6, 0.3)
    movsd .LC_0p1(%rip), %xmm5
    movsd -96(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -120(%rbp)         # a1_r
    
    movsd .LC_0p6(%rip), %xmm5
    movsd -104(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)         # a2_r
    
    movsd .LC_0p3(%rip), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -136(%rbp)         # a3_r
    
    movsd -120(%rbp), %xmm5
    addsd -128(%rbp), %xmm5
    addsd -136(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)         # sum_r
    
    # Right stencil: (2*s0-7*s1+11*s2)/6, (-s1+5*s2+2*s3)/6, (2*s2+5*s3-s4)/6
    movsd %xmm0, %xmm5
    addsd %xmm5, %xmm5             # 2*s0
    movsd %xmm1, %xmm6
    movsd .LC_7(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd .LC_11(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -152(%rbp)         # right stencil 1
    
    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5             # -s1
    movsd %xmm2, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6             # 2*s3
    addsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -160(%rbp)         # right stencil 2
    
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5             # 2*s2
    movsd %xmm3, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -168(%rbp)         # right stencil 3
    
    # Right face combination: r = w1*s1 + w2*s2 + w3*s3
    movsd -144(%rbp), %xmm7
    
    movsd -120(%rbp), %xmm5         # a1_r
    divsd %xmm7, %xmm5
    movsd -152(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -176(%rbp)         # w1*s1
    
    movsd -128(%rbp), %xmm5         # a2_r
    divsd %xmm7, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -176(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -176(%rbp)         # add w2*s2
    
    movsd -136(%rbp), %xmm5         # a3_r
    divsd %xmm7, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -176(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -176(%rbp)         # r = w1*s1 + w2*s2 + w3*s3
    
    # Left face: d = (0.3, 0.6, 0.1)
    movsd .LC_0p3(%rip), %xmm5
    movsd -96(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -120(%rbp)         # a1_l
    
    movsd .LC_0p6(%rip), %xmm5
    movsd -104(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)         # a2_l
    
    movsd .LC_0p1(%rip), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -136(%rbp)         # a3_l
    
    movsd -120(%rbp), %xmm5
    addsd -128(%rbp), %xmm5
    addsd -136(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)         # sum_l
    
    # Left stencil: (-s0+5*s1+2*s2)/6, (2*s1+5*s2-s3)/6, (11*s2-7*s3+2*s4)/6
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5             # -s0
    movsd %xmm1, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6             # 2*s2
    addsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -152(%rbp)         # left stencil 1
    
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5             # 2*s1
    movsd %xmm2, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -160(%rbp)         # left stencil 2
    
    movsd %xmm2, %xmm5
    movsd .LC_11(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    movsd .LC_7(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm6             # 2*s4
    addsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -168(%rbp)         # left stencil 3
    
    # Left face combination: l = w1*s1 + w2*s2 + w3*s3
    movsd -144(%rbp), %xmm7
    
    movsd -120(%rbp), %xmm5         # a1_l
    divsd %xmm7, %xmm5
    movsd -152(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -184(%rbp)         # w1*s1
    
    movsd -128(%rbp), %xmm5         # a2_l
    divsd %xmm7, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -184(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -184(%rbp)         # add w2*s2
    
    movsd -136(%rbp), %xmm5         # a3_l
    divsd %xmm7, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -184(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -184(%rbp)         # l = w1*s1 + w2*s2 + w3*s3
    
    # Apply flattening: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd .LC_1(%rip), %xmm5
    subsd %xmm15, %xmm5             # 1 - f
    
    movsd -176(%rbp), %xmm6
    mulsd %xmm15, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -176(%rbp)
    
    movsd -184(%rbp), %xmm6
    mulsd %xmm15, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -184(%rbp)
    
    # Apply limiter: if (r-s2)*(s2-l) <= 0: r = l = s2
    movsd -176(%rbp), %xmm5
    subsd %xmm2, %xmm5             # r - s2
    movsd %xmm2, %xmm6
    movsd -184(%rbp), %xmm7
    subsd %xmm7, %xmm6             # s2 - l
    mulsd %xmm6, %xmm5             # (r - s2) * (s2 - l)
    
    xorpd %xmm6, %xmm6
    cmpsd $2, %xmm5, %xmm6         # Test if <= 0
    movmskpd %xmm6, %eax
    test $1, %eax
    je .Lskip_limiter
    
    # Set r = l = s2
    movsd %xmm2, -176(%rbp)
    movsd %xmm2, -184(%rbp)
    
.Lskip_limiter:
    # Store to output arrays
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    
    mov -40(%rbp), %rdi             # qp
    mov -32(%rbp), %rsi             # qm
    
    movsd -176(%rbp), %xmm5
    movsd %xmm5, (%rdi, %rax, 8)   # qp[7*i+v] = r
    
    movsd -184(%rbp), %xmm5
    movsd %xmm5, (%rsi, %rax, 8)   # qm[7*i+v] = l
    
    inc %r10
    jmp .L_var_loop
    
.L_next_cell:
    # Enforce minimum density and pressure for cell i
    mov %r9, %rax
    imul $7, %rax
    
    mov -40(%rbp), %rdi
    mov -32(%rbp), %rsi
    
    # qm[7*i] density
    movsd (%rsi, %rax, 8), %xmm5
    movsd -48(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rsi, %rax, 8)
    
    # qp[7*i] density
    movsd (%rdi, %rax, 8), %xmm5
    movsd -48(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rdi, %rax, 8)
    
    # qm[7*i+4] pressure
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm5
    movsd -56(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rsi, %rax, 8)
    
    # qp[7*i+4] pressure
    movsd (%rdi, %rax, 8), %xmm5
    movsd -56(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rdi, %rax, 8)
    
    inc %r9
    jmp .L_cell_loop
    
.L_done:
    add $288, %rsp
    pop %rbp
    ret

.section .rodata
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_5: .double 5.0
.LC_7: .double 7.0
.LC_11: .double 11.0
.LC_1_4: .double 0.25
.LC_1_6: .double 0.16666666666666666
.LC_13_12: .double 1.0833333333333333
.LC_0p1: .double 0.1
.LC_0p3: .double 0.3
.LC_0p6: .double 0.6
.LC_1e36: .double 1e-36
.LC_abs_mask: .double -0.0
