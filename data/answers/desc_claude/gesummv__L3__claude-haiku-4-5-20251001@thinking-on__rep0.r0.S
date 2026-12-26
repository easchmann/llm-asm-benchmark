.globl gesummv
.text

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Preserve callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .done
    
    # r12 = n
    mov %rdi, %r12
    
    # r13 = 0 (loop counter for rows)
    xor %r13, %r13
    
.loop_i:
    cmp %r12, %r13
    jge .done
    
    # Initialize sums for this row
    xorpd %xmm2, %xmm2  # sum_a = 0 (for A*x)
    xorpd %xmm3, %xmm3  # sum_b = 0 (for B*x)
    
    xor %rbx, %rbx      # j = 0 (loop counter for columns)
    
.loop_j:
    cmp %r12, %rbx
    jge .done_loop_j
    
    # Load x[j]
    movsd (%r8, %rbx, 8), %xmm4
    
    # Compute offset = i*n + j
    mov %r13, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    # Load A[i,j] and accumulate: sum_a += A[i,j] * x[j]
    movsd (%rsi, %rax, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # Load B[i,j] and accumulate: sum_b += B[i,j] * x[j]
    movsd (%rdx, %rax, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %rbx
    jmp .loop_j
    
.done_loop_j:
    # Store tmp[i] = sum_a
    movsd %xmm2, (%rcx, %r13, 8)
    
    # Compute y[i] = alpha * sum_a + beta * sum_b
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9, %r13, 8)
    
    inc %r13
    jmp .loop_i
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
