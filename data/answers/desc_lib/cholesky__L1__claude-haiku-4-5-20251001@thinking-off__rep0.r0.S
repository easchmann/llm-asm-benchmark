.globl cholesky

cholesky:
    # rdi = n
    # rsi = A
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # r12 = n
    # r13 = A
    # r14 = j (column index)
    # r15 = i (row index)
    
    mov %rdi, %r12
    mov %rsi, %r13
    xor %r14, %r14      # j = 0
    
    # Check if n < 1
    test %r12, %r12
    jle .return_zero
    
.column_loop:
    cmp %r14, %r12
    jle .return_zero
    
    # Compute d = A[j][j] - sum over k from 0 to j-1 of A[j][k]^2
    # Address of A[j][j] = A + (j*n + j)*8
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    shl $3, %rax        # multiply by 8
    
    movsd (%r13,%rax), %xmm0  # d = A[j][j]
    
    # Sum A[j][k]^2 for k from 0 to j-1
    xor %rbx, %rbx      # k = 0
    xorpd %xmm1, %xmm1 # sum = 0
    
.sum_k_loop:
    cmp %rbx, %r14
    jle .sum_k_done
    
    # Address of A[j][k] = A + (j*n + k)*8
    mov %r14, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    shl $3, %rcx
    
    movsd (%r13,%rcx), %xmm2  # A[j][k]
    mulsd %xmm2, %xmm2        # A[j][k]^2
    addsd %xmm2, %xmm1        # sum += A[j][k]^2
    
    inc %rbx
    jmp .sum_k_loop
    
.sum_k_done:
    subsd %xmm1, %xmm0  # d -= sum
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    shl $3, %rax
    movsd %xmm0, (%r13,%rax)
    
    # For each row i from j+1 to n-1
    mov %r14, %r15
    inc %r15            # i = j + 1
    
.row_loop:
    cmp %r15, %r12
    jle .row_loop_done
    
    # Compute A[i][j] = (A[i][j] - sum over k from 0 to j-1 of A[i][k] * A[j][k]) / A[j][j]
    
    # Address of A[i][j] = A + (i*n + j)*8
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    shl $3, %rax
    
    movsd (%r13,%rax), %xmm0  # A[i][j]
    
    # Sum A[i][k] * A[j][k] for k from 0 to j-1
    xor %rbx, %rbx     # k = 0
    xorpd %xmm1, %xmm1 # sum = 0
    
.sum_ik_loop:
    cmp %rbx, %r14
    jle .sum_ik_done
    
    # Address of A[i][k] = A + (i*n + k)*8
    mov %r15, %rcx
    imul %r12, %rcx
    add %rbx, %rcx
    shl $3, %rcx
    movsd (%r13,%rcx), %xmm2  # A[i][k]
    
    # Address of A[j][k] = A + (j*n + k)*8
    mov %r14, %r8
    imul %r12, %r8
    add %rbx, %r8
    shl $3, %r8
    movsd (%r13,%r8), %xmm3   # A[j][k]
    
    mulsd %xmm3, %xmm2        # A[i][k] * A[j][k]
    addsd %xmm2, %xmm1        # sum += A[i][k] * A[j][k]
    
    inc %rbx
    jmp .sum_ik_loop
    
.sum_ik_done:
    subsd %xmm1, %xmm0  # A[i][j] -= sum
    
    # Load A[j][j] for division
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2  # A[j][j]
    
    divsd %xmm2, %xmm0  # A[i][j] /= A[j][j]
    
    # Store A[i][j]
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    shl $3, %rax
    movsd %xmm0, (%r13,%rax)
    
    inc %r15
    jmp .row_loop
    
.row_loop_done:
    inc %r14
    jmp .column_loop
    
.not_positive:
    # Return j + 1
    mov %r14, %rax
    inc %rax
    jmp .cleanup
    
.return_zero:
    xor %rax, %rax
    
.cleanup:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
