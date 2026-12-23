.text
.globl trmm

trmm:
    # rdi: m
    # rsi: n
    # xmm0: alpha (double)
    # rdx: A
    # rcx: B
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    # rcx remains B
    
    # Check if m <= 0 or n <= 0
    testq %r12, %r12
    jle .end_all
    testq %r13, %r13
    jle .end_all
    
    xorq %r8, %r8          # i = 0
    
.loop_i:
    cmpq %r12, %r8         # i < m?
    jge .end_all
    
    xorq %r9, %r9          # j = 0
    
.loop_j:
    cmpq %r13, %r9         # j < n?
    jge .next_i
    
    # Calculate address of B[i][j]
    # Offset = i*n + j
    movq %r8, %rax
    imulq %r13, %rax       # rax = i*n
    addq %r9, %rax         # rax = i*n + j
    leaq (%rcx,%rax,8), %r11  # r11 = &B[i][j]
    
    # Load B[i][j]
    movsd (%r11), %xmm4    # xmm4 = B[i][j]
    
    # Multiply B[i][j] by alpha
    mulsd %xmm0, %xmm4     # xmm4 = alpha * B[i][j]
    
    # Inner loop: k from i+1 to m-1
    movq %r8, %r10
    incq %r10              # r10 = i+1
    
.loop_k:
    cmpq %r12, %r10        # k < m?
    jge .store_bij
    
    # Load A[k][i]
    movq %r10, %rax
    imulq %r12, %rax       # rax = k*m
    addq %r8, %rax         # rax = k*m + i
    movsd (%r14,%rax,8), %xmm1  # xmm1 = A[k][i]
    
    # Load B[k][j]
    movq %r10, %rax
    imulq %r13, %rax       # rax = k*n
    addq %r9, %rax         # rax = k*n + j
    movsd (%rcx,%rax,8), %xmm2  # xmm2 = B[k][j]
    
    # Compute alpha * A[k][i] * B[k][j]
    mulsd %xmm2, %xmm1     # xmm1 = A[k][i] * B[k][j]
    mulsd %xmm0, %xmm1     # xmm1 = alpha * A[k][i] * B[k][j]
    
    # Add to accumulated result
    addsd %xmm1, %xmm4     # xmm4 += xmm1
    
    incq %r10
    jmp .loop_k
    
.store_bij:
    # Store B[i][j] = xmm4
    movsd %xmm4, (%r11)
    
    incq %r9
    jmp .loop_j
    
.next_i:
    incq %r8
    jmp .loop_i
    
.end_all:
    popq %r14
    popq %r13
    popq %r12
    movq %rbp, %rsp
    popq %rbp
    ret
