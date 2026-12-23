.globl gesummv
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
    
    # We'll use caller-saved registers for loop variables
    # rax, r10, r11 are caller-saved, so no need to save/restore
    # We'll save alpha and beta in xmm8, xmm9 (caller-saved)
    movsd %xmm0, %xmm8       # xmm8 = alpha (save it)
    movsd %xmm1, %xmm9       # xmm9 = beta (save it)
    
    # Compute tmp = A * x
    # Loop through rows of A
    xor %r10, %r10           # r10 = i (row index)
    
loop_Ax:
    cmp %r10, %rdi           # if i >= n, exit
    jge done_Ax
    
    # Compute tmp[i] = A[i,:] * x
    xorpd %xmm2, %xmm2       # xmm2 = sum = 0.0
    xor %r11, %r11           # r11 = j (column index)
    
loop_Ax_inner:
    cmp %r11, %rdi           # if j >= n, exit inner loop
    jge done_Ax_inner
    
    # A[i,j] = A[i*n + j]
    mov %r10, %rax
    imul %rdi, %rax          # rax = i*n
    add %r11, %rax           # rax = i*n + j
    movsd (%rsi,%rax,8), %xmm3  # xmm3 = A[i,j]
    movsd (%r8,%r11,8), %xmm4   # xmm4 = x[j]
    mulsd %xmm4, %xmm3       # xmm3 = A[i,j] * x[j]
    addsd %xmm3, %xmm2       # sum += A[i,j] * x[j]
    
    inc %r11
    jmp loop_Ax_inner
    
done_Ax_inner:
    # tmp[i] = sum
    movsd %xmm2, (%rcx,%r10,8)
    inc %r10
    jmp loop_Ax
    
done_Ax:
    # Now compute y = alpha * tmp + beta * B * x
    xor %r10, %r10           # r10 = i (row index)
    
loop_final:
    cmp %r10, %rdi           # if i >= n, exit
    jge done_final
    
    # Compute y[i] = alpha * tmp[i] + beta * (B[i,:] * x)
    
    # Load alpha and tmp[i]
    movsd %xmm8, %xmm0       # xmm0 = alpha
    movsd (%rcx,%r10,8), %xmm2  # xmm2 = tmp[i]
    mulsd %xmm2, %xmm0       # xmm0 = alpha * tmp[i]
    
    # Compute B[i,:] * x
    xorpd %xmm3, %xmm3       # xmm3 = sum_B = 0.0
    xor %r11, %r11           # r11 = j (column index)
    
loop_final_inner:
    cmp %r11, %rdi           # if j >= n, exit inner loop
    jge done_final_inner
    
    # B[i,j] = B[i*n + j]
    mov %r10, %rax
    imul %rdi, %rax          # rax = i*n
    add %r11, %rax           # rax = i*n + j
    movsd (%rdx,%rax,8), %xmm4  # xmm4 = B[i,j]
    movsd (%r8,%r11,8), %xmm5   # xmm5 = x[j]
    mulsd %xmm5, %xmm4       # xmm4 = B[i,j] * x[j]
    addsd %xmm4, %xmm3       # sum_B += B[i,j] * x[j]
    
    inc %r11
    jmp loop_final_inner
    
done_final_inner:
    # xmm3 = B[i,:] * x
    movsd %xmm9, %xmm1       # xmm1 = beta
    mulsd %xmm3, %xmm1       # xmm1 = beta * (B[i,:] * x)
    addsd %xmm1, %xmm0       # xmm0 = alpha * tmp[i] + beta * (B[i,:] * x)
    
    # y[i] = xmm0
    movsd %xmm0, (%r9,%r10,8)
    
    inc %r10
    jmp loop_final
    
done_final:
    ret
