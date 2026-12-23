.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    xor %rax, %rax      # i = 0
    
.loop_i:
    cmp %rdi, %rax
    jge .done
    
    # Calculate i*n*8 for row offset
    mov %rax, %r11
    imul %rdi, %r11     # r11 = i*n
    shl $3, %r11        # r11 = i*n*8
    
    # Initialize accumulators for this row
    xorpd %xmm2, %xmm2  # tmp[i] accumulator
    xorpd %xmm3, %xmm3  # y[i] accumulator (before scaling)
    
    xor %r10, %r10      # j = 0
    
.loop_j:
    cmp %rdi, %r10
    jge .end_j
    
    # Calculate j*8 (byte offset)
    mov %r10, %r12
    shl $3, %r12        # r12 = j*8
    
    # Load x[j]
    movsd (%r8, %r12), %xmm4
    
    # Calculate (i*n+j)*8 for matrix indexing
    add %r11, %r12      # r12 = i*n*8 + j*8 = (i*n+j)*8
    
    # Load A[i*n+j] and multiply by x[j], accumulate to tmp[i]
    movsd (%rsi, %r12), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # Load B[i*n+j] and multiply by x[j], accumulate to y[i]
    movsd (%rdx, %r12), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r10
    jmp .loop_j
    
.end_j:
    # Calculate y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4  # xmm4 = alpha * tmp[i]
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5  # xmm5 = beta * y[i]
    addsd %xmm5, %xmm4  # xmm4 = alpha * tmp[i] + beta * y[i]
    
    # Store tmp[i] and y[i]
    mov %rax, %r12
    shl $3, %r12        # r12 = i*8
    movsd %xmm2, (%rcx, %r12)
    movsd %xmm4, (%r9, %r12)
    
    inc %rax
    jmp .loop_i
    
.done:
    ret
