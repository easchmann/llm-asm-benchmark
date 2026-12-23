.globl syrk

syrk:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    
    # Save alpha and beta on stack
    movsd %xmm0, (%rsp)       # (%rsp) = alpha
    movsd %xmm1, 8(%rsp)      # 8(%rsp) = beta
    
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = m
    movq %rdx, %rbx            # rbx = C
    # rcx = A (already set)
    
    xorq %r8, %r8              # r8 = i
    
.loop_i:
    cmpq %r12, %r8
    jge .done
    
    xorq %r9, %r9              # r9 = j
    
.loop_j:
    cmpq %r8, %r9
    jg .next_i
    
    # Compute C[i][j] index: i*n + j
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    
    # Load C[i][j]
    movsd (%rbx, %rax, 8), %xmm2
    
    # Compute dot product: sum_k A[i][k] * A[j][k]
    xorpd %xmm3, %xmm3        # xmm3 = sum
    
    xorq %r10, %r10            # r10 = k
    
.loop_k:
    cmpq %r13, %r10
    jge .end_k
    
    # A[i][k] index: i*m + k
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%rcx, %rax, 8), %xmm4
    
    # A[j][k] index: j*m + k
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%rcx, %rax, 8), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r10
    jmp .loop_k
    
.end_k:
    # Compute: beta * C[i][j] + alpha * sum
    movsd (%rsp), %xmm0        # xmm0 = alpha
    movsd 8(%rsp), %xmm1       # xmm1 = beta
    
    mulsd %xmm0, %xmm3         # xmm3 = alpha * sum
    mulsd %xmm1, %xmm2         # xmm2 = beta * C[i][j]
    addsd %xmm3, %xmm2         # xmm2 = result
    
    # Store result back to C[i][j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movsd %xmm2, (%rbx, %rax, 8)
    
    incq %r9
    jmp .loop_j
    
.next_i:
    incq %r8
    jmp .loop_i
    
.done:
    popq %r13
    popq %r12
    popq %rbx
    addq $32, %rsp
    popq %rbp
    ret
