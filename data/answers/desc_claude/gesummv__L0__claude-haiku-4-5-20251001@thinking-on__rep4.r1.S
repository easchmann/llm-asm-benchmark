.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .Ldone
    
    # i = 0
    xor %r10, %r10
    
.Louter:
    # Check if i >= n
    cmp %rdi, %r10
    jge .Ldone
    
    # Initialize tmp_accumulator = 0.0 and y_accumulator = 0.0
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    
    # j = 0
    xor %r11, %r11
    
.Linner:
    # Check if j >= n
    cmp %rdi, %r11
    jge .Linner_done
    
    # Calculate index: i*n + j
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    # Load A[i*n + j] and multiply by x[j]
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%r8, %r11, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    # Load B[i*n + j] and multiply by x[j]
    movsd (%rdx, %rax, 8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    
    # j++
    inc %r11
    jmp .Linner
    
.Linner_done:
    # Store tmp[i]
    movsd %xmm2, (%rcx, %r10, 8)
    
    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    # Store y[i]
    movsd %xmm2, (%r9, %r10, 8)
    
    # i++
    inc %r10
    jmp .Louter
    
.Ldone:
    ret
