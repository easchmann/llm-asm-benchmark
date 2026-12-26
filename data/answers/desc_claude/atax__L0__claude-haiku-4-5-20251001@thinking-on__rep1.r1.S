.section .text
.globl atax

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save callee-saved register
    push %r12
    
    # Initialize y[0..n-1] = 0
    test %rsi, %rsi
    jz .skip_y_init
    
    xor %rax, %rax
    pxor %xmm0, %xmm0
    
.y_init_loop:
    cmp %rax, %rsi
    jle .y_init_done
    movsd %xmm0, (%r8, %rax, 8)
    add $1, %rax
    jmp .y_init_loop
    
.y_init_done:
.skip_y_init:
    
    # Main loop over rows
    test %rdi, %rdi
    jz .done
    
    xor %rax, %rax
    
.i_loop:
    cmp %rax, %rdi
    jle .done
    
    # Compute row offset: i * n
    mov %rax, %r10
    imul %rsi, %r10
    
    # First inner loop: tmp[i] += A[i*n + j] * x[j]
    xor %r11, %r11
    pxor %xmm1, %xmm1
    
.j_loop_1:
    cmp %r11, %rsi
    jle .j_loop_1_done
    
    # Compute element offset: i*n + j
    mov %r10, %r12
    add %r11, %r12
    
    # Load A[i*n + j] and x[j], multiply and accumulate
    movsd (%rdx, %r12, 8), %xmm2
    movsd (%rcx, %r11, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %r11
    jmp .j_loop_1
    
.j_loop_1_done:
    # Store tmp[i]
    movsd %xmm1, (%r9, %rax, 8)
    
    # Second inner loop: y[j] += A[i*n + j] * tmp[i]
    xor %r11, %r11
    
.j_loop_2:
    cmp %r11, %rsi
    jle .j_loop_2_done
    
    # Compute element offset: i*n + j
    mov %r10, %r12
    add %r11, %r12
    
    # Load A[i*n + j], multiply by tmp[i], add to y[j]
    movsd (%rdx, %r12, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8, %r11, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8, %r11, 8)
    
    add $1, %r11
    jmp .j_loop_2
    
.j_loop_2_done:
    # Next i
    add $1, %rax
    jmp .i_loop
    
.done:
    # Restore callee-saved register
    pop %r12
    ret
