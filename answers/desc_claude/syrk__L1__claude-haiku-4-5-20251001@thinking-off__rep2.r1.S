.globl syrk
.align 16
syrk:
    # Arguments (System V calling convention):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp
    
    # Save arguments
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m
    movsd %xmm0, %xmm12    # xmm12 = alpha
    movsd %xmm1, %xmm13    # xmm13 = beta
    movq %rdx, %r14        # r14 = C
    movq %rcx, %r15        # r15 = A
    
    # Check if n <= 0
    cmpq $0, %r12
    jle .done
    
    xorq %r8, %r8          # r8 = i (row index)
    
.loop_i:
    cmpq %r12, %r8
    jge .done
    
    xorq %r9, %r9          # r9 = j (column index)
    
.loop_j:
    cmpq %r8, %r9
    jg .next_i
    
    # Compute sum of A[i][k] * A[j][k] for k = 0..m-1
    xorpd %xmm2, %xmm2    # xmm2 = accumulator (double)
    xorq %r10, %r10        # r10 = k
    
    # Check if m is small
    cmpq $2, %r13
    jl .scalar_sum
    
    # Vectorized sum: process 2 doubles at a time
    xorpd %xmm3, %xmm3    # xmm3 = accumulator for 2 values
    movq %r13, %r10
    shrq $1, %r10          # r10 = m / 2
    xorq %r11, %r11        # r11 = k (pairs)
    
.vector_loop:
    cmpq %r10, %r11
    jge .handle_remainder
    
    # Load A[i][2*k] and A[i][2*k+1]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r11, %rax
    addq %r11, %rax
    movupd (%r15, %rax, 8), %xmm4
    
    # Load A[j][2*k] and A[j][2*k+1]
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    addq %r11, %rax
    movupd (%r15, %rax, 8), %xmm5
    
    # Multiply and accumulate
    mulpd %xmm5, %xmm4
    addpd %xmm4, %xmm3
    
    incq %r11
    jmp .vector_loop
    
.handle_remainder:
    # Horizontal sum of xmm3
    movapd %xmm3, %xmm4
    unpckhpd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, %xmm2
    
    # Handle odd element if m is odd
    testq $1, %r13
    jz .sum_done
    
    movq %r13, %rax
    decq %rax
    movq %rax, %r10        # r10 = m - 1
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15, %rax, 8), %xmm4
    
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15, %rax, 8), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    jmp .sum_done
    
.scalar_sum:
    # Scalar loop for small m
    xorq %r10, %r10
    
.scalar_loop:
    cmpq %r13, %r10
    jge .sum_done
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15, %rax, 8), %xmm3
    
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r10
    jmp .scalar_loop
    
.sum_done:
    # xmm2 now contains sum of A[i][k] * A[j][k]
    # Compute: C[i][j] = beta * C[i][j] + alpha * sum
    
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    
    # Load C[i][j]
    movsd (%r14, %rax, 8), %xmm3
    
    # beta * C[i][j]
    movsd %xmm13, %xmm4
    mulsd %xmm3, %xmm4
    
    # alpha * sum
    movsd %xmm12, %xmm5
    mulsd %xmm2, %xmm5
    
    # Add them
    addsd %xmm5, %xmm4
    
    # Store result
    movsd %xmm4, (%r14, %rax, 8)
    
    incq %r9
    jmp .loop_j
    
.next_i:
    incq %r8
    jmp .loop_i
    
.done:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
