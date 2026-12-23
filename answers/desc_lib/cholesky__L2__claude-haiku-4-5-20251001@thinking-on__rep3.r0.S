.section .text
.globl cholesky

cholesky:
    # rdi = n (number of rows/columns)
    # rsi = A (pointer to matrix, row-major)
    
    # Handle edge case: n <= 0
    test %rdi, %rdi
    jle .return_zero
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    # r12 = n
    mov %rdi, %r12
    
    # r13 = A
    mov %rsi, %r13
    
    # rbx = k (outer loop counter)
    xor %rbx, %rbx
    
.k_loop:
    cmp %r12, %rbx
    jge .return_zero
    
    # Calculate offset for A[k][k]
    mov %rbx, %rax
    imul %r12, %rax       # rax = k*n
    add %rbx, %rax        # rax = k*n + k
    
    # Get A[k][k]
    movsd (%r13, %rax, 8), %xmm0
    
    # Subtract contributions from previous columns
    xorpd %xmm1, %xmm1
    
    test %rbx, %rbx
    jz .no_previous_cols
    
    # r8 = j (previous column counter)
    xor %r8, %r8
    
.j_loop_update_diag:
    cmp %rbx, %r8
    jge .no_previous_cols
    
    # Calculate offset for A[k][j]
    mov %rbx, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    
    # Load A[k][j]
    movsd (%r13, %rcx, 8), %xmm2
    
    # xmm1 += A[k][j]^2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %r8
    jmp .j_loop_update_diag
    
.no_previous_cols:
    # A[k][k] = A[k][k] - sum
    subsd %xmm1, %xmm0
    
    # Check if A[k][k] <= 0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .not_positive_definite
    
    # Compute sqrt(A[k][k])
    sqrtsd %xmm0, %xmm0
    
    # Store sqrt back to A[k][k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    # Update column k below diagonal
    mov %rbx, %r9
    add $1, %r9           # r9 = i = k+1
    
.i_loop:
    cmp %r12, %r9
    jge .k_loop_next
    
    # Calculate offset for A[i][k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    # Get A[i][k]
    movsd (%r13, %rax, 8), %xmm2
    
    # Subtract contributions from previous columns
    xorpd %xmm3, %xmm3
    
    test %rbx, %rbx
    jz .no_prev_cols_col
    
    # r8 = j (previous column counter)
    xor %r8, %r8
    
.j_loop_update_col:
    cmp %rbx, %r8
    jge .no_prev_cols_col
    
    # Calculate offset for A[i][j]
    mov %r9, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    
    # Load A[i][j]
    movsd (%r13, %rcx, 8), %xmm4
    
    # Calculate offset for A[k][j]
    mov %rbx, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    
    # Load A[k][j]
    movsd (%r13, %rcx, 8), %xmm5
    
    # xmm3 += A[i][j] * A[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    add $1, %r8
    jmp .j_loop_update_col
    
.no_prev_cols_col:
    # A[i][k] = (A[i][k] - sum) / A[k][k]
    subsd %xmm3, %xmm2
    divsd %xmm0, %xmm2
    
    # Store A[i][k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd %xmm2, (%r13, %rax, 8)
    
    add $1, %r9
    jmp .i_loop
    
.k_loop_next:
    add $1, %rbx
    jmp .k_loop
    
.return_zero:
    xor %rax, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.not_positive_definite:
    # Return k + 1
    mov %rbx, %rax
    add $1, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
