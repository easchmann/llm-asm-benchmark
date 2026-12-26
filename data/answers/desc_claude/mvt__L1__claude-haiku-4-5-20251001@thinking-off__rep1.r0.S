.globl mvt
.text
.align 16
mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r10 = n (keep a copy)
    mov %rdi, %r10
    
    # Handle n <= 0 (shouldn't happen per spec, but be safe)
    test %r10, %r10
    jle .done
    
    # Convert n to bytes for offset calculations
    # r11 = n * 8 (for doubles)
    mov %r10, %r11
    shl $3, %r11
    
    # First part: x1[i] += sum_j A[i*n+j] * y_1[j]
    xor %r12, %r12          # i = 0
    
.loop_i_x1:
    cmp %r12, %r10
    jle .start_x2_loop
    
    # Calculate A_row = A + i*n*8
    mov %r12, %rax
    imul %r11, %rax
    add %r9, %rax           # rax = A + i*n*8
    
    # Load x1[i] into xmm0 (as double)
    mov %r12, %rbx
    shl $3, %rbx
    movsd (%rsi, %rbx), %xmm0
    
    # Zero accumulator for sum
    xorpd %xmm1, %xmm1
    
    # Inner loop: j = 0 to n-1
    xor %r13, %r13
    
.loop_j_x1:
    cmp %r13, %r10
    jle .end_j_x1
    
    # Load A[i*n+j]
    mov %r13, %rbx
    shl $3, %rbx
    movsd (%rax, %rbx), %xmm2
    
    # Load y_1[j]
    movsd (%rcx, %rbx), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r13
    jmp .loop_j_x1
    
.end_j_x1:
    # Add accumulated sum to x1[i]
    addsd %xmm1, %xmm0
    
    # Store back to x1[i]
    mov %r12, %rbx
    shl $3, %rbx
    movsd %xmm0, (%rsi, %rbx)
    
    inc %r12
    jmp .loop_i_x1
    
.start_x2_loop:
    # Second part: x2[i] += sum_j A[j*n+i] * y_2[j]
    xor %r12, %r12          # i = 0
    
.loop_i_x2:
    cmp %r12, %r10
    jle .done
    
    # Load x2[i]
    mov %r12, %rbx
    shl $3, %rbx
    movsd (%rdx, %rbx), %xmm0
    
    # Zero accumulator for sum
    xorpd %xmm1, %xmm1
    
    # Inner loop: j = 0 to n-1
    xor %r13, %r13
    
.loop_j_x2:
    cmp %r13, %r10
    jle .end_j_x2
    
    # Calculate A_row = A + j*n*8
    mov %r13, %rax
    imul %r11, %rax
    add %r9, %rax
    
    # Load A[j*n+i]
    mov %r12, %rbx
    shl $3, %rbx
    movsd (%rax, %rbx), %xmm2
    
    # Load y_2[j]
    mov %r13, %rbx
    shl $3, %rbx
    movsd (%r8, %rbx), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r13
    jmp .loop_j_x2
    
.end_j_x2:
    # Add accumulated sum to x2[i]
    addsd %xmm1, %xmm0
    
    # Store back to x2[i]
    mov %r12, %rbx
    shl $3, %rbx
    movsd %xmm0, (%rdx, %rbx)
    
    inc %r12
    jmp .loop_i_x2
    
.done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
