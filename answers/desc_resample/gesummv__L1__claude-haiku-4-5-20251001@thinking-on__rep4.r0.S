.globl gesummv
.type gesummv, @function
gesummv:
    push %rbx
    
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (n x n matrix, row-major)
    # rdx = B (n x n matrix, row-major)
    # rcx = tmp (n elements)
    # r8 = x (n elements)
    # r9 = y (n elements, output)
    
    # Outer loop: for i = 0 to n-1
    xorq %rax, %rax
    
.loop_i:
    cmp %rax, %rdi
    jge .end
    
    # Initialize tmp_sum and y_sum to 0
    pxor %xmm2, %xmm2
    pxor %xmm3, %xmm3
    
    # Inner loop: for j = 0 to n-1
    xorq %rbx, %rbx
    
.loop_j:
    cmp %rbx, %rdi
    jge .end_j
    
    # Compute index i*n + j in r10
    movq %rax, %r10
    imulq %rdi, %r10
    addq %rbx, %r10
    
    # tmp_sum += A[i*n + j] * x[j]
    movsd (%rsi, %r10, 8), %xmm4
    movsd (%r8, %rbx, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    # y_sum += B[i*n + j] * x[j]
    movsd (%rdx, %r10, 8), %xmm4
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    addq $1, %rbx
    jmp .loop_j
    
.end_j:
    # tmp[i] = tmp_sum
    movsd %xmm2, (%rcx, %rax, 8)
    
    # y[i] = alpha * tmp[i] + beta * y_sum
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r9, %rax, 8)
    
    addq $1, %rax
    jmp .loop_i
    
.end:
    pop %rbx
    ret
