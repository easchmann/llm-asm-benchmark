.globl lu

lu:
    # Arguments:
    # rdi = n
    # rsi = A (pointer to matrix)
    # rdx = ipiv (pointer to pivot array)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12       # n
    mov %rsi, %r13       # A
    mov %rdx, %r14       # ipiv
    xor %r15, %r15       # info = 0 (return value)
    
    cmp $1, %r12
    jl .lu_done
    
    xor %rbx, %rbx       # k = 0
    
.lu_column_loop:
    cmp %rbx, %r12
    jge .lu_done
    
    # Find pivot row p in [k, n-1] with max |A[p*n + k]|
    
    # Calculate index: k*n + k
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    # Load A[k*n + k] and compute absolute value
    movsd (%r13,%rax,8), %xmm0
    movsd %xmm0, %xmm1
    pxor %xmm2, %xmm2
    subsd %xmm1, %xmm2
    maxsd %xmm2, %xmm0  # |A[k*n + k]|
    
    mov %rbx, %r8        # p = k (pivot row)
    
    # Search for maximum in rows k+1 to n-1
    mov %rbx, %rcx
    add $1, %rcx         # i = k+1
    
.lu_find_pivot:
    cmp %rcx, %r12
    jle .lu_pivot_found
    
    # Calculate index: i*n + k
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    # Load A[i*n + k]
    movsd (%r13,%rax,8), %xmm1
    movsd %xmm1, %xmm2
    pxor %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm1  # |A[i*n + k]|
    
    # Compare with current max (keep first if equal)
    comisd %xmm0, %xmm1
    jbe .lu_pivot_skip    # if |xmm1| <= |xmm0|, skip update
    
    movsd %xmm1, %xmm0   # Update max
    mov %rcx, %r8        # Update pivot row p = i
    
.lu_pivot_skip:
    inc %rcx
    jmp .lu_find_pivot
    
.lu_pivot_found:
    # Store pivot row in ipiv[k]
    mov %r8, (%r14,%rbx,8)
    
    # Swap rows k and p if p != k
    cmp %rbx, %r8
    je .lu_no_swap
    
    # Swap rows k and r8 over full length
    xor %rcx, %rcx       # j = 0
    
.lu_swap_loop:
    cmp %rcx, %r12
    jge .lu_no_swap
    
    # Address of A[k*n + j]
    mov %rbx, %rax
    imul %r12, %rax
    add %rcx, %rax
    lea (%r13,%rax,8), %r9
    
    # Address of A[p*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %rcx, %rax
    lea (%r13,%rax,8), %r10
    
    movsd (%r9), %xmm4
    movsd (%r10), %xmm5
    movsd %xmm5, (%r9)
    movsd %xmm4, (%r10)
    
    inc %rcx
    jmp .lu_swap_loop
    
.lu_no_swap:
    # Reload the diagonal element (it may have been swapped)
    # Calculate index: k*n + k
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0  # A[k*n + k] (actual value, not absolute)
    
    # Check if the pivot element is zero
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .lu_zero_column
    
    # Divide below-diagonal elements in column k by diagonal
    mov %rbx, %rcx
    add $1, %rcx         # i = k+1
    
.lu_divide_loop:
    cmp %rcx, %r12
    jge .lu_divide_done
    
    # Calculate A[i*n + k] / A[k*n + k]
    mov %rcx, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1   # xmm1 = A[i*n + k] / A[k*n + k]
    movsd %xmm1, (%r13,%rax,8)
    
    inc %rcx
    jmp .lu_divide_loop
    
.lu_divide_done:
    # Update elements A[i][j] for i > k, j > k
    mov %rbx, %r8
    add $1, %r8          # i = k+1
    
.lu_update_i_loop:
    cmp %r8, %r12
    jle .lu_next_column
    
    mov %rbx, %r9
    add $1, %r9          # j = k+1
    
.lu_update_j_loop:
    cmp %r9, %r12
    jle .lu_update_i_next
    
    # A[i][j] -= A[i][k] * A[k][j]
    # Address of A[i*n + k]
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1  # A[i][k]
    
    # Address of A[k*n + j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm2  # A[k][j]
    
    mulsd %xmm2, %xmm1   # A[i][k] * A[k][j]
    
    # Address of A[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm3
    subsd %xmm1, %xmm3   # A[i][j] - A[i][k]*A[k][j]
    movsd %xmm3, (%r13,%rax,8)
    
    inc %r9
    jmp .lu_update_j_loop
    
.lu_update_i_next:
    inc %r8
    jmp .lu_update_i_loop
    
.lu_zero_column:
    # Store k+1 in return value if not already set
    cmp $0, %r15
    jne .lu_next_column
    
    mov %rbx, %r15
    add $1, %r15
    
.lu_next_column:
    inc %rbx
    jmp .lu_column_loop
    
.lu_done:
    mov %r15, %rax       # return value
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
