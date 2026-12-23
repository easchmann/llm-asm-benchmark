.text
.globl atax
atax:
    push %rbx
    
    # Initialize y to 0
    pxor %xmm0, %xmm0
    xor %rax, %rax
    
.init_y:
    cmp %rsi, %rax
    jge .init_y_done
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .init_y
    
.init_y_done:
    
    # Main loop over rows i
    xor %rax, %rax
    
.loop_i:
    cmp %rdi, %rax
    jge .loop_i_end
    
    # Compute tmp[i] = sum of A[i][j] * x[j]
    pxor %xmm0, %xmm0
    
    # Base offset for row i: i*n
    mov %rax, %r10
    imul %rsi, %r10
    
    xor %rbx, %rbx
    
.sum_loop:
    cmp %rsi, %rbx
    jge .sum_done
    
    # Compute element index: (i*n + j)*8
    mov %r10, %r11
    add %rbx, %r11
    shl $3, %r11
    
    movsd (%rdx, %r11), %xmm1
    movsd (%rcx, %rbx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp .sum_loop
    
.sum_done:
    
    # Store tmp[i]
    movsd %xmm0, (%r9, %rax, 8)
    
    # Update y[j] += A[i][j] * tmp[i]
    xor %rbx, %rbx
    
.update_loop:
    cmp %rsi, %rbx
    jge .update_done
    
    # Compute element index: (i*n + j)*8
    mov %r10, %r11
    add %rbx, %r11
    shl $3, %r11
    
    movsd (%rdx, %r11), %xmm1
    movsd (%r9, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd (%r8, %rbx, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rbx, 8)
    
    inc %rbx
    jmp .update_loop
    
.update_done:
    
    inc %rax
    jmp .loop_i
    
.loop_i_end:
    
    pop %rbx
    ret
