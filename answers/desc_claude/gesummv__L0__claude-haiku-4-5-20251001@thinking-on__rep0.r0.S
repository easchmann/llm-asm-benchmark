.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = B
    # r8 = tmp
    # r9 = x
    # [rsp+8] = y (on stack before prologue)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    
    # Load y pointer from stack
    mov 16(%rbp), %r10
    
    xor %rax, %rax          # i = 0
    
.outer_loop:
    cmp %rdi, %rax
    jge .done
    
    # Initialize accumulators for tmp[i] and y[i]
    pxor %xmm2, %xmm2       # tmp_acc = 0.0
    pxor %xmm3, %xmm3       # y_acc = 0.0
    
    xor %rbx, %rbx          # j = 0
    
.inner_loop:
    cmp %rdi, %rbx
    jge .inner_done
    
    # Calculate linear index: i*n + j
    mov %rax, %r11
    imul %rdi, %r11         # r11 = i * n
    add %rbx, %r11          # r11 = i*n + j
    
    # Load A[i*n+j], B[i*n+j], and x[j]
    movsd (%rdx, %r11, 8), %xmm4
    movsd (%rcx, %r11, 8), %xmm5
    movsd (%r9, %rbx, 8), %xmm6
    
    # tmp_acc += A[i*n+j] * x[j]
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    # y_acc += B[i*n+j] * x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    inc %rbx
    jmp .inner_loop
    
.inner_done:
    # Store tmp[i]
    movsd %xmm2, (%r8, %rax, 8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4      # xmm4 = alpha * tmp[i]
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5      # xmm5 = beta * y[i]
    addsd %xmm5, %xmm4      # xmm4 = alpha*tmp[i] + beta*y[i]
    
    # Store y[i]
    movsd %xmm4, (%r10, %rax, 8)
    
    inc %rax
    jmp .outer_loop
    
.done:
    pop %rbx
    pop %rbp
    ret
