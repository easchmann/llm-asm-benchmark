.globl gesummv

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters for later use
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = A
    mov %rdx, %r14          # r14 = B
    mov %rcx, %r15          # r15 = tmp
    # r8 = x (already there)
    # r9 = y (already there)
    # xmm0 = alpha, xmm1 = beta (already in place)
    
    xor %rbx, %rbx          # rbx = i (row counter)
    
.loop_i:
    cmp %r12, %rbx
    jge .done
    
    # Compute tmp[i] = alpha * (A * x)[i]
    # and y[i] = beta * (B * x)[i] + tmp[i]
    
    pxor %xmm2, %xmm2       # accumulator for A*x
    pxor %xmm3, %xmm3       # accumulator for B*x
    
    xor %rcx, %rcx          # rcx = j (column counter)
    
.loop_j:
    cmp %r12, %rcx
    jge .end_loop_j
    
    # Calculate offset: i*n + j
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax
    
    # Load A[i*n + j]
    movsd (%r13,%rax,8), %xmm4
    
    # Load B[i*n + j]
    movsd (%r14,%rax,8), %xmm5
    
    # Load x[j]
    movsd (%r8,%rcx,8), %xmm6
    
    # Multiply and accumulate for A*x
    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm2
    
    # Multiply and accumulate for B*x
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm3
    
    inc %rcx
    jmp .loop_j
    
.end_loop_j:
    # Calculate offset for tmp and y: i
    mov %rbx, %rax
    
    # Scale accumulator for A*x by alpha and store in tmp[i]
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, (%r15,%rax,8)
    
    # Scale accumulator for B*x by beta
    mulsd %xmm1, %xmm3
    
    # Add tmp[i] to get final result and store in y[i]
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r9,%rax,8)
    
    inc %rbx
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
