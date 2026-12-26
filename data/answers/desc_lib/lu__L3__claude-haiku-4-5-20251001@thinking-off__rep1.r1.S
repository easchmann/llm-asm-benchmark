.globl lu

lu:
    # rdi = n
    # rsi = A (pointer to n x n matrix of doubles)
    # rdx = ipiv (pointer to n longs)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n
    # r13 = A
    # r14 = ipiv
    # r15 = return value (first zero column + 1, or 0)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %r15, %r15
    
    # Check if n < 1
    cmp $1, %r12
    jl .lu_return
    
    # Loop over columns k = 0 to n-1
    xor %rbx, %rbx        # k = 0
    
.lu_col_loop:
    cmp %rbx, %r12
    jge .lu_return
    
    # Find pivot in column k, rows k to n-1
    # r8 = pivot row index
    # r9 = current row being checked
    
    mov %rbx, %r8         # pivot row = k
    
    # Load A[k*n + k] and compute absolute value
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1
    movsd %xmm1, %xmm0
    
    # Compute absolute value: use sign-clearing mask
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm2
    andpd %xmm2, %xmm0    # xmm0 = fabs(A[k*n + k])
    
    mov %rbx, %r9
    add $1, %r9           # r9 = k + 1
    
.lu_find_pivot:
    cmp %r9, %r12
    jge .lu_found_pivot
    
    # Load A[r9*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # Compute absolute value
    movsd %xmm1, %xmm3
    andpd %xmm2, %xmm3    # xmm3 = fabs(A[r9*n + k])
    
    # Compare: if xmm3 > xmm0, update max and pivot row
    comisd %xmm3, %xmm0
    jae .lu_no_new_max
    
    movsd %xmm3, %xmm0
    mov %r9, %r8
    
.lu_no_new_max:
    add $1, %r9
    jmp .lu_find_pivot
    
.lu_found_pivot:
    # Check if pivot is zero
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    je .lu_pivot_zero      # xmm0 == 0 (pivot is zero)
    jp .lu_pivot_zero      # NaN case
    
    # Store pivot row in ipiv[k]
    mov %r8, (%r14, %rbx, 8)
    
    # Swap rows k and r8 if different
    cmp %rbx, %r8
    je .lu_no_swap
    
    # Swap entire rows k and r8
    xor %r9, %r9          # column index
    
.lu_swap_loop:
    cmp %r9, %r12
    jge .lu_no_swap
    
    # Load A[k*n + r9]
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Load A[r8*n + r9]
    mov %r8, %r10
    imul %r12, %r10
    add %r9, %r10
    movsd (%r13, %r10, 8), %xmm1
    
    # Swap
    movsd %xmm1, (%r13, %rax, 8)
    movsd %xmm0, (%r13, %r10, 8)
    
    add $1, %r9
    jmp .lu_swap_loop
    
.lu_no_swap:
    # Get diagonal element A[k*n + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1  # diagonal in xmm1
    
    # Divide below-diagonal entries by diagonal
    mov %rbx, %r9
    add $1, %r9           # r9 = k + 1
    
.lu_divide_loop:
    cmp %r9, %r12
    jge .lu_eliminate
    
    # A[r9*n + k] /= A[k*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    
    add $1, %r9
    jmp .lu_divide_loop
    
.lu_eliminate:
    # Eliminate: For each row i > k, subtract (A[i,k]) * row k from row i
    # in columns j > k
    
    mov %rbx, %r9
    add $1, %r9           # r9 = k + 1 (row being updated)
    
.lu_elim_row_loop:
    cmp %r9, %r12
    jge .lu_next_column
    
    # Get multiplier: A[r9*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2  # multiplier in xmm2
    
    # For each column j > k
    mov %rbx, %r10
    add $1, %r10          # r10 = k + 1
    
.lu_elim_col_loop:
    cmp %r10, %r12
    jge .lu_elim_row_next
    
    # A[r9*n + r10] -= multiplier * A[k*n + r10]
    
    # Load A[k*n + r10]
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Load A[r9*n + r10]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    # xmm0 = A[k*n + r10]
    # xmm2 = multiplier
    # xmm3 = A[r9*n + r10]
    
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm3
    movsd %xmm3, (%r13, %rax, 8)
    
    add $1, %r10
    jmp .lu_elim_col_loop
    
.lu_elim_row_next:
    add $1, %r9
    jmp .lu_elim_row_loop
    
.lu_next_column:
    add $1, %rbx
    jmp .lu_col_loop
    
.lu_pivot_zero:
    # Pivot is zero, store current column+1 as return value (first time only)
    cmp $0, %r15
    jne .lu_next_column
    
    mov %rbx, %r15
    add $1, %r15
    jmp .lu_next_column
    
.lu_return:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
