.globl gesummv
.type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (n x n matrix, row-major)
    # rdx = B (n x n matrix, row-major)
    # rcx = tmp (n elements)
    # r8 = x (n elements)
    # r9 = y (n elements, output)
    
    test %rdi, %rdi
    jle .Ldone
    
    xor %r10, %r10              # i = 0
    
.Lloop_i:
    cmp %r10, %rdi
    jge .Ldone
    
    xorpd %xmm2, %xmm2          # tmp[i] accumulator = 0.0
    xorpd %xmm3, %xmm3          # y[i] accumulator = 0.0
    
    xor %r11, %r11              # j = 0
    
.Lloop_j:
    cmp %r11, %rdi
    jge .Lend_loop_j
    
    # Compute index = i*n + j
    mov %r10, %rax
    imul %rdi, %rax             # rax = i * n
    add %r11, %rax              # rax = i*n + j
    
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm4
    
    # Accumulate tmp[i] += A[i*n + j] * x[j]
    movsd (%rsi, %rax, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # Accumulate y[i] += B[i*n + j] * x[j]
    movsd (%rdx, %rax, 8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r11
    jmp .Lloop_j
    
.Lend_loop_j:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4          # xmm4 = alpha * tmp[i]
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5          # xmm5 = beta * y[i]
    
    addsd %xmm5, %xmm4          # xmm4 = alpha * tmp[i] + beta * y[i]
    
    # Store y[i]
    movsd %xmm4, (%r9, %r10, 8)
    
    inc %r10
    jmp .Lloop_i
    
.Ldone:
    ret
