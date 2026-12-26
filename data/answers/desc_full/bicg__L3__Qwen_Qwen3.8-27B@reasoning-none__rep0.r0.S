.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A (n x m, row-major)
    # %rcx = s (m elements, output)
    # %r8  = q (n elements, output)
    # %r9  = p (m elements)
    # %r10 = r (n elements)

    # We need to compute:
    # s = A^T * r  (s has m elements)
    # q = A * p    (q has n elements)
    
    # For s = A^T * r:
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    
    # For q = A * p:
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]

    # We can do both in one pass over the matrix.
    # For each element A[i][j], we contribute:
    #   to s[j]: A[i][j] * r[i]
    #   to q[i]: A[i][j] * p[j]
    
    # Strategy:
    # Initialize s[0..m-1] = 0
    # Initialize q[0..n-1] = 0
    # Then for each i in 0..n-1:
    #   For each j in 0..m-1:
    #     val = A[i*m + j]
    #     s[j] += val * r[i]
    #     q[i] += val * p[j]
    
    # But this is O(n*m) with two multiplications per element.
    # Alternatively, we can restructure:
    
    # For s[j] = sum_i A[i][j] * r[i]
    # This is like for each column j, dot product of column j with r.
    
    # For q[i] = sum_j A[i][j] * p[j]
    # This is like for each row i, dot product of row i with p.
    
    # Let's do it row by row. For each row i:
    #   Load r_i = r[i]
    #   For each j in 0..m-1:
    #     val = A[i*m + j]
    #     s[j] += val * r_i
    #     q[i] += val * p[j]
    
    # We'll accumulate q[i] in a register, and update s[j] in memory.
    
    # Let me think about using vectorization. Since m and n are runtime,
    # we need to be careful. Let's start with a scalar approach that's
    # correct, then optimize.
    
    # Save callee-saved registers we'll use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    
    # Set up:
    # m = %rdi, n = %rsi
    # A = %rdx, s = %rcx, q = %r8, p = %r9, r = %r10
    
    # First, initialize s[0..m-1] to 0
    # and q[0..n-1] to 0
    
    # Initialize s to zeros
    movq %rdi, %r12  # r12 = m
    xorl %r11, %r11  # r11 = 0 (index)
    movq %rcx, %r13  # r13 = s
    
1:  # init_s_loop
    cmpq %r12, %r11
    jge 2f
    movsd $0.0, (%r13)
    addq $8, %r13
    incq %r11
    jmp 1b
2:
    
    # Initialize q to zeros
    movq %rsi, %r12  # r12 = n
    xorl %r11, %r11
    movq %r8, %r13   # r13 = q
    
3:  # init_q_loop
    cmpq %r12, %r11
    jge 4f
    movsd $0.0, (%r13)
    addq $8, %r13
    incq %r11
    jmp 3b
4:
    
    # Now main loop: for i = 0 to n-1
    #   r_i = r[i]
    #   acc = 0.0  (for q[i])
    #   for j = 0 to m-1:
    #     val = A[i*m + j]
    #     s[j] += val * r_i
    #     acc += val * p[j]
    #   q[i] = acc
    
    # Let's use:
    # %r14 = i (outer loop counter)
    # %r15 = base of row i in A = A + i*m
    # %xmm0 = r_i
    # %xmm1 = acc for q[i]
    # %xmm2 = val
    # %xmm3 = temp
    # %xmm4 = p[j]
    # %xmm5 = s[j]
    # %xmm6 = temp
    
    xorl %r14, %r14  # i = 0
    
5:  # outer_loop (i)
    cmpq %rsi, %r14
    jge 10b  # done (use a unique label)
    
    # r_i = r[i]
    leaq (,%r14,8), %r13
    addq %r10, %r13  # r13 = r + i*8
    movsd (%r13), %xmm0  # xmm0 = r[i]
    
    # Row base: A + i*m
    leaq (,%r14,8), %r13
    mulq %rdi, %r13  # r13 = i * m
    leaq (%r13, %rdx, 1), %r13  # Hmm, that's not right.
    
    # Let me redo: A + i*m*8 (since each element is 8 bytes)
    # A is double*, so A[i*m + j] is at A + (i*m + j)*8
    # Row i starts at A + i*m*8
    
    # Let's use a different approach:
    # r13 = i * m (in elements)
    # Then for j, A[i*m + j] is at A + (r13 + j) * 8
    
    leaq (%r14), %rax
    mulq %rdi, %rax  # rax = i * m
    leaq (%rax, 8*0), %rax  # just i*m
    
    # Actually simpler:
    # row_offset = i * m
    # For j: index = row_offset + j
    
    movq %r14, %rax
    imulq %rdi, %rax  # rax = i * m
    
    # acc for q[i]
    xorpd %xmm1, %xmm1
    
    # Inner loop: j = 0 to m-1
    xorl %r11, %r11  # j = 0
    
6:  # inner_loop (j)
    cmpq %rdi, %r11
    jge 9f
    
    # A[i*m + j]
    leaq (%rax, %r11, 8), %r13
    addq %rdx, %r13  # r13 = A + (i*m + j) * 8
    movsd (%r13), %xmm2  # xmm2 = A[i*m + j]
    
    # s[j] += val * r_i
    # s[j] is at s + j*8
    leaq (%r11, 8), %r15
    addq %rcx, %r15  # r15 = s + j*8
    
    # temp = val * r_i
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3  # xmm3 = val * r_i
    
    # s[j] += xmm3
    movsd (%r15), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15)
    
    # acc += val * p[j]
    # p[j] is at p + j*8
    leaq (%r11, 8), %r15
    addq %r9, %r15  # r15 = p + j*8
    
    movsd (%r15), %xmm4  # xmm4 = p[j]
    movsd %xmm2, %xmm3
    mulsd %xmm4, %xmm3  # xmm3 = val * p[j]
    addsd %xmm3, %xmm1  # xmm1 += xmm3
    
    incq %r11
    jmp 6b
7:
    
8:
9:
    # q[i] = acc
    leaq (%r14, 8), %r15
    addq %r8, %r15  # r15 = q + i*8
    movsd %xmm1, (%r15)
    
    incq %r14
    jmp 5b
10:
    
    # Epilogue
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
