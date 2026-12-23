.globl syrk
.type syrk, @function
syrk:
    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (n x n matrix, row-major)
    # rcx = A (n x m matrix, row-major)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = m
    movsd %xmm0, -8(%rbp) # [rbp-8] = alpha
    movsd %xmm1, -16(%rbp) # [rbp-16] = beta
    mov %rdx, %r14        # r14 = C
    mov %rcx, %r15        # r15 = A
    
    # Check if n <= 0
    cmp $0, %r12
    jle .done
    
    # Check if m <= 0
    cmp $0, %r13
    jle .zero_out
    
    # Loop over rows i from 0 to n-1
    xor %r8, %r8          # r8 = i
    
.loop_i:
    cmp %r12, %r8
    jge .done
    
    # Loop over columns j from 0 to i (lower triangle)
    xor %r9, %r9          # r9 = j
    
.loop_j:
    cmp %r8, %r9
    jg .next_i
    
    # Compute C[i*n + j] = alpha * (A[i,:] . A[j,:]) + beta * C[i*n + j]
    # First, compute dot product of A[i,:] and A[j,:]
    
    movsd -8(%rbp), %xmm0   # xmm0 = alpha
    movsd -16(%rbp), %xmm1  # xmm1 = beta
    
    xorpd %xmm2, %xmm2      # xmm2 = 0.0 (dot product accumulator)
    
    # Loop over k from 0 to m-1
    xor %r10, %r10         # r10 = k
    
.loop_k:
    cmp %r13, %r10
    jge .compute_element
    
    # A[i, k] is at A + i*m*8 + k*8
    mov %r8, %rax
    imul %r13, %rax         # rax = i*m
    add %r10, %rax          # rax = i*m + k
    shl $3, %rax            # rax = (i*m + k)*8
    
    movsd (%r15, %rax), %xmm3  # xmm3 = A[i, k]
    
    # A[j, k] is at A + j*m*8 + k*8
    mov %r9, %rax
    imul %r13, %rax         # rax = j*m
    add %r10, %rax          # rax = j*m + k
    shl $3, %rax            # rax = (j*m + k)*8
    
    movsd (%r15, %rax), %xmm4  # xmm4 = A[j, k]
    
    mulsd %xmm4, %xmm3      # xmm3 = A[i, k] * A[j, k]
    addsd %xmm3, %xmm2      # xmm2 += A[i, k] * A[j, k]
    
    inc %r10
    jmp .loop_k
    
.compute_element:
    # xmm2 now contains the dot product
    # Multiply by alpha
    mulsd %xmm0, %xmm2      # xmm2 = alpha * dot_product
    
    # Get C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax         # rax = i*n
    add %r9, %rax           # rax = i*n + j
    shl $3, %rax            # rax = (i*n + j)*8
    
    movsd (%r14, %rax), %xmm3  # xmm3 = C[i*n + j]
    
    # Multiply C[i*n + j] by beta
    mulsd %xmm1, %xmm3      # xmm3 = beta * C[i*n + j]
    
    # Add to get final result
    addsd %xmm3, %xmm2      # xmm2 = alpha*dot + beta*C[i*n + j]
    
    # Store back to C[i*n + j]
    movsd %xmm2, (%r14, %rax)
    
    inc %r9
    jmp .loop_j
    
.next_i:
    inc %r8
    jmp .loop_i
    
.zero_out:
    # If m <= 0, just scale C by beta
    xor %r8, %r8           # r8 = i
    
.zero_loop_i:
    cmp %r12, %r8
    jge .done
    
    xor %r9, %r9           # r9 = j
    
.zero_loop_j:
    cmp %r8, %r9
    jg .zero_next_i
    
    mov %r8, %rax
    imul %r12, %rax        # rax = i*n
    add %r9, %rax          # rax = i*n + j
    shl $3, %rax           # rax = (i*n + j)*8
    
    movsd -16(%rbp), %xmm1 # xmm1 = beta
    movsd (%r14, %rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r14, %rax)
    
    inc %r9
    jmp .zero_loop_j
    
.zero_next_i:
    inc %r8
    jmp .zero_loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
