.globl spark_weno
.type spark_weno, @function
spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x100, %rsp
    
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # r8 = qm
    # r9 = qp
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    mov %rdx, %r14            # r14 = flat
    mov %r8, %r15             # r15 = qm
    mov %r9, %rbx             # rbx = qp
    
    movsd %xmm0, -0x08(%rbp)  # save smalldens
    movsd %xmm1, -0x10(%rbp)  # save smallpres
    
    xor %rcx, %rcx            # rcx = i (loop counter for cells)
    
.loop_cells:
    cmp %rcx, %r12
    jle .done
    
    # f <- flat[i]
    movsd (%r14, %rcx, 8), %xmm15  # xmm15 = f
    
    # Loop over variables v = 0..6
    xor %rdx, %rdx            # rdx = v (variable counter)
    
.loop_vars:
    cmp $7, %rdx
    jge .next_cell
    
    # Calculate base offsets for s0, s1, s2, s3, s4
    # s0 is at cell (i-2), which is index (i-2+2) = i in the padded array
    # Formula: q[7*(cell_index+2) + var]
    mov %rcx, %rax
    lea (%rax, %rax, 2), %rax  # rax = 3*i
    lea (%rax, %rax, 1), %rax  # rax = 4*i (no, we need 7*i)
    
    mov %rcx, %rax
    imul $7, %rax              # rax = 7*i
    
    # Get s0, s1, s2, s3, s4 from cells i-2 to i+2
    # Cell i-2: offset = 7*(i-2+2) + v = 7*i + v
    mov %rax, %r10
    add %rdx, %r10
    movsd (%r13, %r10, 8), %xmm0  # s0
    
    # Cell i-1: offset = 7*(i-1+2) + v = 7*(i+1) + v = 7*i + 7 + v
    mov %rax, %r10
    add $7, %r10
    add %rdx, %r10
    movsd (%r13, %r10, 8), %xmm1  # s1
    
    # Cell i: offset = 7*(i+2) + v = 7*i + 14 + v
    mov %rax, %r10
    add $14, %r10
    add %rdx, %r10
    movsd (%r13, %r10, 8), %xmm2  # s2
    
    # Cell i+1: offset = 7*(i+1+2) + v = 7*i + 21 + v
    mov %rax, %r10
    add $21, %r10
    add %rdx, %r10
    movsd (%r13, %r10, 8), %xmm3  # s3
    
    # Cell i+2: offset = 7*(i+2+2) + v = 7*i + 28 + v
    mov %rax, %r10
    add $28, %r10
    add %rdx, %r10
    movsd (%r13, %r10, 8), %xmm4  # s4
    
    # Save s0..s4 on stack for later use
    movsd %xmm0, -0x18(%rbp)  # s0
    movsd %xmm1, -0x20(%rbp)  # s1
    movsd %xmm2, -0x28(%rbp)  # s2
    movsd %xmm3, -0x30(%rbp)  # s3
    movsd %xmm4, -0x38(%rbp)  # s4
    
    # Calculate b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    
    # s0 - 2*s1 + s2
    mulsd .lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm5        # (s0 - 2*s1 + s2)^2
    
    movsd .lc_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5        # 13/12 * ...
    
    # s0 - 4*s1 + 3*s2
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .lc_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6        # (s0 - 4*s1 + 3*s2)^2
    
    movsd .lc_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5        # b1
    
    movsd %xmm5, -0x40(%rbp)  # save b1
    
    # Calculate b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd -0x20(%rbp), %xmm0  # s1
    movsd -0x28(%rbp), %xmm1  # s2
    movsd -0x30(%rbp), %xmm2  # s3
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    
    mulsd .lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    
    movsd .lc_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    subsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    movsd .lc_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5        # b2
    
    movsd %xmm5, -0x48(%rbp)  # save b2
    
    # Calculate b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd -0x28(%rbp), %xmm0  # s2
    movsd -0x30(%rbp), %xmm1  # s3
    movsd -0x38(%rbp), %xmm2  # s4
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    
    mulsd .lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    
    movsd .lc_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    mulsd .lc_3(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd .lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    
    movsd .lc_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5        # b3
    
    movsd %xmm5, -0x50(%rbp)  # save b3
    
    # tau = |b1 - b3|
    movsd -0x40(%rbp), %xmm5  # b1
    movsd -0x50(%rbp), %xmm6  # b3
    subsd %xmm6, %xmm5
    
    # Compute absolute value
    movsd .lc_abs_mask(%rip), %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -0x58(%rbp)  # save tau
    
    # Calculate c values: ck = 1 + tau / (bk + 1e-36)
    movsd .lc_1e_minus_36(%rip), %xmm6
    
    movsd -0x40(%rbp), %xmm5  # b1
    addsd %xmm6, %xmm5
    movsd -0x58(%rbp), %xmm7  # tau
    divsd %xmm5, %xmm7
    movsd .lc_1(%rip), %xmm5
    addsd %xmm7, %xmm5        # c1 = 1 + tau/(b1+1e-36)
    movsd %xmm5, -0x60(%rbp)
    
    movsd .lc_1e_minus_36(%rip), %xmm6
    movsd -0x48(%rbp), %xmm5  # b2
    addsd %xmm6, %xmm5
    movsd -0x58(%rbp), %xmm7  # tau
    divsd %xmm5, %xmm7
    movsd .lc_1(%rip), %xmm5
    addsd %xmm7, %xmm5        # c2
    movsd %xmm5, -0x68(%rbp)
    
    movsd .lc_1e_minus_36(%rip), %xmm6
    movsd -0x50(%rbp), %xmm5  # b3
    addsd %xmm6, %xmm5
    movsd -0x58(%rbp), %xmm7  # tau
    divsd %xmm5, %xmm7
    movsd .lc_1(%rip), %xmm5
    addsd %xmm7, %xmm5        # c3
    movsd %xmm5, -0x70(%rbp)
    
    # RIGHT FACE WEIGHTS: d1=0.1, d2=0.6, d3=0.3
    movsd .lc_0_1(%rip), %xmm5
    mulsd -0x60(%rbp), %xmm5  # a1 = d1*c1
    movsd %xmm5, -0x78(%rbp)
    
    movsd .lc_0_6(%rip), %xmm5
    mulsd -0x68(%rbp), %xmm5  # a2 = d2*c2
    movsd %xmm5, -0x80(%rbp)
    
    movsd .lc_0_3(%rip), %xmm5
    mulsd -0x70(%rbp), %xmm5  # a3 = d3*c3
    movsd %xmm5, -0x88(%rbp)
    
    # sum = a1 + a2 + a3
    movsd -0x78(%rbp), %xmm5
    addsd -0x80(%rbp), %xmm5
    addsd -0x88(%rbp), %xmm5
    movsd %xmm5, -0x90(%rbp)
    
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd -0x78(%rbp), %xmm5
    divsd -0x90(%rbp), %xmm5
    movsd %xmm5, -0x98(%rbp)  # w1_right
    
    movsd -0x80(%rbp), %xmm5
    divsd -0x90(%rbp), %xmm5
    movsd %xmm5, -0xa0(%rbp)  # w2_right
    
    movsd -0x88(%rbp), %xmm5
    divsd -0x90(%rbp), %xmm5
    movsd %xmm5, -0xa8(%rbp)  # w3_right
    
    # Calculate r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + w2 * (-s1 + 5*s2 + 2*s3)/6 + w3 * (2*s2 + 5*s3 - s4)/6
    movsd -0x18(%rbp), %xmm0  # s0
    movsd -0x20(%rbp), %xmm1  # s1
    movsd -0x28(%rbp), %xmm2  # s2
    movsd -0x30(%rbp), %xmm3  # s3
    movsd -0x38(%rbp), %xmm4  # s4
    
    # First stencil: (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm5
    mulsd .lc_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .lc_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .lc_6(%rip), %xmm5
    mulsd -0x98(%rbp), %xmm5  # w1_right * ...
    movsd %xmm5, -0xb0(%rbp)
    
    # Second stencil: (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd .lc_5(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd .lc_2(%rip), %xmm5
    addsd %xmm5, %xmm6
    divsd .lc_6(%rip), %xmm6
    mulsd -0xa0(%rbp), %xmm6  # w2_right * ...
    movsd %xmm6, -0xb8(%rbp)
    
    # Third stencil: (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm5
    mulsd .lc_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd .lc_6(%rip), %xmm5
    mulsd -0xa8(%rbp), %xmm5  # w3_right * ...
    movsd %xmm5, -0xc0(%rbp)
    
    movsd -0xb0(%rbp), %xmm5
    addsd -0xb8(%rbp), %xmm5
    addsd -0xc0(%rbp), %xmm5  # r
    movsd %xmm5, -0xc8(%rbp)  # save r
    
    # LEFT FACE WEIGHTS: d1=0.3, d2=0.6, d3=0.1
    movsd .lc_0_3(%rip), %xmm5
    mulsd -0x60(%rbp), %xmm5  # a1 = d1*c1
    movsd %xmm5, -0xd0(%rbp)
    
    movsd .lc_0_6(%rip), %xmm5
    mulsd -0x68(%rbp), %xmm5  # a2 = d2*c2
    movsd %xmm5, -0xd8(%rbp)
    
    movsd .lc_0_1(%rip), %xmm5
    mulsd -0x70(%rbp), %xmm5  # a3 = d3*c3
    movsd %xmm5, -0xe0(%rbp)
    
    # sum = a1 + a2 + a3
    movsd -0xd0(%rbp), %xmm5
    addsd -0xd8(%rbp), %xmm5
    addsd -0xe0(%rbp), %xmm5
    movsd %xmm5, -0xe8(%rbp)
    
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd -0xd0(%rbp), %xmm5
    divsd -0xe8(%rbp), %xmm5
    movsd %xmm5, -0xf0(%rbp)  # w1_left
    
    movsd -0xd8(%rbp), %xmm5
    divsd -0xe8(%rbp), %xmm5
    movsd %xmm5, -0xf8(%rbp)  # w2_left
    
    movsd -0xe0(%rbp), %xmm5
    divsd -0xe8(%rbp), %xmm5
    # Keep in xmm5 as w3_left
    
    # Calculate l = w1_left * (-s0 + 5*s1 + 2*s2)/6 + w2_left * (2*s1 + 5*s2 - s3)/6 + w3_left * (11*s2 - 7*s3 + 2*s4)/6
    movsd -0x18(%rbp), %xmm0  # s0
    movsd -0x20(%rbp), %xmm1  # s1
    movsd -0x28(%rbp), %xmm2  # s2
    movsd -0x30(%rbp), %xmm3  # s3
    movsd -0x38(%rbp), %xmm4  # s4
    
    # First stencil: (-s0 + 5*s1 + 2*s2)/6
    xorpd %xmm6, %xmm6
    subsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .lc_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .lc_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .lc_6(%rip), %xmm6
    mulsd -0xf0(%rbp), %xmm6  # w1_left * ...
    movsd %xmm6, -0x40(%rbp)  # reuse stack space
    
    # Second stencil: (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm6
    mulsd .lc_2(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .lc_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm3, %xmm6
    divsd .lc_6(%rip), %xmm6
    mulsd -0xf8(%rbp), %xmm6  # w2_left * ...
    movsd %xmm6, -0x48(%rbp)
    
    # Third stencil: (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm6
    mulsd .lc_11(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .lc_7(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    mulsd .lc_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .lc_6(%rip), %xmm6
    mulsd %xmm5, %xmm6        # w3_left * ... (w3_left still in xmm5)
    movsd %xmm6, -0x50(%rbp)
    
    movsd -0x40(%rbp), %xmm5
    addsd -0x48(%rbp), %xmm5
    addsd -0x50(%rbp), %xmm5  # l
    movsd %xmm5, -0x58(%rbp)  # save l
    
    # Apply flattening: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd %xmm15, %xmm0       # f
    movsd .lc_1(%rip), %xmm1
    subsd %xmm0, %xmm1        # 1 - f
    
    movsd -0xc8(%rbp), %xmm2  # r
    movsd -0x28(%rbp), %xmm3  # s2
    
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4        # f*r
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5        # (1-f)*s2
    addsd %xmm5, %xmm4        # r = f*r + (1-f)*s2
    movsd %xmm4, -0xc8(%rbp)  # save new r
    
    movsd -0x58(%rbp), %xmm2  # l
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4        # f*l
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5        # (1-f)*s2
    addsd %xmm5, %xmm4        # l = f*l + (1-f)*s2
    movsd %xmm4, -0x58(%rbp)  # save new l
    
    # Check monotonicity: if (r - s2) * (s2 - l) <= 0: r = s2; l = s2
    movsd -0xc8(%rbp), %xmm2  # r
    movsd -0x28(%rbp), %xmm3  # s2
    movsd -0x58(%rbp), %xmm4  # l
    
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5        # r - s2
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6        # s2 - l
    mulsd %xmm6, %xmm5        # (r - s2) * (s2 - l)
    
    xorpd %xmm6, %xmm6
    cmpsd $2, %xmm5, %xmm6    # Check if <= 0 (1 if true, 0 if false)
    
    # If monotonicity check failed (result <= 0), use s2 for both
    movmskpd %xmm6, %r10
    test %r10, %r10
    jz .mono_ok
    
    movsd %xmm3, -0xc8(%rbp)  # r = s2
    movsd %xmm3, -0x58(%rbp)  # l = s2
    
.mono_ok:
    # Store qp[7*i+v] = r and qm[7*i+v] = l
    mov %rcx, %rax
    imul $7, %rax
    add %rdx, %rax
    
    movsd -0xc8(%rbp), %xmm5  # r
    movsd -0x58(%rbp), %xmm6  # l
    
    movsd %xmm5, (%rbx, %rax, 8)  # qp[7*i+v] = r
    movsd %xmm6, (%r15, %rax, 8)  # qm[7*i+v] = l
    
    inc %rdx
    jmp .loop_vars
    
.next_cell:
    # Apply density and pressure floors
    mov %rcx, %rax
    imul $7, %rax
    
    # Check qm density (variable 0)
    movsd (%r15, %rax, 8), %xmm0
    movsd -0x08(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1    # test if smalldens < density
    jae .qm_den_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_den_ok:
    
    # Check qp density
    movsd (%rbx, %rax, 8), %xmm0
    movsd -0x08(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jae .qp_den_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_den_ok:
    
    # Check qm pressure (variable 4)
    mov %rcx, %rax
    imul $7, %rax
    add $4, %rax
    
    movsd (%r15, %rax, 8), %xmm0
    movsd -0x10(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jae .qm_pres_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_pres_ok:
    
    # Check qp pressure
    movsd (%rbx, %rax, 8), %xmm0
    movsd -0x10(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jae .qp_pres_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_pres_ok:
    
    inc %rcx
    jmp .loop_cells
    
.done:
    add $0x100, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.lc_0_1: .double 0.1
.lc_0_3: .double 0.3
.lc_0_6: .double 0.6
.lc_0_25: .double 0.25
.lc_1: .double 1.0
.lc_2: .double 2.0
.lc_3: .double 3.0
.lc_4: .double 4.0
.lc_5: .double 5.0
.lc_6: .double 6.0
.lc_7: .double 7.0
.lc_11: .double 11.0
.lc_13_12: .double 1.083333333333333
.lc_1e_minus_36: .double 1e-36
.lc_abs_mask: .quad 0x7fffffffffffffff
