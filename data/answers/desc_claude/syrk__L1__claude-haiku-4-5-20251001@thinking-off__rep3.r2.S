.globl syrk

.text
syrk:
    # Arguments (System V AMD64 ABI):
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
    
    # Save arguments in callee-saved registers
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m
    movsd %xmm0, %xmm0    # ensure alpha is in xmm0
    movsd %xmm1, %xmm1    # ensure beta is in xmm1
    movsd %xmm0, (%rsp)   # [rsp] = alpha
    movsd %xmm1, 8(%rsp) # [rsp+8] = beta
    movq %rdx, %r14        # r14 = C
    movq %rcx, %r15        # r15 = A
    
    # Check if n <= 0
    cmpq $0, %r12
    jle .done
    
    xorq %r8, %r8          # r8 = i (row counter)
    
.loop_i:
    cmpq %r12, %r8
    jge .done
    
    xorq %r9, %r9          # r9 = j (column counter, j <= i)
    
.loop_j:
    cmpq %r8, %r9
    jg .next_i
    
    # Compute dot product: sum over k of A[i][k] * A[j][k]
    xorpd %xmm2, %xmm2    # xmm2 accumulates the sum
    
    # Check if m > 0
    cmpq $0, %r13
    jle .sum_done
    
    xorq %r10, %r10        # r10 = k (inner loop counter)
    
.loop_k:
    cmpq %r13, %r10
    jge .sum_done
    
    # Load A[i][k]
    movq %r8, %rax
    imulq %r13, %rax       # rax = i * m
    addq %r10, %rax        # rax = i*m + k
    movsd (%r15, %rax, 8), %xmm3  # xmm3 = A[i][k]
    
    # Load A[j][k]
    movq %r9, %rbx
    imulq %r13, %rbx       # rbx = j * m
    addq %r10, %rbx        # rbx = j*m + k
    movsd (%r15, %rbx, 8), %xmm4  # xmm4 = A[j][k]
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3    # xmm3 = A[i][k] * A[j][k]
    addsd %xmm3, %xmm2    # xmm2 += A[i][k] * A[j][k]
    
    incq %r10
    jmp .loop_k
    
.sum_done:
    # xmm2 now contains the dot product
    # Compute: C[i][j] = beta * C[i][j] + alpha * sum
    
    # Load C[i][j]
    movq %r8, %rax
    imulq %r12, %rax       # rax = i * n
    addq %r9, %rax         # rax = i*n + j
    movsd (%r14, %rax, 8), %xmm3  # xmm3 = C[i][j]
    
    # Load alpha and beta from stack
    movsd (%rsp), %xmm5   # xmm5 = alpha
    movsd 8(%rsp), %xmm6 # xmm6 = beta
    
    # Compute: beta * C[i][j] + alpha * sum
    mulsd %xmm3, %xmm6    # xmm6 = beta * C[i][j]
    mulsd %xmm2, %xmm5    # xmm5 = alpha * sum
    addsd %xmm5, %xmm6    # xmm6 = beta*C[i][j] + alpha*sum
    
    # Store result back to C[i][j]
    movsd %xmm6, (%r14, %rax, 8)
    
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
    ret
