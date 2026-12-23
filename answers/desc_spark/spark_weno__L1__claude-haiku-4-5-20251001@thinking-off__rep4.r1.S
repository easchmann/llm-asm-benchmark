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
    sub $80, %rsp
    
    # Arguments (System V x86-64 calling convention):
    # %rdi = n
    # %rsi = q
    # %rdx = flat
    # %xmm0 = smalldens
    # %xmm1 = smallpres
    # %r8 = qm
    # %r9 = qp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    movsd %xmm0, -8(%rbp)    # save smalldens
    movsd %xmm1, -16(%rbp)   # save smallpres
    mov %r8, %r15            # r15 = qm
    mov %r9, %rbx            # rbx = qp
    
    # Stack layout:
    # -80 to -8: local workspace (72 bytes)
    # [%rsp+0-7]: b1
    # [%rsp+8-15]: b2
    # [%rsp+16-23]: b3
    # [%rsp+24-31]: tau
    # [%rsp+32-39]: c1
    # [%rsp+40-47]: c2
    # [%rsp+48-55]: c3
    # [%rsp+56-63]: r (right face value)
    # [%rsp+64-71]: l (left face value)
    
    xor %r10, %r10           # r10 = cell index i
    
.loop_cells:
    cmp %r10, %r12
    jle .end_cells
    
    # Load flat[i]
    movsd (%r14,%r10,8), %xmm0  # xmm0 = flat[i]
    
    xor %r11, %r11           # r11 = variable index v
    
.loop_vars:
    cmp $7, %r11
    jge .next_cell
    
    # Calculate offsets into q array
    # Cell i-2: offset = 7*(i-2+2)*8 = 7*i*8
    # Cell i-1: offset = 7*(i-1+2)*8 = 7*(i+1)*8
    # Cell i:   offset = 7*(i+2)*8
    # Cell i+1: offset = 7*(i+3)*8
    # Cell i+2: offset = 7*(i+4)*8
    
    mov %r10, %rax
    imul $56, %rax           # rax = i*56 (i.e., i*7*8)
    mov %r11, %rcx
    imul $8, %rcx            # rcx = v*8
    
    # Load s0, s1, s2, s3, s4
    movsd (%r13,%rax), %xmm2          # s0 = q[7*i + v]
    movsd 56(%r13,%rax), %xmm3        # s1 = q[7*(i+1) + v]
    movsd 112(%r13,%rax), %xmm4       # s2 = q[7*(i+2) + v]
    movsd 168(%r13,%rax), %xmm5       # s3 = q[7*(i+3) + v]
    movsd 224(%r13,%rax), %xmm6       # s4 = q[7*(i+4) + v]
    
    add %rcx, %rax
    movsd (%r13,%rax), %xmm2          # s0 with offset v
    mov %r10, %rax
    imul $56, %rax
    add %rcx, %rax
    movsd 56(%r13,%rax), %xmm3        # s1 with offset v
    movsd 112(%r13,%rax), %xmm4       # s2 with offset v
    movsd 168(%r13,%rax), %xmm5       # s3 with offset v
    movsd 224(%r13,%rax), %xmm6       # s4 with offset v
    
    # Compute b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd .LC1(%rip), %xmm7          # xmm7 = 2.0
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 2*s1
    movsd %xmm2, %xmm9
    subsd %xmm8, %xmm9               # xmm9 = s0 - 2*s1
    addsd %xmm4, %xmm9               # xmm9 = s0 - 2*s1 + s2
    mulsd %xmm9, %xmm9               # xmm9 = (s0 - 2*s1 + s2)^2
    
    movsd .LC2(%rip), %xmm7          # xmm7 = 13/12
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10              # xmm10 = 13/12 * (...)^2
    
    movsd .LC3(%rip), %xmm7          # xmm7 = 4.0
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 4*s1
    movsd %xmm2, %xmm9
    subsd %xmm8, %xmm9               # xmm9 = s0 - 4*s1
    movsd .LC4(%rip), %xmm7          # xmm7 = 3.0
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 3*s2
    addsd %xmm8, %xmm9               # xmm9 = s0 - 4*s1 + 3*s2
    mulsd %xmm9, %xmm9               # xmm9 = (s0 - 4*s1 + 3*s2)^2
    
    movsd .LC5(%rip), %xmm7          # xmm7 = 1/4
    mulsd %xmm7, %xmm9               # xmm9 = 1/4 * (...)^2
    addsd %xmm9, %xmm10              # xmm10 = b1
    movsd %xmm10, (%rsp)             # save b1
    
    # Compute b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd .LC1(%rip), %xmm7          # xmm7 = 2.0
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 2*s2
    movsd %xmm3, %xmm9
    subsd %xmm8, %xmm9               # xmm9 = s1 - 2*s2
    addsd %xmm5, %xmm9               # xmm9 = s1 - 2*s2 + s3
    mulsd %xmm9, %xmm9               # xmm9 = (s1 - 2*s2 + s3)^2
    
    movsd .LC2(%rip), %xmm7          # xmm7 = 13/12
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10              # xmm10 = 13/12 * (...)^2
    
    movsd %xmm3, %xmm9
    subsd %xmm5, %xmm9               # xmm9 = s1 - s3
    mulsd %xmm9, %xmm9               # xmm9 = (s1 - s3)^2
    
    movsd .LC5(%rip), %xmm7          # xmm7 = 1/4
    mulsd %xmm7, %xmm9               # xmm9 = 1/4 * (...)^2
    addsd %xmm9, %xmm10              # xmm10 = b2
    movsd %xmm10, 8(%rsp)            # save b2
    
    # Compute b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd .LC1(%rip), %xmm7          # xmm7 = 2.0
    movsd %xmm5, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 2*s3
    movsd %xmm4, %xmm9
    subsd %xmm8, %xmm9               # xmm9 = s2 - 2*s3
    addsd %xmm6, %xmm9               # xmm9 = s2 - 2*s3 + s4
    mulsd %xmm9, %xmm9               # xmm9 = (s2 - 2*s3 + s4)^2
    
    movsd .LC2(%rip), %xmm7          # xmm7 = 13/12
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10              # xmm10 = 13/12 * (...)^2
    
    movsd .LC4(%rip), %xmm7          # xmm7 = 3.0
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 3*s2
    movsd .LC3(%rip), %xmm7          # xmm7 = 4.0
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9               # xmm9 = 4*s3
    subsd %xmm9, %xmm8               # xmm8 = 3*s2 - 4*s3
    addsd %xmm6, %xmm8               # xmm8 = 3*s2 - 4*s3 + s4
    mulsd %xmm8, %xmm8               # xmm8 = (3*s2 - 4*s3 + s4)^2
    
    movsd .LC5(%rip), %xmm7          # xmm7 = 1/4
    mulsd %xmm7, %xmm8               # xmm8 = 1/4 * (...)^2
    addsd %xmm8, %xmm10              # xmm10 = b3
    movsd %xmm10, 16(%rsp)           # save b3
    
    # Compute tau = |b1 - b3|
    movsd (%rsp), %xmm9              # xmm9 = b1
    movsd 16(%rsp), %xmm10           # xmm10 = b3
    movsd %xmm9, %xmm7
    subsd %xmm10, %xmm7              # xmm7 = b1 - b3
    
    # Take absolute value using XOR with sign bit
    movsd .LC6(%rip), %xmm8          # xmm8 = 0x7fffffffffffffff (sign mask)
    andpd %xmm8, %xmm7              # xmm7 = |b1 - b3|
    movsd %xmm7, 24(%rsp)            # save tau
    
    # Compute c1, c2, c3
    movsd .LC7(%rip), %xmm8          # xmm8 = 1e-36
    movsd (%rsp), %xmm9              # xmm9 = b1
    addsd %xmm8, %xmm9               # xmm9 = b1 + 1e-36
    movsd 24(%rsp), %xmm7            # xmm7 = tau
    divsd %xmm9, %xmm7               # xmm7 = tau / (b1 + 1e-36)
    movsd .LC1(%rip), %xmm9          # xmm9 = 1.0
    addsd %xmm7, %xmm9               # xmm9 = c1
    movsd %xmm9, 32(%rsp)            # save c1
    
    movsd 8(%rsp), %xmm9             # xmm9 = b2
    addsd %xmm8, %xmm9               # xmm9 = b2 + 1e-36
    movsd 24(%rsp), %xmm7            # xmm7 = tau
    divsd %xmm9, %xmm7               # xmm7 = tau / (b2 + 1e-36)
    movsd .LC1(%rip), %xmm9          # xmm9 = 1.0
    addsd %xmm7, %xmm9               # xmm9 = c2
    movsd %xmm9, 40(%rsp)            # save c2
    
    movsd 16(%rsp), %xmm9            # xmm9 = b3
    addsd %xmm8, %xmm9               # xmm9 = b3 + 1e-36
    movsd 24(%rsp), %xmm7            # xmm7 = tau
    divsd %xmm9, %xmm7               # xmm7 = tau / (b3 + 1e-36)
    movsd .LC1(%rip), %xmm9          # xmm9 = 1.0
    addsd %xmm7, %xmm9               # xmm9 = c3
    movsd %xmm9, 48(%rsp)            # save c3
    
    # Right face: ak = dk * ck with (d1, d2, d3) = (0.1, 0.6, 0.3)
    movsd .LC8(%rip), %xmm7          # xmm7 = 0.1
    movsd 32(%rsp), %xmm9            # xmm9 = c1
    mulsd %xmm9, %xmm7               # xmm7 = a1
    
    movsd .LC9(%rip), %xmm8          # xmm8 = 0.6
    movsd 40(%rsp), %xmm9            # xmm9 = c2
    mulsd %xmm9, %xmm8               # xmm8 = a2
    
    movsd .LC10(%rip), %xmm9         # xmm9 = 0.3
    movsd 48(%rsp), %xmm10           # xmm10 = c3
    mulsd %xmm10, %xmm9              # xmm9 = a3
    
    # sum = a1 + a2 + a3
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10              # xmm10 = a1 + a2
    addsd %xmm9, %xmm10              # xmm10 = a1 + a2 + a3
    
    # w1 = a1 / sum
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11             # xmm11 = w1
    
    # w2 = a2 / sum
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12             # xmm12 = w2
    
    # w3 = a3 / sum
    movsd %xmm9, %xmm13
    divsd %xmm10, %xmm13             # xmm13 = w3
    
    # r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + w2 * (-s1 + 5*s2 + 2*s3)/6 + w3 * (2*s2 + 5*s3 - s4)/6
    
    # First term: w1 * (2*s0 - 7*s1 + 11*s2)/6
    movsd .LC1(%rip), %xmm7          # xmm7 = 2.0
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8               # xmm8 = 2*s0
    
    movsd .LC11(%rip), %xmm7         # xmm7 = 7.0
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9               # xmm9 = 7*s1
    subsd %xmm9, %xmm8               # xmm8 = 2*s0 - 7*s1
    
    movsd .LC12(%rip), %xmm7         # xmm7 = 11.0
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9               # xmm9 = 11*s2
    addsd %xmm9, %xmm8               # xmm8 = 2*s0 - 7*s1 + 11*s2
    
    movsd .LC13(%rip), %xmm7         # xmm7 = 1/6
    mulsd %xmm7, %xmm8               # xmm8 = (2*s0 - 7*s1 + 11*s2)/6
    mulsd %xmm11, %xmm8              # xmm8 = w1 * (...)
    
    # Second term: w2 * (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm3, %xmm7
    subsd %xmm7, %xmm7              # xmm7 = 0
    movsd %xmm3, %xmm7
    xorpd %xmm14, %xmm14            # xmm14 = 0
    subsd %xmm3, %xmm14             # xmm14 = -s1 (0 - s1)
    
    movsd .LC14(%rip), %xmm7        # xmm7 = 5.0
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 5*s2
    addsd %xmm9, %xmm14             # xmm14 = -s1 + 5*s2
    
    movsd .LC1(%rip), %xmm7         # xmm7 = 2.0
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 2*s3
    addsd %xmm9, %xmm14             # xmm14 = -s1 + 5*s2 + 2*s3
    
    movsd .LC13(%rip), %xmm7        # xmm7 = 1/6
    mulsd %xmm7, %xmm14             # xmm14 = (-s1 + 5*s2 + 2*s3)/6
    mulsd %xmm12, %xmm14            # xmm14 = w2 * (...)
    addsd %xmm14, %xmm8             # xmm8 = w1*(...) + w2*(...)
    
    # Third term: w3 * (2*s2 + 5*s3 - s4)/6
    movsd .LC1(%rip), %xmm7         # xmm7 = 2.0
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 2*s2
    
    movsd .LC14(%rip), %xmm7        # xmm7 = 5.0
    movsd %xmm5, %xmm14
    mulsd %xmm7, %xmm14             # xmm14 = 5*s3
    addsd %xmm14, %xmm9             # xmm9 = 2*s2 + 5*s3
    subsd %xmm6, %xmm9              # xmm9 = 2*s2 + 5*s3 - s4
    
    movsd .LC13(%rip), %xmm7        # xmm7 = 1/6
    mulsd %xmm7, %xmm9              # xmm9 = (2*s2 + 5*s3 - s4)/6
    mulsd %xmm13, %xmm9             # xmm9 = w3 * (...)
    addsd %xmm9, %xmm8              # xmm8 = r (right face value)
    movsd %xmm8, 56(%rsp)           # save r
    
    # Left face: ak = dk * ck with (d1, d2, d3) = (0.3, 0.6, 0.1)
    movsd .LC10(%rip), %xmm7         # xmm7 = 0.3
    movsd 32(%rsp), %xmm9            # xmm9 = c1
    mulsd %xmm9, %xmm7              # xmm7 = a1
    
    movsd .LC9(%rip), %xmm8          # xmm8 = 0.6
    movsd 40(%rsp), %xmm9            # xmm9 = c2
    mulsd %xmm9, %xmm8              # xmm8 = a2
    
    movsd .LC8(%rip), %xmm9          # xmm9 = 0.1
    movsd 48(%rsp), %xmm10           # xmm10 = c3
    mulsd %xmm10, %xmm9             # xmm9 = a3
    
    # sum = a1 + a2 + a3
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10             # xmm10 = a1 + a2
    addsd %xmm9, %xmm10             # xmm10 = a1 + a2 + a3
    
    # w1 = a1 / sum
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11            # xmm11 = w1
    
    # w2 = a2 / sum
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12            # xmm12 = w2
    
    # w3 = a3 / sum
    movsd %xmm9, %xmm13
    divsd %xmm10, %xmm13            # xmm13 = w3
    
    # l = w1 * (-s0 + 5*s1 + 2*s2)/6 + w2 * (2*s1 + 5*s2 - s3)/6 + w3 * (11*s2 - 7*s3 + 2*s4)/6
    
    # First term: w1 * (-s0 + 5*s1 + 2*s2)/6
    xorpd %xmm14, %xmm14            # xmm14 = 0
    subsd %xmm2, %xmm14             # xmm14 = -s0
    
    movsd .LC14(%rip), %xmm7        # xmm7 = 5.0
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 5*s1
    addsd %xmm9, %xmm14             # xmm14 = -s0 + 5*s1
    
    movsd .LC1(%rip), %xmm7         # xmm7 = 2.0
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 2*s2
    addsd %xmm9, %xmm14             # xmm14 = -s0 + 5*s1 + 2*s2
    
    movsd .LC13(%rip), %xmm7        # xmm7 = 1/6
    mulsd %xmm7, %xmm14             # xmm14 = (-s0 + 5*s1 + 2*s2)/6
    mulsd %xmm11, %xmm14            # xmm14 = w1 * (...)
    
    # Second term: w2 * (2*s1 + 5*s2 - s3)/6
    movsd .LC1(%rip), %xmm7         # xmm7 = 2.0
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8              # xmm8 = 2*s1
    
    movsd .LC14(%rip), %xmm7        # xmm7 = 5.0
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 5*s2
    addsd %xmm9, %xmm8              # xmm8 = 2*s1 + 5*s2
    subsd %xmm5, %xmm8              # xmm8 = 2*s1 + 5*s2 - s3
    
    movsd .LC13(%rip), %xmm7        # xmm7 = 1/6
    mulsd %xmm7, %xmm8              # xmm8 = (2*s1 + 5*s2 - s3)/6
    mulsd %xmm12, %xmm8             # xmm8 = w2 * (...)
    addsd %xmm8, %xmm14             # xmm14 = w1*(...) + w2*(...)
    
    # Third term: w3 * (11*s2 - 7*s3 + 2*s4)/6
    movsd .LC12(%rip), %xmm7        # xmm7 = 11.0
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8              # xmm8 = 11*s2
    
    movsd .LC11(%rip), %xmm7        # xmm7 = 7.0
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 7*s3
    subsd %xmm9, %xmm8              # xmm8 = 11*s2 - 7*s3
    
    movsd .LC1(%rip), %xmm7         # xmm7 = 2.0
    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 2*s4
    addsd %xmm9, %xmm8              # xmm8 = 11*s2 - 7*s3 + 2*s4
    
    movsd .LC13(%rip), %xmm7        # xmm7 = 1/6
    mulsd %xmm7, %xmm8              # xmm8 = (11*s2 - 7*s3 + 2*s4)/6
    mulsd %xmm13, %xmm8             # xmm8 = w3 * (...)
    addsd %xmm8, %xmm14             # xmm14 = l (left face value)
    movsd %xmm14, 64(%rsp)          # save l
    
    # Apply flattening and monotonicity check
    # r <- f*r + (1 - f)*s2
    # l <- f*l + (1 - f)*s2
    movsd %xmm0, %xmm7             # xmm7 = f = flat[i]
    movsd 56(%rsp), %xmm8           # xmm8 = r
    mulsd %xmm7, %xmm8             # xmm8 = f*r
    
    movsd .LC1(%rip), %xmm9        # xmm9 = 1.0
    subsd %xmm7, %xmm9             # xmm9 = 1 - f
    movsd %xmm4, %xmm10            # xmm10 = s2
    mulsd %xmm9, %xmm10            # xmm10 = (1-f)*s2
    addsd %xmm10, %xmm8            # xmm8 = f*r + (1-f)*s2
    movsd %xmm8, 56(%rsp)          # save updated r
    
    movsd 64(%rsp), %xmm8           # xmm8 = l
    mulsd %xmm7, %xmm8             # xmm8 = f*l
    addsd %xmm10, %xmm8            # xmm8 = f*l + (1-f)*s2
    movsd %xmm8, 64(%rsp)          # save updated l
    
    # Monotonicity check: if (r - s2) * (s2 - l) <= 0: r <- s2; l <- s2
    movsd 56(%rsp), %xmm8           # xmm8 = r
    subsd %xmm4, %xmm8             # xmm8 = r - s2
    
    movsd 64(%rsp), %xmm9           # xmm9 = l
    movsd %xmm4, %xmm10            # xmm10 = s2
    subsd %xmm9, %xmm10            # xmm10 = s2 - l
    
    mulsd %xmm10, %xmm8            # xmm8 = (r - s2) * (s2 - l)
    
    xorpd %xmm10, %xmm10           # xmm10 = 0.0
    comisd %xmm10, %xmm8           # compare with 0
    ja .skip_mono                  # if > 0, skip
    
    # Apply monotonicity constraint
    movsd %xmm4, 56(%rsp)          # r = s2
    movsd %xmm4, 64(%rsp)          # l = s2
    
.skip_mono:
    # Store results in qp and qm
    mov %r10, %rax
    imul $56, %rax               # rax = i*56
    add %rcx, %rax               # rax = i*56 + v*8
    
    movsd 56(%rsp), %xmm7        # xmm7 = r
    movsd %xmm7, (%rbx,%rax)     # qp[7*i + v] = r
    
    movsd 64(%rsp), %xmm7        # xmm7 = l
    movsd %xmm7, (%r15,%rax)     # qm[7*i + v] = l
    
    inc %r11
    jmp .loop_vars
    
.next_cell:
    # Apply smalldens and smallpres limits for cell i
    mov %r10, %rax
    imul $56, %rax               # rax = i*56
    
    movsd -8(%rbp), %xmm0        # xmm0 = smalldens
    movsd -16(%rbp), %xmm1       # xmm1 = smallpres
    
    # qp[7*i] = max(qp[7*i], smalldens)
    movsd (%rbx,%rax), %xmm2
    comisd %xmm0, %xmm2
    jae .qp_dens_ok
    movsd %xmm0, (%rbx,%rax)
.qp_dens_ok:
    
    # qm[7*i] = max(qm[7*i], smalldens)
    movsd (%r15,%rax), %xmm2
    comisd %xmm0, %xmm2
    jae .qm_dens_ok
    movsd %xmm0, (%r15,%rax)
.qm_dens_ok:
    
    # qp[7*i+4] = max(qp[7*i+4], smallpres) (pressure at index 4)
    movsd 32(%rbx,%rax), %xmm2
    comisd %xmm1, %xmm2
    jae .qp_pres_ok
    movsd %xmm1, 32(%rbx,%rax)
.qp_pres_ok:
    
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    movsd 32(%r15,%rax), %xmm2
    comisd %xmm1, %xmm2
    jae .qm_pres_ok
    movsd %xmm1, 32(%r15,%rax)
.qm_pres_ok:
    
    inc %r10
    jmp .loop_cells
    
.end_cells:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC1:  .double 1.0
.LC2:  .double 1.0833333333333333      # 13/12
.LC3:  .double 4.0
.LC4:  .double 3.0
.LC5:  .double 0.25                     # 1/4
.LC6:  .quad 0x7fffffffffffffff         # sign mask
.LC7:  .double 1e-36
.LC8:  .double 0.1
.LC9:  .double 0.6
.LC10: .double 0.3
.LC11: .double 7.0
.LC12: .double 11.0
.LC13: .double 0.16666666666666666      # 1/6
.LC14: .double 5.0
