.globl mvt
mvt:
    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8 = y_2
    # %r9 = A
    
    testq %rdi, %rdi
    jz .done
    
    # Part 1: x1 += A * y_1
    xorq %r10, %r10        # i = 0
.loop1_i:
    cmpq %rdi, %r10
    jge .loop2_start
    
    # %rax = address of A[i*n]
    movq %r10, %rax
    imulq %rdi, %rax
    imulq $8, %rax
    addq %r9, %rax
    
    # %xmm0 = x1[i]
    movsd (%rsi,%r10,8), %xmm0
    
    # %xmm1 = dot product accumulator
    xorq %r11, %r11        # j = 0
    xorpd %xmm1, %xmm1
.loop1_j:
    cmpq %rdi, %r11
    jge .loop1_j_done
    
    # Load A[i*n + j] and y_1[j], compute product and add to accumulator
    movsd (%rax,%r11,8), %xmm2
    movsd (%rcx,%r11,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r11
    jmp .loop1_j
.loop1_j_done:
    # x1[i] += accumulator
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r10,8)
    
    incq %r10
    jmp .loop1_i
    
.loop2_start:
    # Part 2: x2 += A^T * y_2
    xorq %r10, %r10        # i = 0
.loop2_i:
    cmpq %rdi, %r10
    jge .done
    
    # %xmm0 = x2[i]
    movsd (%rdx,%r10,8), %xmm0
    
    # %xmm1 = dot product accumulator
    xorq %r11, %r11        # j = 0
    xorpd %xmm1, %xmm1
.loop2_j:
    cmpq %rdi, %r11
    jge .loop2_j_done
    
    # Calculate address of A[j*n + i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r10, %rax
    imulq $8, %rax
    addq %r9, %rax
    
    # Load A[j*n + i] and y_2[j], compute product and add to accumulator
    movsd (%rax), %xmm2
    movsd (%r8,%r11,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r11
    jmp .loop2_j
.loop2_j_done:
    # x2[i] += accumulator
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%r10,8)
    
    incq %r10
    jmp .loop2_i
    
.done:
    ret
