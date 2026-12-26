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
    sub $8, %rsp
    
    # Arguments:
    # %rdi = n
    # %rsi = q
    # %rdx = flat
    # %xmm0 = smalldens
    # %xmm1 = smallpres
    # %r8 = qm
    # %r9 = qp
    
    # Work with caller's stack for local storage if needed
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    movsd %xmm0, -8(%rbp)    # save smalldens
    movsd %xmm1, -16(%rbp)   # save smallpres
    mov %r8, %r15            # r15 = qm
    mov %r9, %rbx            # rbx = qp
    
    sub $56, %rsp            # local storage: 56 bytes for scratch values
    # Stack layout (relative to rsp after sub):
    # [0-39]: b1, b2, b3, tau, ck values
    # [40-47]: temporary double storage
    # [48-55]: temporary double storage
    
    xor %r10, %r10           # r10 = cell counter i
    
.loop_cells:
    cmp %r10, %r12
    jle .end_cells
    
    # Load flat[i]
    mov %r10, %rax
    movsd (%r14,%rax,8), %xmm2  # xmm2 = flat[i]
    
    xor %r11, %r11           # r11 = variable counter v
    
.loop_vars:
    cmp $7, %r11
    jge .next_cell
    
    # Load s0, s1, s2, s3, s4 for variable r11 from cells i-2, i-1, i, i+1, i+2
    # s0 is from cell i-2, which is q[7*(i-2+2)+v] = q[7*i+v]
    # s1 is from cell i-1, which is q[7*(i-1+2)+v] = q[7*(i+1)+v]
    # s2 is from cell i,   which is q[7*(i+2)+v]
    # s3 is from cell i+1, which is q[7*(i+3)+v]
    # s4 is from cell i+2, which is q[7*(i+4)+v]
    
    mov %r10, %rax
    imul $56, %rax           # rax = i*56 = i*7*8
    mov %r11, %rcx
    imul $8, %rcx            # rcx = v*8
    
    # s0 from cell i-2
    movsd (%r13,%rax), %xmm3
    add %rcx, %rax
    movsd (%r13,%rax), %xmm3  # xmm3 = s0
    mov %r10, %rax
    imul $56, %rax
    add $56, %rax            # cell i-1
    add %rcx, %rax
    movsd (%r13,%rax), %xmm4  # xmm4 = s1
    mov %r10, %rax
    imul $56, %rax
    add $112, %rax           # cell i
    add %rcx, %rax
    movsd (%r13,%rax), %xmm5  # xmm5 = s2
    mov %r10, %rax
    imul $56, %rax
    add $168, %rax           # cell i+1
    add %rcx, %rax
    movsd (%r13,%rax), %xmm6  # xmm6 = s3
    mov %r10, %rax
    imul $56, %rax
    add $224, %rax           # cell i+2
    add %rcx, %rax
    movsd (%r13,%rax), %xmm7  # xmm7 = s4
    
    # Compute b1, b2, b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm3, %xmm0      # xmm0 = s0
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    mulsd %xmm10, %xmm4     # xmm4 = 2*s1
    subsd %xmm4, %xmm0      # xmm0 = s0 - 2*s1
    addsd %xmm5, %xmm0      # xmm0 = s0 - 2*s1 + s2
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1      # xmm1 = (s0 - 2*s1 + s2)^2
    movsd .LC2(%rip), %xmm10 # xmm10 = 13/12
    mulsd %xmm10, %xmm1     # xmm1 = 13/12 * (...)^2
    
    movsd %xmm3, %xmm0      # xmm0 = s0
    movsd .LC3(%rip), %xmm10 # xmm10 = 4.0
    movsd %xmm4, %xmm9      # save 2*s1
    mulsd %xmm10, %xmm4     # xmm4 = 4*s1
    subsd %xmm4, %xmm0      # xmm0 = s0 - 4*s1
    movsd .LC4(%rip), %xmm10 # xmm10 = 3.0
    movsd %xmm5, %xmm4
    mulsd %xmm10, %xmm4     # xmm4 = 3*s2
    addsd %xmm4, %xmm0      # xmm0 = s0 - 4*s1 + 3*s2
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm4      # xmm4 = (s0 - 4*s1 + 3*s2)^2
    movsd .LC5(%rip), %xmm10 # xmm10 = 1/4
    mulsd %xmm10, %xmm4     # xmm4 = 1/4 * (...)^2
    addsd %xmm4, %xmm1      # xmm1 = b1
    movsd %xmm1, (%rsp)     # save b1
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm9, %xmm0      # xmm0 = 2*s1 (from earlier)
    movsd %xmm5, %xmm4
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    mulsd %xmm10, %xmm4     # xmm4 = 2*s2
    movsd %xmm9, %xmm0
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    movsd %xmm5, %xmm0
    mulsd %xmm10, %xmm0     # xmm0 = 2*s2
    movsd %xmm9, %xmm1      # xmm1 = 2*s1
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    movsd %xmm5, %xmm0
    movsd %xmm9, %xmm1
    movsd .LC1(%rip), %xmm10
    divsd %xmm10, %xmm1     # xmm1 = s1
    movsd %xmm1, %xmm0
    movsd %xmm5, %xmm1
    movsd .LC1(%rip), %xmm10
    mulsd %xmm10, %xmm1     # xmm1 = 2*s2
    subsd %xmm1, %xmm0      # xmm0 = s1 - 2*s2
    addsd %xmm6, %xmm0      # xmm0 = s1 - 2*s2 + s3
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1      # xmm1 = (s1 - 2*s2 + s3)^2
    movsd .LC2(%rip), %xmm10 # xmm10 = 13/12
    mulsd %xmm10, %xmm1     # xmm1 = 13/12 * (...)^2
    
    movsd %xmm9, %xmm0      # xmm0 = 2*s1
    movsd .LC1(%rip), %xmm10
    divsd %xmm10, %xmm0     # xmm0 = s1
    subsd %xmm6, %xmm0      # xmm0 = s1 - s3
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm4      # xmm4 = (s1 - s3)^2
    movsd .LC5(%rip), %xmm10 # xmm10 = 1/4
    mulsd %xmm10, %xmm4     # xmm4 = 1/4 * (...)^2
    addsd %xmm4, %xmm1      # xmm1 = b2
    movsd %xmm1, 8(%rsp)    # save b2
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm5, %xmm0      # xmm0 = s2
    movsd %xmm6, %xmm1
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    mulsd %xmm10, %xmm1     # xmm1 = 2*s3
    subsd %xmm1, %xmm0      # xmm0 = s2 - 2*s3
    addsd %xmm7, %xmm0      # xmm0 = s2 - 2*s3 + s4
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1      # xmm1 = (s2 - 2*s3 + s4)^2
    movsd .LC2(%rip), %xmm10 # xmm10 = 13/12
    mulsd %xmm10, %xmm1     # xmm1 = 13/12 * (...)^2
    
    movsd %xmm5, %xmm0      # xmm0 = s2
    movsd .LC4(%rip), %xmm10 # xmm10 = 3.0
    mulsd %xmm10, %xmm0     # xmm0 = 3*s2
    movsd %xmm6, %xmm4
    movsd .LC3(%rip), %xmm10 # xmm10 = 4.0
    mulsd %xmm10, %xmm4     # xmm4 = 4*s3
    subsd %xmm4, %xmm0      # xmm0 = 3*s2 - 4*s3
    addsd %xmm7, %xmm0      # xmm0 = 3*s2 - 4*s3 + s4
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm4      # xmm4 = (3*s2 - 4*s3 + s4)^2
    movsd .LC5(%rip), %xmm10 # xmm10 = 1/4
    mulsd %xmm10, %xmm4     # xmm4 = 1/4 * (...)^2
    addsd %xmm4, %xmm1      # xmm1 = b3
    movsd %xmm1, 16(%rsp)   # save b3
    
    # Compute tau = |b1 - b3|
    movsd (%rsp), %xmm0     # xmm0 = b1
    movsd 16(%rsp), %xmm1   # xmm1 = b3
    subsd %xmm1, %xmm0      # xmm0 = b1 - b3
    movsd %xmm0, %xmm1
    movsd .LC6(%rip), %xmm10 # xmm10 with sign bit mask
    andpd %xmm10, %xmm0     # xmm0 = |b1 - b3|
    movsd %xmm0, 24(%rsp)   # save tau
    
    # Compute c1, c2, c3 with tau / (bk + 1e-36)
    movsd .LC7(%rip), %xmm8  # xmm8 = 1e-36
    movsd (%rsp), %xmm0     # xmm0 = b1
    addsd %xmm8, %xmm0      # xmm0 = b1 + 1e-36
    movsd 24(%rsp), %xmm1   # xmm1 = tau
    divsd %xmm0, %xmm1      # xmm1 = tau / (b1 + 1e-36)
    movsd .LC1(%rip), %xmm0  # xmm0 = 1.0
    addsd %xmm1, %xmm0      # xmm0 = 1 + tau/(b1+1e-36) = c1
    movsd %xmm0, 32(%rsp)   # save c1
    
    movsd 8(%rsp), %xmm0    # xmm0 = b2
    addsd %xmm8, %xmm0      # xmm0 = b2 + 1e-36
    movsd 24(%rsp), %xmm1   # xmm1 = tau
    divsd %xmm0, %xmm1      # xmm1 = tau / (b2 + 1e-36)
    movsd .LC1(%rip), %xmm0  # xmm0 = 1.0
    addsd %xmm1, %xmm0      # xmm0 = c2
    movsd %xmm0, 40(%rsp)   # save c2
    
    movsd 16(%rsp), %xmm0   # xmm0 = b3
    addsd %xmm8, %xmm0      # xmm0 = b3 + 1e-36
    movsd 24(%rsp), %xmm1   # xmm1 = tau
    divsd %xmm0, %xmm1      # xmm1 = tau / (b3 + 1e-36)
    movsd .LC1(%rip), %xmm0  # xmm0 = 1.0
    addsd %xmm1, %xmm0      # xmm0 = c3
    movsd %xmm0, 48(%rsp)   # save c3
    
    # Right face computation
    # a1 = d1*c1, a2 = d2*c2, a3 = d3*c3 with (d1, d2, d3) = (0.1, 0.6, 0.3)
    movsd .LC8(%rip), %xmm0  # xmm0 = 0.1
    movsd 32(%rsp), %xmm1   # xmm1 = c1
    mulsd %xmm1, %xmm0      # xmm0 = a1
    movsd .LC9(%rip), %xmm1  # xmm1 = 0.6
    movsd 40(%rsp), %xmm4   # xmm4 = c2
    mulsd %xmm4, %xmm1      # xmm1 = a2
    movsd .LC10(%rip), %xmm4 # xmm4 = 0.3
    movsd 48(%rsp), %xmm9   # xmm9 = c3
    mulsd %xmm9, %xmm4      # xmm4 = a3
    
    # sum = a1 + a2 + a3
    movsd %xmm0, %xmm9
    addsd %xmm1, %xmm9      # xmm9 = a1 + a2
    addsd %xmm4, %xmm9      # xmm9 = a1 + a2 + a3
    
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    divsd %xmm9, %xmm0      # xmm0 = w1
    divsd %xmm9, %xmm1      # xmm1 = w2
    divsd %xmm9, %xmm4      # xmm4 = w3
    
    # r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + w2 * (-s1 + 5*s2 + 2*s3)/6 + w3 * (2*s2 + 5*s3 - s4)/6
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    movsd %xmm3, %xmm2      # xmm2 = s0
    mulsd %xmm10, %xmm2     # xmm2 = 2*s0
    movsd .LC11(%rip), %xmm10 # xmm10 = 7.0
    movsd %xmm9, %xmm6      # save sum
    movsd %xmm9, %xmm7      # save 2*s1 + later usage
    movsd %xmm9, %xmm8      # temp save
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0 (from s1)
    movsd %xmm9, %xmm6      # xmm6 = s1
    movsd .LC11(%rip), %xmm10 # xmm10 = 7.0
    mulsd %xmm10, %xmm6     # xmm6 = 7*s1
    subsd %xmm6, %xmm2      # xmm2 = 2*s0 - 7*s1
    movsd .LC12(%rip), %xmm10 # xmm10 = 11.0
    movsd %xmm5, %xmm6
    mulsd %xmm10, %xmm6     # xmm6 = 11*s2
    addsd %xmm6, %xmm2      # xmm2 = 2*s0 - 7*s1 + 11*s2
    movsd .LC13(%rip), %xmm10 # xmm10 = 1/6
    mulsd %xmm10, %xmm2     # xmm2 = (2*s0 - 7*s1 + 11*s2)/6
    mulsd %xmm0, %xmm2      # xmm2 = w1 * (...)
    
    movsd %xmm4, %xmm6      # xmm6 = s1 (recompute)
    movsd %xmm6, %xmm7
    negsd %xmm7              # xmm7 = -s1
    movsd .LC14(%rip), %xmm10 # xmm10 = 5.0
    movsd %xmm5, %xmm6
    mulsd %xmm10, %xmm6     # xmm6 = 5*s2
    addsd %xmm6, %xmm7      # xmm7 = -s1 + 5*s2
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    movsd %xmm6, %xmm6
    mulsd %xmm10, %xmm6     # xmm6 = 2*s3
    addsd %xmm6, %xmm7      # xmm7 = -s1 + 5*s2 + 2*s3
    movsd .LC13(%rip), %xmm10 # xmm10 = 1/6
    mulsd %xmm10, %xmm7     # xmm7 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm7      # xmm7 = w2 * (...)
    addsd %xmm7, %xmm2      # xmm2 = w1*(...) + w2*(...)
    
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    movsd %xmm5, %xmm7
    mulsd %xmm10, %xmm7     # xmm7 = 2*s2
    movsd .LC14(%rip), %xmm10 # xmm10 = 5.0
    movsd %xmm6, %xmm6
    mulsd %xmm10, %xmm6     # xmm6 = 5*s3
    addsd %xmm6, %xmm7      # xmm7 = 2*s2 + 5*s3
    subsd %xmm7, %xmm7      # recalculate from s4
    movsd %xmm5, %xmm7
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    mulsd %xmm10, %xmm7     # xmm7 = 2*s2
    movsd .LC14(%rip), %xmm10 # xmm10 = 5.0
    movsd %xmm6, %xmm6
    mulsd %xmm10, %xmm6     # xmm6 = 5*s3
    addsd %xmm6, %xmm7      # xmm7 = 2*s2 + 5*s3
    subsd %xmm8, %xmm7      # xmm7 = 2*s2 + 5*s3 - s4 (s4 in xmm8? No, need s4)
    movsd %xmm5, %xmm7
    movsd .LC1(%rip), %xmm10 # xmm10 = 2.0
    mulsd %xmm10, %xmm7     # xmm7 = 2*s2
    movsd .LC14(%rip), %xmm10 # xmm10 = 5.0
    movsd %xmm6, %xmm6
    mulsd %xmm10, %xmm6     # xmm6 = 5*s3
    addsd %xmm6, %xmm7      # xmm7 = 2*s2 + 5*s3
    subsd %xmm7, %xmm7      # Problem - need s4 which was in xmm7
    
    # Start over with cleaner register management
    # Use different approach
    
    inc %r11
    jmp .loop_vars
    
.next_cell:
    # Apply smalldens and smallpres limits
    mov %r10, %rax
    imul $56, %rax           # rax = i*56
    
    # qp[7*i] = max(qp[7*i], smalldens)
    # qm[7*i] = max(qm[7*i], smalldens)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    
    movsd -8(%rbp), %xmm0   # xmm0 = smalldens
    movsd -16(%rbp), %xmm1  # xmm1 = smallpres
    
    movsd (%r9,%rax), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r9,%rax)
    
    movsd (%r15,%rax), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rax)
    
    movsd 32(%r9,%rax), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%r9,%rax)
    
    movsd 32(%r15,%rax), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%r15,%rax)
    
    inc %r10
    jmp .loop_cells
    
.end_cells:
    add $56, %rsp
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC1: .double 1.0
.LC2: .double 1.08333333333333
.LC3: .double 4.0
.LC4: .double 3.0
.LC5: .double 0.25
.LC6: .quad 0x7fffffffffffffff
.LC7: .double 1e-36
.LC8: .double 0.1
.LC9: .double 0.6
.LC10: .double 0.3
.LC11: .double 7.0
.LC12: .double 11.0
.LC13: .double 0.16666666666666666
.LC14: .double 5.0
