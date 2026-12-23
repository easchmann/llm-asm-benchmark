.global gesummv
.text
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (pointer)
    # rdx = B (pointer)
    # rcx = tmp (pointer)
    # r8 = x (pointer)
    # r9 = y (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12           # r12 = n
    movsd %xmm0, -8(%rbp)    # [rbp-8] = alpha
    movsd %xmm1, -16(%rbp)   # [rbp-16] = beta
    mov %rsi, %r13           # r13 = A
    mov %rdx, %r14           # r14 = B
    mov %rcx, %r15           # r15 = tmp
    mov %r8, %rbx            # rbx = x
    # r9 already has y
    
    # Compute tmp = A * x
    # Loop through rows of A
    xor %r10, %r10           # r10 = i (row index)
    
loop_Ax:
    cmp %r10, %r12           # if i >= n, exit
    jge done_Ax
    
    # Compute tmp[i] = A[i,:] * x
    xorpd %xmm2, %xmm2       # xmm2 = sum = 0.0
    xor %r11, %r11           # r11 = j (column index)
    
loop_Ax_inner:
    cmp %r11, %r12           # if j >= n, exit inner loop
    jge done_Ax_inner
    
    # A[i,j] = A[i*n + j]
    mov %r10, %rax
    imul %r12, %rax          # rax = i*n
    add %r11, %rax           # rax = i*n + j
    movsd (%r13,%rax,8), %xmm3  # xmm3 = A[i,j]
    movsd (%rbx,%r11,8), %xmm4  # xmm4 = x[j]
    mulsd %xmm4, %xmm3       # xmm3 = A[i,j] * x[j]
    addsd %xmm3, %xmm2       # sum += A[i,j] * x[j]
    
    inc %r11
    jmp loop_Ax_inner
    
done_Ax_inner:
    # tmp[i] = sum
    movsd %xmm2, (%r15,%r10,8)
    inc %r10
    jmp loop_Ax
    
done_Ax:
    # Now compute y = alpha * tmp + beta * B * x
    xor %r10, %r10           # r10 = i (row index)
    
loop_final:
    cmp %r10, %r12           # if i >= n, exit
    jge done_final
    
    # Compute y[i] = alpha * tmp[i] + beta * (B[i,:] * x)
    
    # Load alpha and tmp[i]
    movsd -8(%rbp), %xmm0    # xmm0 = alpha
    movsd (%r15,%r10,8), %xmm2  # xmm2 = tmp[i]
    mulsd %xmm2, %xmm0       # xmm0 = alpha * tmp[i]
    
    # Compute B[i,:] * x
    xorpd %xmm3, %xmm3       # xmm3 = sum_B = 0.0
    xor %r11, %r11           # r11 = j (column index)
    
loop_final_inner:
    cmp %r11, %r12           # if j >= n, exit inner loop
    jge done_final_inner
    
    # B[i,j] = B[i*n + j]
    mov %r10, %rax
    imul %r12, %rax          # rax = i*n
    add %r11, %rax           # rax = i*n + j
    movsd (%r14,%rax,8), %xmm4  # xmm4 = B[i,j]
    movsd (%rbx,%r11,8), %xmm5  # xmm5 = x[j]
    mulsd %xmm5, %xmm4       # xmm4 = B[i,j] * x[j]
    addsd %xmm4, %xmm3       # sum_B += B[i,j] * x[j]
    
    inc %r11
    jmp loop_final_inner
    
done_final_inner:
    # xmm3 = B[i,:] * x
    movsd -16(%rbp), %xmm1   # xmm1 = beta
    mulsd %xmm3, %xmm1       # xmm1 = beta * (B[i,:] * x)
    addsd %xmm1, %xmm0       # xmm0 = alpha * tmp[i] + beta * (B[i,:] * x)
    
    # y[i] = xmm0
    movsd %xmm0, (%r9,%r10,8)
    
    inc %r10
    jmp loop_final
    
done_final:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
