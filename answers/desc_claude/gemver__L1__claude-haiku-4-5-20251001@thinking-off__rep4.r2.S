.text
.globl gemver

gemver:
    # Arguments (System V calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # Stack: return address, then w, x, y, z
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Save registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    
    # Get additional arguments from stack (relative to rbp)
    # rbp+16 = w, rbp+24 = x, rbp+32 = y, rbp+40 = z
    movq 16(%rbp), %r10     # w
    movq 24(%rbp), %r11     # x
    movq 32(%rbp), %r12     # y
    movq 40(%rbp), %r13     # z
    
    # Save alpha and beta on stack
    movsd %xmm0, (%rsp)     # alpha at rsp+0
    movsd %xmm1, 8(%rsp)    # beta at rsp+8
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, r12 = y, r13 = z
    
    # Phase 1: Update A
    # A[i][j] = A[i][j] + u1[i] * v1[j] + u2[i] * v2[j]
    xorq %r14, %r14         # i = 0
    
.loop_i_a:
    cmpq %rdi, %r14
    jge .end_loop_i_a
    
    xorq %r15, %r15         # j = 0
    movsd (%rdx, %r14, 8), %xmm2   # u1[i]
    movsd (%r8, %r14, 8), %xmm3    # u2[i]
    
.loop_j_a:
    cmpq %rdi, %r15
    jge .end_loop_j_a
    
    # Calculate offset: i*n + j
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    
    movsd (%rsi, %rax, 8), %xmm4   # A[i][j]
    movsd (%rcx, %r15, 8), %xmm5   # v1[j]
    movsd (%r9, %r15, 8), %xmm6    # v2[j]
    
    mulsd %xmm2, %xmm5             # u1[i] * v1[j]
    mulsd %xmm3, %xmm6             # u2[i] * v2[j]
    addsd %xmm6, %xmm5             # u1[i]*v1[j] + u2[i]*v2[j]
    addsd %xmm5, %xmm4             # A[i][j] + ...
    
    movsd %xmm4, (%rsi, %rax, 8)   # Store back
    
    incq %r15
    jmp .loop_j_a
    
.end_loop_j_a:
    incq %r14
    jmp .loop_i_a
    
.end_loop_i_a:
    # Phase 2: x[i] = x[i] + beta * sum(A[j][i] * y[j])
    xorq %r14, %r14         # i = 0
    movsd 8(%rsp), %xmm1    # beta
    
.loop_i_x1:
    cmpq %rdi, %r14
    jge .end_loop_i_x1
    
    xorpd %xmm4, %xmm4      # sum = 0
    xorq %r15, %r15         # j = 0
    
.loop_j_x1:
    cmpq %rdi, %r15
    jge .end_loop_j_x1
    
    # Calculate offset: j*n + i
    movq %r15, %rax
    imulq %rdi, %rax
    addq %r14, %rax
    
    movsd (%rsi, %rax, 8), %xmm5   # A[j][i]
    movsd (%r12, %r15, 8), %xmm6   # y[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r15
    jmp .loop_j_x1
    
.end_loop_j_x1:
    movsd (%r11, %r14, 8), %xmm5   # x[i]
    mulsd %xmm1, %xmm4             # beta * sum
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11, %r14, 8)
    
    incq %r14
    jmp .loop_i_x1
    
.end_loop_i_x1:
    # Phase 3: x[i] = x[i] + z[i]
    xorq %r14, %r14
    
.loop_i_x2:
    cmpq %rdi, %r14
    jge .end_loop_i_x2
    
    movsd (%r11, %r14, 8), %xmm4   # x[i]
    movsd (%r13, %r14, 8), %xmm5   # z[i]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r11, %r14, 8)
    
    incq %r14
    jmp .loop_i_x2
    
.end_loop_i_x2:
    # Phase 4: w[i] = w[i] + alpha * sum(A[i][j] * x[j])
    xorq %r14, %r14         # i = 0
    movsd (%rsp), %xmm0     # alpha
    
.loop_i_w:
    cmpq %rdi, %r14
    jge .end_loop_i_w
    
    xorpd %xmm4, %xmm4      # sum = 0
    xorq %r15, %r15         # j = 0
    
.loop_j_w:
    cmpq %rdi, %r15
    jge .end_loop_j_w
    
    # Calculate offset: i*n + j
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    
    movsd (%rsi, %rax, 8), %xmm5   # A[i][j]
    movsd (%r11, %r15, 8), %xmm6   # x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %r15
    jmp .loop_j_w
    
.end_loop_j_w:
    movsd (%r10, %r14, 8), %xmm5   # w[i]
    mulsd %xmm0, %xmm4             # alpha * sum
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10, %r14, 8)
    
    incq %r14
    jmp .loop_i_w
    
.end_loop_i_w:
    # Restore registers and return
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    leave
    ret
