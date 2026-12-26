.globl lu

lu:
    # rdi = n
    # rsi = A (pointer to double array, row-major)
    # rdx = ipiv (pointer to long array)
    
    # Preserve registers required by System V AMD64 ABI
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .lu_return_0
    
    # Initialize variables
    mov %rdi, %r12      # r12 = n
    xor %r13, %r13      # r13 = k (current column)
    mov $-1, %rbx       # rbx = first_zero_k (-1 means none found)
    
.lu_main_loop:
    # Check if k >= n
    cmp %r13, %r12
    jle .lu_done
    
    # Find pivot for column k: max |A[i, k]| for i >= k
    mov %r13, %r14      # r14 = max_row = k
    mov %r13, %r15      # r15 = i = k
    
    # Load A[k, k]
    mov %r13, %rax
    imul %r12, %rax
    add %r13, %rax      # rax = k*n + k
    movsd (%rsi, %rax, 8), %xmm0
    
    # Get |A[k, k]| by clearing sign bit
    movq %xmm0, %r8
    mov $0x7FFFFFFFFFFFFFFF, %r9
    and %r9, %r8
    movq %r8, %xmm0
    
.lu_find_pivot:
    inc %r15
    cmp %r12, %r15
    jge .lu_found_pivot
    
    # Load A[i, k]
    mov %r15, %rax
    imul %r12, %rax
    add %r13, %rax      # rax = i*n + k
    movsd (%rsi, %rax, 8), %xmm1
    
    # Get |A[i, k]|
    movq %xmm1, %r8
    mov $0x7FFFFFFFFFFFFFFF, %r9
    and %r9, %r8
    movq %r8, %xmm1
    
    # If |A[i, k]| > |A[max_row, k]|, update max_row
    comisd %xmm1, %xmm0
    jae .lu_find_pivot
    
    mov %r15, %r14
    movsd %xmm1, %xmm0
    jmp .lu_find_pivot
    
.lu_found_pivot:
    # Store ipiv[k] = max_row
    mov %r14, (%rdx, %r13, 8)
    
    # Swap rows k and max_row
    cmp %r13, %r14
    je .lu_after_swap
    
    xor %r15, %r15     # j = 0
.lu_swap_loop:
    cmp %r12, %r15
    jge .lu_after_swap
    
    mov %r13, %rax
    imul %r12, %rax
    add %r15, %rax     # rax = k*n + j
    
    mov %r14, %rcx
    imul %r12, %rcx
    add %r15, %rcx     # rcx = max_row*n + j
    
    movsd (%rsi, %rax, 8), %xmm0
    movsd (%rsi, %rcx, 8), %xmm1
    movsd %xmm1, (%rsi, %rax, 8)
    movsd %xmm0, (%rsi, %rcx, 8)
    
    inc %r15
    jmp .lu_swap_loop
    
.lu_after_swap:
    # Load pivot A[k, k]
    mov %r13, %rax
    imul %r12, %rax
    add %r13, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    # Check if pivot is zero
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .lu_zero_pivot
    
    # Divide column k below diagonal by pivot: A[i, k] /= A[k, k]
    mov %r13, %r15
    inc %r15            # i = k + 1
    
.lu_divide_loop:
    cmp %r12, %r15
    jge .lu_update_matrix
    
    mov %r15, %rax
    imul %r12, %rax
    add %r13, %rax
    
    movsd (%rsi, %rax, 8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %rax, 8)
    
    inc %r15
    jmp .lu_divide_loop
    
.lu_update_matrix:
    # Rank-1 update: A[i, j] -= A[i, k] * A[k, j] for i > k, j > k
    mov %r13, %r15
    inc %r15            # i = k + 1
    
.lu_update_i_loop:
    cmp %r12, %r15
    jge .lu_next_column
    
    mov %r13, %r14
    inc %r14            # j = k + 1
    
.lu_update_j_loop:
    cmp %r12, %r14
    jge .lu_update_i_next
    
    # A[i, k]
    mov %r15, %rax
    imul %r12, %rax
    add %r13, %rax
    movsd (%rsi, %rax, 8), %xmm1
    
    # A[k, j]
    mov %r13, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%rsi, %rax, 8), %xmm2
    
    # A[i, j]
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    # A[i, j] -= A[i, k] * A[k, j]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm3
    movsd %xmm3, (%rsi, %rax, 8)
    
    inc %r14
    jmp .lu_update_j_loop
    
.lu_update_i_next:
    inc %r15
    jmp .lu_update_i_loop
    
.lu_next_column:
    inc %r13
    jmp .lu_main_loop
    
.lu_zero_pivot:
    # Record first zero pivot
    cmp $-1, %rbx
    jne .lu_next_column
    
    mov %r13, %rbx
    jmp .lu_next_column
    
.lu_done:
    # Return first_zero_k + 1 if zero pivot found, else 0
    cmp $-1, %rbx
    je .lu_return_0
    
    mov %rbx, %rax
    inc %rax
    jmp .lu_return
    
.lu_return_0:
    xor %rax, %rax
    
.lu_return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
