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
    sub $0x80, %rsp
    
    # Arguments:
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
    
    # Get cell offsets for cells i-2, i-1, i, i+1, i+2
    # Cell index i_cell needs offset in q: 7*(i_cell+2)
    mov %rcx, %rax
    sub $2, %rax              # i-2
    add $2, %rax              # (i-2)+2 = i
    imul $7, %rax
    add %rdx, %rax            # offset for cell i-2, var v
    
    movsd (%r13, %rax, 8), %xmm0  # s0 = cell i-2, var v
    
    mov %rcx, %rax
    sub $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm1  # s1 = cell i-1, var v
    
    mov %rcx, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm2  # s2 = cell i, var v
    
    mov %rcx, %rax
    add $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm3  # s3 = cell i+1, var v
    
    mov %rcx, %rax
    add $2, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm4  # s4 = cell i+2, var v
    
    # Calculate b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    
    addsd %xmm7, %xmm5        # s0 + s2
    mulsd .const_2(%rip), %xmm6  # 2*s1
    subsd %xmm6, %xmm5        # s0 - 2*s1 + s2
    mulsd %xmm5, %xmm5        # (s0 - 2*s1 + s2)^2
    
    movsd .const_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5        # 13/12 * (s0 - 2*s1 + s2)^2
    
    movsd %xmm0, %xmm6
    mulsd .const_4(%rip), %xmm1  # 4*s1
    subsd %xmm1, %xmm6        # s0 - 4*s1
    movsd %xmm2, %xmm7
    mulsd .const_3(%rip), %xmm7  # 3*s2
    addsd %xmm7, %xmm6        # s0 - 4*s1 + 3*s2
    mulsd %xmm6, %xmm6        # (s0 - 4*s1 + 3*s2)^2
    
    movsd .const_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5        # b1
    
    movsd %xmm5, -0x18(%rbp)  # save b1
    
    # Calculate b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd (%r13, %rax, 8), %xmm1  # reload s1
    mov %rcx, %rax
    sub $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    mov %rcx, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mov %rcx, %rax
    add $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    
    addsd %xmm7, %xmm5
    mulsd .const_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm5, %xmm5
    
    movsd .const_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd .const_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd %xmm5, -0x20(%rbp)  # save b2
    
    # Calculate b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    mov %rcx, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mov %rcx, %rax
    add $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mov %rcx, %rax
    add $2, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd %xmm4, %xmm7
    
    addsd %xmm7, %xmm5
    mulsd .const_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm5, %xmm5
    
    movsd .const_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm2, %xmm6
    mulsd .const_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .const_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    
    movsd .const_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    movsd %xmm5, -0x28(%rbp)  # save b3
    
    # tau = |b1 - b3|
    movsd -0x18(%rbp), %xmm5
    movsd -0x28(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    cmpsd $2, %xmm5, %xmm7    # abs
    andpd %xmm7, %xmm5
    movsd %xmm5, -0x30(%rbp)  # save tau
    
    # Calculate right face weights
    movsd .const_1e36(%rip), %xmm5
    movsd -0x18(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x30(%rbp), %xmm7
    divsd %xmm6, %xmm7        # c1 = 1 + tau/(b1+1e-36)
    movsd %xmm7, -0x38(%rbp)
    
    movsd .const_1e36(%rip), %xmm5
    movsd -0x20(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x30(%rbp), %xmm7
    divsd %xmm6, %xmm7        # c2
    movsd %xmm7, -0x40(%rbp)
    
    movsd .const_1e36(%rip), %xmm5
    movsd -0x28(%rbp), %xmm6
    addsd %xmm5, %xmm6
    movsd -0x30(%rbp), %xmm7
    divsd %xmm6, %xmm7        # c3
    movsd %xmm7, -0x48(%rbp)
    
    # Calculate weights for right face: ak = dk * ck, wk = ak / (a1+a2+a3)
    # d1=0.1, d2=0.6, d3=0.3
    movsd .const_0_1(%rip), %xmm5
    mulsd -0x38(%rbp), %xmm5  # a1
    movsd %xmm5, -0x50(%rbp)
    
    movsd .const_0_6(%rip), %xmm5
    mulsd -0x40(%rbp), %xmm5  # a2
    movsd %xmm5, -0x58(%rbp)
    
    movsd .const_0_3(%rip), %xmm5
    mulsd -0x48(%rbp), %xmm5  # a3
    movsd %xmm5, -0x60(%rbp)
    
    movsd -0x50(%rbp), %xmm5
    addsd -0x58(%rbp), %xmm5
    addsd -0x60(%rbp), %xmm5  # sum
    
    movsd -0x50(%rbp), %xmm6
    divsd %xmm5, %xmm6        # w1
    movsd %xmm6, -0x68(%rbp)
    
    movsd -0x58(%rbp), %xmm6
    divsd %xmm5, %xmm6        # w2
    movsd %xmm6, -0x70(%rbp)
    
    movsd -0x60(%rbp), %xmm6
    divsd %xmm5, %xmm6        # w3
    movsd %xmm6, -0x78(%rbp)
    
    # Calculate r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + ...
    mov %rcx, %rax
    sub $2, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm0  # s0
    
    mov %rcx, %rax
    sub $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm1  # s1
    
    mov %rcx, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm2  # s2
    
    mov %rcx, %rax
    add $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm3  # s3
    
    movsd %xmm0, %xmm4
    mulsd .const_2(%rip), %xmm4
    movsd %xmm1, %xmm5
    mulsd .const_7(%rip), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd .const_11(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd .const_6(%rip), %xmm5
    divsd %xmm5, %xmm4
    
    movsd -0x68(%rbp), %xmm5
    mulsd %xmm4, %xmm5        # w1 * (2*s0 - 7*s1 + 11*s2)/6
    
    movsd %xmm1, %xmm4
    movsd .const_5(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    movsd %xmm3, %xmm6
    mulsd .const_2(%rip), %xmm6
    addsd %xmm6, %xmm4
    movsd .const_6(%rip), %xmm6
    divsd %xmm6, %xmm4
    
    movsd -0x70(%rbp), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5        # + w2 * (-s1 + 5*s2 + 2*s3)/6
    
    mov %rcx, %rax
    add $2, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm4  # s4
    
    movsd %xmm2, %xmm6
    mulsd .const_2(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .const_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    subsd %xmm7, %xmm6
    movsd .const_6(%rip), %xmm7
    divsd %xmm7, %xmm6
    
    movsd -0x78(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5        # r
    
    movsd %xmm5, -0x50(%rbp)  # save r temp
    
    # Calculate left face weights: d1=0.3, d2=0.6, d3=0.1
    movsd .const_0_3(%rip), %xmm5
    mulsd -0x38(%rbp), %xmm5  # a1
    movsd %xmm5, -0x58(%rbp)
    
    movsd .const_0_6(%rip), %xmm5
    mulsd -0x40(%rbp), %xmm5  # a2
    movsd %xmm5, -0x60(%rbp)
    
    movsd .const_0_1(%rip), %xmm5
    mulsd -0x48(%rbp), %xmm5  # a3
    movsd %xmm5, -0x68(%rbp)
    
    movsd -0x58(%rbp), %xmm5
    addsd -0x60(%rbp), %xmm5
    addsd -0x68(%rbp), %xmm5  # sum
    
    movsd -0x58(%rbp), %xmm6
    divsd %xmm5, %xmm6        # w1_left
    movsd %xmm6, -0x70(%rbp)
    
    movsd -0x60(%rbp), %xmm6
    divsd %xmm5, %xmm6        # w2_left
    movsd %xmm6, -0x78(%rbp)
    
    movsd -0x68(%rbp), %xmm6
    divsd %xmm5, %xmm6        # w3_left
    
    # Calculate l = w1_left * (-s0 + 5*s1 + 2*s2)/6 + ...
    mov %rcx, %rax
    sub $2, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm0  # s0
    
    mov %rcx, %rax
    sub $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm1  # s1
    
    mov %rcx, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm2  # s2
    
    movsd %xmm1, %xmm4
    mulsd .const_5(%rip), %xmm4
    movsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd .const_2(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd .const_6(%rip), %xmm5
    divsd %xmm5, %xmm4
    
    movsd -0x70(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    
    mov %rcx, %rax
    add $1, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm3  # s3
    
    movsd %xmm1, %xmm4
    mulsd .const_2(%rip), %xmm4
    movsd %xmm2, %xmm7
    mulsd .const_5(%rip), %xmm7
    addsd %xmm7, %xmm4
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm4
    movsd .const_6(%rip), %xmm7
    divsd %xmm7, %xmm4
    
    movsd -0x78(%rbp), %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm5
    
    mov %rcx, %rax
    add $2, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm4  # s4
    
    movsd %xmm2, %xmm7
    mulsd .const_11(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd .const_6(%rip), %xmm8
    divsd %xmm8, %xmm7
    
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5        # l
    
    # Apply flattening: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    mov %rcx, %rax
    add $2, %rax
    imul $7, %rax
    add %rdx, %rax
    movsd (%r13, %rax, 8), %xmm2  # s2 again
    
    movsd %xmm15, %xmm0       # f
    movsd .const_1(%rip), %xmm1
    subsd %xmm0, %xmm1        # 1 - f
    
    movsd -0x50(%rbp), %xmm3  # r
    mulsd %xmm0, %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3        # r = f*r + (1-f)*s2
    
    mulsd %xmm0, %xmm5        # f*l
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm5        # l = f*l + (1-f)*s2
    
    # Check monotonicity: if (r - s2) * (s2 - l) <= 0: r = s2; l = s2
    movsd %xmm3, %xmm4        # r
    subsd %xmm2, %xmm4        # r - s2
    movsd %xmm2, %xmm6        # s2
    subsd %xmm5, %xmm6        # s2 - l
    mulsd %xmm6, %xmm4        # (r - s2) * (s2 - l)
    
    xorpd %xmm7, %xmm7
    cmpsd $2, %xmm4, %xmm7    # test <= 0
    
    # Store qp[7*i+v] = r and qm[7*i+v] = l
    mov %rcx, %rax
    imul $7, %rax
    add %rdx, %rax
    
    # If monotonicity fails, use s2
    cmpsd $1, %xmm4, %xmm7
    jz .mono_fail
    
    movsd %xmm3, (%rbx, %rax, 8)  # qp[7*i+v] = r
    movsd %xmm5, (%r15, %rax, 8)  # qm[7*i+v] = l
    jmp .next_var
    
.mono_fail:
    movsd %xmm2, (%rbx, %rax, 8)  # qp[7*i+v] = s2
    movsd %xmm2, (%r15, %rax, 8)  # qm[7*i+v] = s2
    
.next_var:
    inc %rdx
    jmp .loop_vars
    
.next_cell:
    # Apply density and pressure floors
    mov %rcx, %rax
    imul $7, %rax
    
    # Check qm density
    movsd (%r15, %rax, 8), %xmm0
    movsd -0x08(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jle .qm_den_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_den_ok:
    
    # Check qp density
    movsd (%rbx, %rax, 8), %xmm0
    movsd -0x08(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jle .qp_den_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_den_ok:
    
    # Check qm pressure (variable 4)
    mov %rcx, %rax
    imul $7, %rax
    add $4, %rax
    
    movsd (%r15, %rax, 8), %xmm0
    movsd -0x10(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jle .qm_pres_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_pres_ok:
    
    # Check qp pressure
    movsd (%rbx, %rax, 8), %xmm0
    movsd -0x10(%rbp), %xmm1
    cmpsd $1, %xmm0, %xmm1
    jle .qp_pres_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_pres_ok:
    
    inc %rcx
    jmp .loop_cells
    
.done:
    add $0x80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.const_0_1: .double 0.1
.const_0_3: .double 0.3
.const_0_6: .double 0.6
.const_0_25: .double 0.25
.const_1: .double 1.0
.const_2: .double 2.0
.const_3: .double 3.0
.const_4: .double 4.0
.const_5: .double 5.0
.const_6: .double 6.0
.const_7: .double 7.0
.const_11: .double 11.0
.const_13_12: .double 1.083333333333333
.const_1e36: .double 0.000000000000000001e-35
