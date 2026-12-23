.text
.globl spark_weno

spark_weno:
    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
    # xmm0 = smalldens, xmm1 = smallpres
    
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Save parameters on stack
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
    
    # Load stencil: s0, s1, s2, s3, s4
    mov -16(%rbp), %rsi     # q pointer
    
    # Calculate indices: q[7*i+v], q[7*i+7+v], q[7*i+14+v], q[7*i+21+v], q[7*i+28+v]
    mov %r9, %rax
    imul $7, %rax           # 7*i
    add %r10, %rax          # 7*i + v
    
    movsd (%rsi, %rax, 1), %xmm0       # s0
    movsd 56(%rsi, %rax, 1), %xmm1     # s1 (offset +7*8)
    movsd 112(%rsi, %rax, 1), %xmm2    # s2 (offset +14*8)
    movsd 168(%rsi, %rax, 1), %xmm3    # s3 (offset +21*8)
    movsd 224(%rsi, %rax, 1), %xmm4    # s4 (offset +28*8)
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5             # s0 - 2*s1 + s2
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm5             # square
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_3(%rip), %xmm7
    addsd %xmm7, %xmm6             # s0 - 4*s1 + 3*s2
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm6             # square
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5             # b1
    movsd %xmm5, -80(%rbp)
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_2(%rip), %xmm6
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
    movsd %xmm5, -88(%rbp)
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5             # s2 - 2*s3 + s4
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm2, %xmm6
    mulsd .LC_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6             # 3*s2 - 4*s3 + s4
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm6
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5             # b3
    movsd %xmm5, -96(%rbp)
    
    # tau = |b1 - b3|
    movsd -80(%rbp), %xmm5
    movsd -96(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    pand .LC_abs_mask(%rip), %xmm6
    movsd %xmm6, -104(%rbp)
    
    # Compute c1, c2, c3: ck = 1 + tau/(bk + eps)
    movsd .LC_1e36(%rip), %xmm7
    movsd .LC_1(%rip), %xmm8
    
    movsd -80(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -112(%rbp)        # c1
    
    movsd -88(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -120(%rbp)        # c2
    
    movsd -96(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, -128(%rbp)        # c3
    
    # Right face weights: d = (0.1, 0.6, 0.3)
    movsd .LC_0p1(%rip), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -136(%rbp)        # a1_right
    
    movsd .LC_0p6(%rip), %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -144(%rbp)        # a2_right
    
    movsd .LC_0p3(%rip), %xmm5
    movsd -128(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -152(%rbp)        # a3_right
    
    movsd -136(%rbp), %xmm5
    addsd -144(%rbp), %xmm5
    addsd -152(%rbp), %xmm5
    movsd %xmm5, -160(%rbp)        # sum_right
    
    # Right stencil values
    # (2*s0-7*s1+11*s2)/6
    movsd %xmm0, %xmm5
    mulsd .LC_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -168(%rbp)
    
    # (-s1+5*s2+2*s3)/6
    movsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6             # -s1
    movsd %xmm2, %xmm5
    mulsd .LC_5(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd .LC_2(%rip), %xmm5
    addsd %xmm5, %xmm6
    mulsd .LC_1_6(%rip), %xmm6
    movsd %xmm6, -176(%rbp)
    
    # (2*s2+5*s3-s4)/6
    movsd %xmm2, %xmm5
    mulsd .LC_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -184(%rbp)
    
    # Compute right face: r = w1*stencil1 + w2*stencil2 + w3*stencil3
    movsd -160(%rbp), %xmm7
    
    movsd -136(%rbp), %xmm5
    divsd %xmm7, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -192(%rbp)
    
    movsd -144(%rbp), %xmm5
    divsd %xmm7, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -192(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -192(%rbp)
    
    movsd -152(%rbp), %xmm5
    divsd %xmm7, %xmm5
    movsd -184(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -192(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -192(%rbp)
    
    # Left face weights: d = (0.3, 0.6, 0.1)
    movsd .LC_0p3(%rip), %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -136(%rbp)
    
    movsd .LC_0p6(%rip), %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -144(%rbp)
    
    movsd .LC_0p1(%rip), %xmm5
    movsd -128(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -152(%rbp)
    
    movsd -136(%rbp), %xmm5
    addsd -144(%rbp), %xmm5
    addsd -152(%rbp), %xmm5
    movsd %xmm5, -160(%rbp)
    
    # Left stencil values
    # (-s0+5*s1+2*s2)/6
    movsd %xmm0, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm1, %xmm5
    mulsd .LC_5(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd .LC_2(%rip), %xmm5
    addsd %xmm5, %xmm6
    mulsd .LC_1_6(%rip), %xmm6
    movsd %xmm6, -168(%rbp)
    
    # (2*s1+5*s2-s3)/6
    movsd %xmm1, %xmm5
    mulsd .LC_2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -176(%rbp)
    
    # (11*s2-7*s3+2*s4)/6
    movsd %xmm2, %xmm5
    mulsd .LC_11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1_6(%rip), %xmm5
    movsd %xmm5, -184(%rbp)
    
    # Compute left face: l = w1*stencil1 + w2*stencil2 + w3*stencil3
    movsd -160(%rbp), %xmm7
    
    movsd -136(%rbp), %xmm5
    divsd %xmm7, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -200(%rbp)
    
    movsd -144(%rbp), %xmm5
    divsd %xmm7, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -200(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -200(%rbp)
    
    movsd -152(%rbp), %xmm5
    divsd %xmm7, %xmm5
    movsd -184(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -200(%rbp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, -200(%rbp)
    
    # Apply flattening: r <- f*r + (1-f)*s2
    movsd .LC_1(%rip), %xmm5
    subsd %xmm15, %xmm5            # 1 - f
    
    movsd -192(%rbp), %xmm6
    mulsd %xmm15, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -192(%rbp)
    
    movsd -200(%rbp), %xmm6
    mulsd %xmm15, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -200(%rbp)
    
    # Apply limiter: if (r-s2)*(s2-l) <= 0: r <- s2; l <- s2
    movsd -192(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    movsd -200(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm5
    
    # Check if product <= 0
    xorpd %xmm6, %xmm6
    cmpsd $2, %xmm5, %xmm6
    
    # Extract mask bit
    movmskpd %xmm6, %eax
    test $1, %eax
    je .Lskip_limiter
    
    # Condition is true, set r and l to s2
    movsd %xmm2, -192(%rbp)
    movsd %xmm2, -200(%rbp)
    
.Lskip_limiter:
    # Store to output arrays
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    
    mov -40(%rbp), %rdi             # qp
    mov -32(%rbp), %rsi             # qm
    
    movsd -192(%rbp), %xmm5
    movsd %xmm5, (%rdi, %rax, 8)
    
    movsd -200(%rbp), %xmm5
    movsd %xmm5, (%rsi, %rax, 8)
    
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
    mov %r9, %rax
    imul $7, %rax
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
    add $256, %rsp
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
.LC_13_12: .double 1.08333333333333333
.LC_0p1: .double 0.1
.LC_0p3: .double 0.3
.LC_0p6: .double 0.6
.LC_1e36: .double 1.0e-36
.LC_abs_mask: .quad 0x7fffffffffffffff
