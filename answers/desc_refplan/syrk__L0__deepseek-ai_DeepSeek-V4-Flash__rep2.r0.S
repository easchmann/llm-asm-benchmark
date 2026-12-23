.globl syrk

.text
syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save original n, m, C, A
    movq %rdi, %r13   # n
    movq %rsi, %r14   # m
    movq %rdx, %r15   # C
    movq %rcx, %r12   # A
    
    # rbx = m & -4 (number of 4-element chunks)
    movq %r14, %rbx
    andq $-4, %rbx
    
    # r9 = C (current row of C) - starts at C
    movq %r15, %r9
    
    # r11 = i (row index)
    xorq %r11, %r11
    
row_loop_outer:
    cmpq %r13, %r11
    jge done_outer
    
    # r8 = row i of A = A + i*m*8
    movq %r12, %r8
    movq %r11, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r8
    
    # r10 = row j=0 of A = A
    movq %r12, %r10
    
    # rdi = j (column index)
    xorq %rdi, %rdi
    
col_loop_outer:
    cmpq %r11, %rdi
    jg next_row_outer
    
    # Compute dot product of A[i][*] and A[j][*]
    vxorpd %ymm2, %ymm2, %ymm2
    xorq %rax, %rax
    
    # Vector part (4 elements at a time)
    cmpq $0, %rbx
    je scalar_tail
    
vector_loop:
    cmpq %rbx, %rax
    jge scalar_tail
    
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    
    addq $4, %rax
    jmp vector_loop
    
scalar_tail:
    # Reduce ymm2 to scalar in xmm5
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, %xmm5
    
    # Scalar tail for remaining elements
    cmpq %r14, %rax
    jge apply_beta_val
    
tail_loop_outer:
    cmpq %r14, %rax
    jge apply_beta_val
    
    vmovsd (%r8,%rax,8), %xmm6
    vmovsd (%r10,%rax,8), %xmm7
    vmulsd %xmm6, %xmm7, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    
    incq %rax
    jmp tail_loop_outer
    
apply_beta_val:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmovsd (%r9,%rdi,8), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6   # beta * C[i][j]
    vmulsd %xmm0, %xmm5, %xmm7   # alpha * d
    vaddsd %xmm7, %xmm6, %xmm6   # sum
    vmovsd %xmm6, (%r9,%rdi,8)   # store back
    
    # Increment j
    incq %rdi
    
    # Update r10 to point to row j: r10 = A + j*m*8
    movq %r12, %r10
    movq %rdi, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq %rax, %r10
    
    jmp col_loop_outer
    
next_row_outer:
    # Advance r9 by 8*n (to next row of C)
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r9
    
    # Increment i
    incq %r11
    
    jmp row_loop_outer
    
done_outer:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
