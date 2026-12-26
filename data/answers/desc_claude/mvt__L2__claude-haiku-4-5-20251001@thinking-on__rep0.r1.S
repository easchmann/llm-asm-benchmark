.globl mvt

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12         # r12 = n
    xorq %r10, %r10         # r10 = i (outer loop counter)
    
    # Part 1: x1 = x1 + A * y_1
    # For each row i: x1[i] += sum_j A[i*n+j] * y_1[j]
.loop1_i:
    cmpq %r12, %r10
    jge .part2
    
    xorpd %xmm0, %xmm0     # accumulator for dot product
    xorq %r11, %r11         # r11 = j (inner loop counter)
    
    # Calculate address of A[i*n]
    movq %r10, %r13
    imulq %r12, %r13        # r13 = i*n (in elements)
    shlq $3, %r13           # r13 *= 8 (convert to bytes)
    addq %r9, %r13          # r13 = A + i*n*8
    
.loop1_j:
    cmpq %r12, %r11
    jge .loop1_j_done
    
    # Load A[i*n+j] and y_1[j], multiply and accumulate
    movsd (%r13,%r11,8), %xmm1
    mulsd (%rcx,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .loop1_j
    
.loop1_j_done:
    # x1[i] += accumulator
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)
    
    incq %r10
    jmp .loop1_i
    
    # Part 2: x2 = x2 + A^T * y_2
    # For each row i of A, update columns of x2:
    # x2[j] += A[i*n+j] * y_2[i]
.part2:
    xorq %r10, %r10         # r10 = i
    
.loop2_i:
    cmpq %r12, %r10
    jge .done
    
    movsd (%r8,%r10,8), %xmm0  # xmm0 = y_2[i]
    
    # Calculate address of A[i*n]
    movq %r10, %r13
    imulq %r12, %r13        # r13 = i*n (in elements)
    shlq $3, %r13           # r13 *= 8 (convert to bytes)
    addq %r9, %r13          # r13 = A + i*n*8
    
    xorq %r11, %r11         # r11 = j
    
.loop2_j:
    cmpq %r12, %r11
    jge .loop2_j_done
    
    # x2[j] += A[i*n+j] * y_2[i]
    movsd (%r13,%r11,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx,%r11,8), %xmm1
    movsd %xmm1, (%rdx,%r11,8)
    
    incq %r11
    jmp .loop2_j
    
.loop2_j_done:
    incq %r10
    jmp .loop2_i
    
.done:
    popq %r13
    popq %r12
    ret
