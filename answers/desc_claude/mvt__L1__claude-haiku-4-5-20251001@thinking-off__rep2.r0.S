.globl mvt

mvt:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .L_done
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = x1
    mov %rdx, %rbx              # rbx = x2
    mov %rcx, %r10              # r10 = y_1
    mov %r8, %r11               # r11 = y_2
    # r9 still contains A
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xor %rax, %rax              # rax = i = 0
    
.L_loop_i:
    cmp %rax, %r12
    jle .L_loop_i_done
    
    # Compute row offset: i * n * 8
    mov %rax, %rcx
    imul %r12, %rcx
    shl $3, %rcx                # multiply by 8 (double size)
    
    # Initialize accumulator for this row
    xorpd %xmm0, %xmm0          # xmm0 = 0.0
    
    # Inner loop over columns j
    xor %rdx, %rdx              # rdx = j = 0
    
.L_loop_j_x1:
    cmp %rdx, %r12
    jle .L_loop_j_x1_done
    
    # Load A[i*n + j]
    mov %rcx, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    movsd (%r9, %rsi), %xmm1    # xmm1 = A[i*n + j]
    
    # Load y_1[j]
    mov %rdx, %rsi
    shl $3, %rsi
    movsd (%r10, %rsi), %xmm2   # xmm2 = y_1[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_loop_j_x1
    
.L_loop_j_x1_done:
    # Add to x1[i]
    mov %rax, %rsi
    shl $3, %rsi
    movsd (%r13, %rsi), %xmm1   # xmm1 = x1[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rsi)   # x1[i] += accumulated sum
    
    inc %rax
    jmp .L_loop_i
    
.L_loop_i_done:
    
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xor %rax, %rax              # rax = i = 0
    
.L_loop_i2:
    cmp %rax, %r12
    jle .L_done
    
    # Initialize accumulator for this column
    xorpd %xmm0, %xmm0          # xmm0 = 0.0
    
    # Inner loop over rows j
    xor %rdx, %rdx              # rdx = j = 0
    
.L_loop_j_x2:
    cmp %rdx, %r12
    jle .L_loop_j_x2_done
    
    # Compute A[j*n + i]
    mov %rdx, %rcx
    imul %r12, %rcx
    shl $3, %rcx                # multiply by 8
    add %rax, %rcx
    shl $3, %rcx
    
    # Load A[j*n + i]
    movsd (%r9, %rcx), %xmm1    # xmm1 = A[j*n + i]
    
    # Load y_2[j]
    mov %rdx, %rcx
    shl $3, %rcx
    movsd (%r11, %rcx), %xmm2   # xmm2 = y_2[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_loop_j_x2
    
.L_loop_j_x2_done:
    # Add to x2[i]
    mov %rax, %rcx
    shl $3, %rcx
    movsd (%rbx, %rcx), %xmm1   # xmm1 = x2[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rcx)   # x2[i] += accumulated sum
    
    inc %rax
    jmp .L_loop_i2
    
.L_done:
    # Restore callee-saved registers
    pop %r13
    pop %r12
    pop %rbx
    ret
