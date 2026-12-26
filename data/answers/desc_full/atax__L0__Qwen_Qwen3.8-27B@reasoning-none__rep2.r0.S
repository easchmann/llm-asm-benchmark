    .text
    .globl atax
    .p2align 4

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8  = y
    # %r9  = tmp

    # Save callee-saved registers we will use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq %rsp, %rbp

    # Zero y[0..n-1]
    # First, handle the case where n == 0 (though problem says n >= 1)
    # We'll just use a loop.
    
    # Zero y
    lea (%r8), %r10  # r10 = y pointer
    xor %r11d, %r11d  # r11 = counter
    cmpq %rsi, %r11
    je .y_done  # if n == 0
    .y_loop:
    movsd %r11, %xmm0
    # Actually, let's use a simpler approach:
    # Set y[j] = 0 for j in 0..n-1
    # Use a loop with scalar stores
    .y_loop2:
    movlps .LC0(%rip), %xmm0
    movsd %xmm0, (%r10)
    addq $8, %r10
    incq %r11
    cmpq %rsi, %r11
    jne .y_loop2
    .y_done:

    # Now the main computation
    # for i = 0; i < m; i++
    #   tmp[i] = sum over j of A[i*n+j] * x[j]
    #   for j = 0; j < n; j++
    #     y[j] += A[i*n+j] * tmp[i]
    
    # We need to be careful with large m and n.
    # Let's use 128-bit (SSE2) arithmetic since doubles are 8 bytes.
    
    # Outer loop over i
    xorq %r11, %r11  # r11 = i
    .outer_loop:
    cmpq %rdi, %r11
    jge .outer_done  # i >= m, done
    
    # Compute tmp[i] = sum_j A[i*n + j] * x[j]
    # This is a dot product of row i of A and x
    xorlps %xmm0, %xmm0  # accumulator
    xorq %r12, %r12  # r12 = j
    
    # Pointer to A[i*n]
    # A + i*n
    mulq %rsi, %r12  # r12 = i * n (we'll overwrite, need to save i first)
    
    # Let me restructure:
    # i is in %r11
    # Compute base of row i in A: A + i*n
    leaq (%rdx), %r13  # r13 = A base
    movq %r11, %r12
    mulq %rsi, %r12  # r12 = i * n
    leaq (%r13, %r12), %r13  # r13 = A + i*n = pointer to A[i][0]
    
    # Dot product: sum over j of A[i*n+j] * x[j]
    xorlps %xmm0, %xmm0
    xorq %r12, %r12  # r12 = j = 0
    .dot_product:
    cmpq %rsi, %r12
    jge .dot_done
    # Load A[i*n + j]
    movsd (%r13, %r12, 8), %xmm1
    # Load x[j]
    movsd (%rcx, %r12, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r12
    jmp .dot_product
    .dot_done:
    
    # Store tmp[i]
    movsd %xmm0, (%r9, %r11, 8)
    
    # Now y[j] += A[i*n+j] * tmp[i] for all j
    # tmp[i] is in %xmm0
    xorq %r12, %r12  # r12 = j
    .y_update:
    cmpq %rsi, %r12
    jge .y_update_done
    # Load A[i*n + j]
    movsd (%r13, %r12, 8), %xmm1
    # Multiply by tmp[i]
    mulsd %xmm0, %xmm1
    # Add to y[j]
    addsd %xmm1, (%r8, %r12, 8)
    incq %r12
    jmp .y_update
    .y_update_done:
    
    # Next i
    incq %r11
    jmp .outer_loop
    .outer_done:
    
    # Restore and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC0:
    .long 0
    .long 0
