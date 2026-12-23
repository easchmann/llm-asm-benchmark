.globl syrk

syrk:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = m
    # rdx = C
    # rcx = A
    # xmm0 = alpha
    # xmm1 = beta
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp              # Space for alpha and beta
    
    # Save alpha and beta
    movsd %xmm0, -40(%rbp)      # alpha at -40(%rbp)
    movsd %xmm1, -48(%rbp)      # beta at -48(%rbp)
    
    movq %rdi, %r12             # r12 = n
    movq %rsi, %r13             # r13 = m
    movq %rdx, %r14             # r14 = C
    movq %rcx, %r15             # r15 = A
    
    xorq %r8, %r8               # r8 = i (loop counter)
    
.loop_i:
    cmpq %r12, %r8
    jge .done
    
    xorq %r9, %r9               # r9 = j (loop counter)
    
.loop_j:
    cmpq %r8, %r9
    jg .next_i
    
    # Load C[i][j]
    movq %r8, %rax
    imulq %r12, %rax            # rax = i * n
    addq %r9, %rax              # rax = i * n + j
    movsd (%r14, %rax, 8), %xmm2   # xmm2 = C[i][j]
    
    # Compute dot product: sum_k A[i][k] * A[j][k]
    xorpd %xmm3, %xmm3          # xmm3 = accumulator (sum)
    
    xorq %r10, %r10             # r10 = k (loop counter)
    
.loop_k:
    cmpq %r13, %r10
    jge .end_k
    
    # Load A[i][k]
    movq %r8, %rax
    imulq %r13, %rax            # rax = i * m
    addq %r10, %rax             # rax = i * m + k
    movsd (%r15, %rax, 8), %xmm4   # xmm4 = A[i][k]
    
    # Load A[j][k]
    movq %r9, %rax
    imulq %r13, %rax            # rax = j * m
    addq %r10, %rax             # rax = j * m + k
    movsd (%r15, %rax, 8), %xmm5   # xmm5 = A[j][k]
    
    # Multiply and accumulate
    mulsd %xmm5, %xmm4          # xmm4 = A[i][k] * A[j][k]
    addsd %xmm4, %xmm3          # xmm3 += A[i][k] * A[j][k]
    
    incq %r10
    jmp .loop_k
    
.end_k:
    # Compute: beta * C[i][j] + alpha * sum
    movsd -40(%rbp), %xmm0      # xmm0 = alpha
    movsd -48(%rbp), %xmm1      # xmm1 = beta
    
    movsd %xmm2, %xmm6          # xmm6 = C[i][j]
    mulsd %xmm1, %xmm6          # xmm6 = beta * C[i][j]
    mulsd %xmm0, %xmm3          # xmm3 = alpha * sum
    addsd %xmm3, %xmm6          # xmm6 = result
    
    # Store result back to C[i][j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movsd %xmm6, (%r14, %rax, 8)
    
    incq %r9
    jmp .loop_j
    
.next_i:
    incq %r8
    jmp .loop_i
    
.done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
