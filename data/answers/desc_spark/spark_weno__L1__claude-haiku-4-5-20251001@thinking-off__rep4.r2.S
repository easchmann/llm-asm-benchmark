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
    sub $88, %rsp
    
    # Arguments:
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
    
    xor %r10, %r10           # r10 = cell index i
    
.Lloop_cells:
    cmp %r10, %r12
    jle .Lend_cells
    
    # Load flat[i]
    movsd (%r14,%r10,8), %xmm0  # xmm0 = flat[i]
    
    xor %r11, %r11           # r11 = variable index v
    
.Lloop_vars:
    cmp $7, %r11
    jge .Lnext_cell
    
    # Calculate base offset and load values
    # s0 = q[7*(i+0) + v]
    # s1 = q[7*(i+1) + v]
    # s2 = q[7*(i+2) + v]
    # s3 = q[7*(i+3) + v]
    # s4 = q[7*(i+4) + v]
    
    mov %r10, %rax
    add $2, %rax            # offset for cell i is actually at index i+2 in q
    imul $56, %rax          # rax = (i+2)*56 = (i+2)*7*8
    mov %r11, %rcx
    imul $8, %rcx           # rcx = v*8
    add %rcx, %rax          # rax = base offset + v*8
    
    # Load s0, s1, s2, s3, s4 (each cell offset is 56 bytes = 7*8 bytes apart)
    movsd (%r13,%rax), %xmm2          # s0
    movsd 56(%r13,%rax), %xmm3        # s1
    movsd 112(%r13,%rax), %xmm4       # s2
    movsd 168(%r13,%rax), %xmm5       # s3
    movsd 224(%r13,%rax), %xmm6       # s4
    
    # Compute b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7              # xmm7 = s0 - 2*s1
    addsd %xmm4, %xmm7              # xmm7 = s0 - 2*s1 + s2
    mulsd %xmm7, %xmm7              # xmm7 = (s0 - 2*s1 + s2)^2
    
    movsd .LC2(%rip), %xmm8
    mulsd %xmm7, %xmm8              # xmm8 = 13/12 * (...)^2
    
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7              # xmm7 = s0 - 3*s1
    subsd %xmm3, %xmm7              # xmm7 = s0 - 4*s1
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7              # xmm7 = s0 - 4*s1 + 3*s2
    mulsd %xmm7, %xmm7              # xmm7 = (s0 - 4*s1 + 3*s2)^2
    
    movsd .LC5(%rip), %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 1/4 * (...)^2
    addsd %xmm9, %xmm8              # xmm8 = b1
    movsd %xmm8, (%rsp)             # save b1
    
    # Compute b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm3, %xmm7
    subsd %xmm4, %xmm7
    subsd %xmm4, %xmm7              # xmm7 = s1 - 2*s2
    addsd %xmm5, %xmm7              # xmm7 = s1 - 2*s2 + s3
    mulsd %xmm7, %xmm7              # xmm7 = (s1 - 2*s2 + s3)^2
    
    movsd .LC2(%rip), %xmm8
    mulsd %xmm7, %xmm8              # xmm8 = 13/12 * (...)^2
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7              # xmm7 = s1 - s3
    mulsd %xmm7, %xmm7              # xmm7 = (s1 - s3)^2
    
    movsd .LC5(%rip), %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 1/4 * (...)^2
    addsd %xmm9, %xmm8              # xmm8 = b2
    movsd %xmm8, 8(%rsp)            # save b2
    
    # Compute b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7              # xmm7 = s2 - 2*s3
    addsd %xmm6, %xmm7              # xmm7 = s2 - 2*s3 + s4
    mulsd %xmm7, %xmm7              # xmm7 = (s2 - 2*s3 + s4)^2
    
    movsd .LC2(%rip), %xmm8
    mulsd %xmm7, %xmm8              # xmm8 = 13/12 * (...)^2
    
    movsd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7              # xmm7 = 3*s2
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7              # xmm7 = 3*s2 - 4*s3
    addsd %xmm6, %xmm7              # xmm7 = 3*s2 - 4*s3 + s4
    mulsd %xmm7, %xmm7              # xmm7 = (3*s2 - 4*s3 + s4)^2
    
    movsd .LC5(%rip), %xmm9
    mulsd %xmm7, %xmm9              # xmm9 = 1/4 * (...)^2
    addsd %xmm9, %xmm8              # xmm8 = b3
    movsd %xmm8, 16(%rsp)           # save b3
    
    # Compute tau = |b1 - b3|
    movsd (%rsp), %xmm7             # xmm7 = b1
    subsd 16(%rsp), %xmm7           # xmm7 = b1 - b3
    andpd .LC6(%rip), %xmm7         # xmm7 = |b1 - b3|
    movsd %xmm7, 24(%rsp)           # save tau
    
    # Compute c1, c2, c3
    movsd .LC7(%rip), %xmm9         # xmm9 = 1e-36
    
    movsd (%rsp), %xmm7             # xmm7 = b1
    addsd %xmm9, %xmm7             # xmm7 = b1 + 1e-36
    movsd 24(%rsp), %xmm8          # xmm8 = tau
    divsd %xmm7, %xmm8             # xmm8 = tau / (b1 + 1e-36)
    movsd .LC1(%rip), %xmm7
    addsd %xmm8, %xmm7             # xmm7 = c1
    movsd %xmm7, 32(%rsp)          # save c1
    
    movsd 8(%rsp), %xmm7           # xmm7 = b2
    addsd %xmm9, %xmm7             # xmm7 = b2 + 1e-36
    movsd 24(%rsp), %xmm8          # xmm8 = tau
    divsd %xmm7, %xmm8             # xmm8 = tau / (b2 + 1e-36)
    movsd .LC1(%rip), %xmm7
    addsd %xmm8, %xmm7             # xmm7 = c2
    movsd %xmm7, 40(%rsp)          # save c2
    
    movsd 16(%rsp), %xmm7          # xmm7 = b3
    addsd %xmm9, %xmm7             # xmm7 = b3 + 1e-36
    movsd 24(%rsp), %xmm8          # xmm8 = tau
    divsd %xmm7, %xmm8             # xmm8 = tau / (b3 + 1e-36)
    movsd .LC1(%rip), %xmm7
    addsd %xmm8, %xmm7             # xmm7 = c3
    movsd %xmm7, 48(%rsp)          # save c3
    
    # Right face: ak = dk * ck with (d1, d2, d3) = (0.1, 0.6, 0.3)
    movsd .LC8(%rip), %xmm7        # xmm7 = 0.1
    movsd 32(%rsp), %xmm8
    mulsd %xmm8, %xmm7             # xmm7 = a1
    
    movsd .LC9(%rip), %xmm8        # xmm8 = 0.6
    movsd 40(%rsp), %xmm10
    mulsd %xmm10, %xmm8            # xmm8 = a2
    
    movsd .LC10(%rip), %xmm10      # xmm10 = 0.3
    movsd 48(%rsp), %xmm11
    mulsd %xmm11, %xmm10           # xmm10 = a3
    
    movsd %xmm7, 56(%rsp)          # save a1
    movsd %xmm8, 64(%rsp)          # save a2
    movsd %xmm10, 72(%rsp)         # save a3
    
    addsd %xmm8, %xmm7
    addsd %xmm10, %xmm7            # xmm7 = sum
    movsd %xmm7, 80(%rsp)          # save sum
    
    # Right face reconstruction
    # r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + w2 * (-s1 + 5*s2 + 2*s3)/6 + w3 * (2*s2 + 5*s3 - s4)/6
    
    xorpd %xmm7, %xmm7
    
    # First term
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8             # 2*s0
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8            # 2*s0 - 7*s1
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8            # 2*s0 - 7*s1 + 11*s2
    
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm8            # divide by 6
    
    movsd 56(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    divsd %xmm10, %xmm9           # w1
    mulsd %xmm9, %xmm8            # w1 * term1
    addsd %xmm8, %xmm7            # accumulate
    
    # Second term
    subsd %xmm3, %xmm3
    subsd %xmm3, %xmm3            # -s1 (0 - s1)
    movsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8           # -s1 + 5*s2
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8            # -s1 + 5*s2 + 2*s3
    
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm8            # divide by 6
    
    movsd 64(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    divsd %xmm10, %xmm9           # w2
    mulsd %xmm9, %xmm8            # w2 * term2
    addsd %xmm8, %xmm7            # accumulate
    
    # Third term
    movsd %xmm4, %xmm8
    addsd %xmm4, %xmm8            # 2*s2
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8            # 2*s2 + 5*s3
    subsd %xmm6, %xmm8            # 2*s2 + 5*s3 - s4
    
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm8            # divide by 6
    
    movsd 72(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    divsd %xmm10, %xmm9           # w3
    mulsd %xmm9, %xmm8            # w3 * term3
    addsd %xmm8, %xmm7            # r = sum
    
    # Apply flattening
    movsd %xmm0, %xmm8            # f
    mulsd %xmm8, %xmm7            # f * r
    
    movsd .LC1(%rip), %xmm9
    subsd %xmm8, %xmm9            # 1 - f
    movsd %xmm4, %xmm10           # s2
    mulsd %xmm9, %xmm10           # (1-f)*s2
    addsd %xmm10, %xmm7           # r = f*r + (1-f)*s2
    
    movsd %xmm7, 56(%rsp)         # save r
    
    # Left face: ak = dk * ck with (d1, d2, d3) = (0.3, 0.6, 0.1)
    movsd .LC10(%rip), %xmm7       # xmm7 = 0.3
    movsd 32(%rsp), %xmm8
    mulsd %xmm8, %xmm7            # xmm7 = a1
    
    movsd .LC9(%rip), %xmm8        # xmm8 = 0.6
    movsd 40(%rsp), %xmm10
    mulsd %xmm10, %xmm8           # xmm8 = a2
    
    movsd .LC8(%rip), %xmm10       # xmm10 = 0.1
    movsd 48(%rsp), %xmm11
    mulsd %xmm11, %xmm10          # xmm10 = a3
    
    movsd %xmm7, 56(%rsp)         # save a1 temp
    movsd %xmm8, 64(%rsp)         # save a2 temp
    movsd %xmm10, 72(%rsp)        # save a3 temp
    
    addsd %xmm8, %xmm7
    addsd %xmm10, %xmm7           # xmm7 = sum
    movsd %xmm7, 80(%rsp)         # save sum
    
    xorpd %xmm7, %xmm7
    
    # First term: w1 * (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm2, %xmm8
    subsd %xmm8, %xmm8            # 0 - s0
    addsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    addsd %xmm3, %xmm8            # -s0 + 5*s1
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8            # -s0 + 5*s1 + 2*s2
    
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm8            # divide by 6
    
    movsd 56(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    divsd %xmm10, %xmm9           # w1
    mulsd %xmm9, %xmm8            # w1 * term1
    addsd %xmm8, %xmm7            # accumulate
    
    # Second term: w2 * (2*s1 + 5*s2 - s3)/6
    movsd %xmm3, %xmm8
    addsd %xmm3, %xmm8            # 2*s1
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8            # 2*s1 + 5*s2
    subsd %xmm5, %xmm8            # 2*s1 + 5*s2 - s3
    
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm8            # divide by 6
    
    movsd 64(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    divsd %xmm10, %xmm9           # w2
    mulsd %xmm9, %xmm8            # w2 * term2
    addsd %xmm8, %xmm7            # accumulate
    
    # Third term: w3 * (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8            # 11*s2
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8            # 11*s2 - 7*s3
    addsd %xmm6, %xmm8
    addsd %xmm6, %xmm8            # 11*s2 - 7*s3 + 2*s4
    
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm8            # divide by 6
    
    movsd 72(%rsp), %xmm9
    movsd 80(%rsp), %xmm10
    divsd %xmm10, %xmm9           # w3
    mulsd %xmm9, %xmm8            # w3 * term3
    addsd %xmm8, %xmm7            # l = sum
    
    # Apply flattening
    movsd %xmm0, %xmm8            # f
    mulsd %xmm8, %xmm7            # f * l
    
    movsd .LC1(%rip), %xmm9
    subsd %xmm8, %xmm9            # 1 - f
    movsd %xmm4, %xmm10           # s2
    mulsd %xmm9, %xmm10           # (1-f)*s2
    addsd %xmm10, %xmm7           # l = f*l + (1-f)*s2
    
    movsd %xmm7, 64(%rsp)         # save l
    
    # Monotonicity check: if (r - s2) * (s2 - l) <= 0: r <- s2; l <- s2
    movsd 56(%rsp), %xmm7         # r
    subsd %xmm4, %xmm7            # r - s2
    
    movsd %xmm4, %xmm8            # s2
    movsd 64(%rsp), %xmm9         # l
    subsd %xmm9, %xmm8            # s2 - l
    
    mulsd %xmm8, %xmm7            # (r - s2) * (s2 - l)
    
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    ja .Lskip_mono
    
    movsd %xmm4, 56(%rsp)         # r = s2
    movsd %xmm4, 64(%rsp)         # l = s2
    
.Lskip_mono:
    # Store results
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %rcx, %rax
    
    movsd 56(%rsp), %xmm7
    movsd %xmm7, (%rbx,%rax)      # qp[7*i + v]
    
    movsd 64(%rsp), %xmm7
    movsd %xmm7, (%r15,%rax)      # qm[7*i + v]
    
    inc %r11
    jmp .Lloop_vars
    
.Lnext_cell:
    # Apply limits for cell i
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    
    movsd -8(%rbp), %xmm0         # smalldens
    movsd -16(%rbp), %xmm1        # smallpres
    
    # qp density
    movsd (%rbx,%rax), %xmm2
    comisd %xmm0, %xmm2
    jae .Lqp_dens_ok
    movsd %xmm0, (%rbx,%rax)
.Lqp_dens_ok:
    
    # qm density
    movsd (%r15,%rax), %xmm2
    comisd %xmm0, %xmm2
    jae .Lqm_dens_ok
    movsd %xmm0, (%r15,%rax)
.Lqm_dens_ok:
    
    # qp pressure (at offset 32 = 4*8)
    movsd 32(%rbx,%rax), %xmm2
    comisd %xmm1, %xmm2
    jae .Lqp_pres_ok
    movsd %xmm1, 32(%rbx,%rax)
.Lqp_pres_ok:
    
    # qm pressure
    movsd 32(%r15,%rax), %xmm2
    comisd %xmm1, %xmm2
    jae .Lqm_pres_ok
    movsd %xmm1, 32(%r15,%rax)
.Lqm_pres_ok:
    
    inc %r10
    jmp .Lloop_cells
    
.Lend_cells:
    add $88, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC1:  .double 1.0
.LC2:  .double 1.0833333333333333      # 13/12
.LC5:  .double 0.25                     # 1/4
.LC6:  .quad 0x7fffffffffffffff         # sign mask
.LC7:  .double 1e-36
.LC8:  .double 0.1
.LC9:  .double 0.6
.LC10: .double 0.3
.LC13: .double 0.16666666666666666      # 1/6
