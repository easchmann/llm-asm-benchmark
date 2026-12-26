.text
.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Save arguments
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = m
    movsd %xmm0, -8(%rbp) # save alpha on stack
    movsd %xmm1, -16(%rbp)# save beta on stack
    mov %rdx, %r14        # r14 = C pointer
    mov %rcx, %r15        # r15 = A pointer
    
    # Main loop: for each row i
    xor %r8, %r8          # r8 = i (row index)
    
.loop_i:
    cmp %r12, %r8
    jge .done
    
    # Inner loop: for each column j of row i (j <= i)
    xor %r9, %r9          # r9 = j (column index)
    
.loop_j:
    cmp %r8, %r9
    jg .next_i
    
    # Compute C[i*n + j]
    # temp = alpha * sum(A[i*m + k] * A[j*m + k] for k in 0..m-1)
    # C[i*n + j] = temp + beta * C[i*n + j]
    
    xorpd %xmm2, %xmm2    # xmm2 = accumulator (sum)
    xor %r10, %r10        # r10 = k (loop counter)
    
.loop_k:
    cmp %r13, %r10
    jge .end_k
    
    # Load A[i*m + k]
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm3
    
    # Load A[j*m + k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop_k
    
.end_k:
    # Scale by alpha
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    # Load C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r14,%rax,8), %xmm3
    
    # Scale by beta and add
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    # Store C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd %xmm2, (%r14,%rax,8)
    
    inc %r9
    jmp .loop_j
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
