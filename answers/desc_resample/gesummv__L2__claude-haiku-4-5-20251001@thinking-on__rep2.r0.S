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
    
    test %rdi, %rdi
    jz .done
    
    xor %r10, %r10                  # i = 0
    
.loop_i:
    cmp %r10, %rdi
    jge .done
    
    # Compute A[i] · x and B[i] · x in a single pass through x
    xorpd %xmm2, %xmm2              # Ax accumulator
    xorpd %xmm3, %xmm3              # Bx accumulator
    xor %r11, %r11                  # j = 0
    
.loop_j:
    cmp %r11, %rdi
    jge .row_done
    
    # Compute linear index i*n + j
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    # Load A[i*n + j], B[i*n + j], x[j]
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%rdx, %rax, 8), %xmm5
    movsd (%r8, %r11, 8), %xmm6
    
    # Ax += A[i*n + j] * x[j]
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    # Bx += B[i*n + j] * x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r11
    jmp .loop_j
    
.row_done:
    # tmp[i] = Ax
    movsd %xmm2, (%rcx, %r10, 8)
    
    # Compute y[i] = alpha * Ax + beta * Bx
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4              # xmm4 = alpha * Ax
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5              # xmm5 = beta * Bx
    
    addsd %xmm5, %xmm4              # xmm4 = alpha * Ax + beta * Bx
    
    # Store y[i]
    movsd %xmm4, (%r9, %r10, 8)
    
    inc %r10
    jmp .loop_i
    
.done:
    ret
