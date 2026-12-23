.globl atax
atax:
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (pointer to m x n matrix, row-major)
    # rcx = x (pointer to n-element vector)
    # r8 = y (pointer to n-element vector, output)
    # r9 = tmp (pointer to m-element vector, scratch)
    
    # Initialize y to zeros
    test %rsi, %rsi
    jle .main_loop_start
    
    xorpd %xmm0, %xmm0
    xor %r10, %r10
.init_y_loop:
    cmp %rsi, %r10
    jge .main_loop_start
    movsd %xmm0, (%r8, %r10, 8)
    inc %r10
    jmp .init_y_loop
    
.main_loop_start:
    test %rdi, %rdi
    jle .done
    
    xor %rax, %rax
.outer_loop:
    cmp %rdi, %rax
    jge .done
    
    # Compute tmp[i] = A[i,:] dot x
    xorpd %xmm0, %xmm0
    xor %r10, %r10
.inner_loop_1:
    cmp %rsi, %r10
    jge .inner_loop_1_end
    
    # Calculate offset: i*n + j
    mov %rax, %r11
    imul %rsi, %r11
    add %r10, %r11
    
    # Load A[i*n+j] and x[j], multiply and accumulate
    movsd (%rdx, %r11, 8), %xmm1
    movsd (%rcx, %r10, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r10
    jmp .inner_loop_1
    
.inner_loop_1_end:
    # Store tmp[i]
    movsd %xmm0, (%r9, %rax, 8)
    
    # Accumulate into y: y[j] += A[i,j] * tmp[i]
    xor %r10, %r10
.inner_loop_2:
    cmp %rsi, %r10
    jge .inner_loop_2_end
    
    # Calculate offset: i*n + j
    mov %rax, %r11
    imul %rsi, %r11
    add %r10, %r11
    
    # Load A[i*n+j], multiply by tmp[i], add to y[j]
    movsd (%rdx, %r11, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8, %r10, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %r10, 8)
    
    inc %r10
    jmp .inner_loop_2
    
.inner_loop_2_end:
    inc %rax
    jmp .outer_loop
    
.done:
    ret
