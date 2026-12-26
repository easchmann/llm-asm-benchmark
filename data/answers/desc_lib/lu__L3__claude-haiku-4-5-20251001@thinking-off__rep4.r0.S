.globl lu
.text
lu:
    # Arguments:
    # rdi = n
    # rsi = A (pointer to double array)
    # rdx = ipiv (pointer to long array)
    
    # Save callee-saved registers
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
    # r15 = return value (0 or k+1)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %r15, %r15        # return value = 0
    
    # Check n < 1 (shouldn't happen per spec, but safe)
    cmp $1, %r12
    jl .Lu_done
    
    # Loop through columns k = 0 to n-1
    xor %rbx, %rbx        # rbx = k (column index)
    
.Lu_col_loop:
    cmp %rbx, %r12
    jle .Lu_done
    
    # Find row p with largest absolute value in column k, rows k to n-1
    mov %rbx, %r8         # r8 = p (pivot row)
    mov %rbx, %r9         # r9 = i (current row)
    
    # Get address of A[k*n + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13, %rax, 8), %r10  # r10 = &A[k*n + k]
    
    movsd (%r10), %xmm0   # xmm0 = A[k*n + k]
    call .fabs_xmm0       # xmm0 = |A[k*n + k]|
    movsd %xmm0, %xmm1    # xmm1 = max abs value
    
    # Loop through rows i = k+1 to n-1
    mov %rbx, %r9
    add $1, %r9
    
.Lu_pivot_loop:
    cmp %r9, %r12
    jle .Lu_pivot_done
    
    # Get A[i*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13, %rax, 8), %r11  # r11 = &A[i*n + k]
    
    movsd (%r11), %xmm0
    call .fabs_xmm0
    
    # Compare with current max
    ucomisd %xmm1, %xmm0
    jbe .Lu_pivot_next
    
    # New maximum found
    movsd %xmm0, %xmm1
    mov %r9, %r8
    
.Lu_pivot_next:
    add $1, %r9
    jmp .Lu_pivot_loop
    
.Lu_pivot_done:
    # Check if max value is zero
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    je .Lu_zero_column
    
    # Store pivot row in ipiv[k]
    mov %r8, (%r14, %rbx, 8)
    
    # Swap rows k and p if p != k
    cmp %rbx, %r8
    je .Lu_no_swap
    
    # Swap rows k and r8 over full length
    xor %r9, %r9          # r9 = column index
    
.Lu_swap_loop:
    cmp %r9, %r12
    jge .Lu_no_swap
    
    # Get A[k*n + j] and A[p*n + j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r13, %rax, 8), %r10
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r13, %rax, 8), %r11
    
    # Swap
    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    movsd %xmm1, (%r10)
    movsd %xmm0, (%r11)
    
    add $1, %r9
    jmp .Lu_swap_loop
    
.Lu_no_swap:
    # Divide entries below diagonal in column k by diagonal entry
    # Get A[k*n + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13, %rax, 8), %r10
    
    movsd (%r10), %xmm0   # xmm0 = A[k*n + k]
    
    mov %rbx, %r9
    add $1, %r9
    
.Lu_divide_loop:
    cmp %r9, %r12
    jge .Lu_eliminate
    
    # Get A[i*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13, %rax, 8), %r11
    
    movsd (%r11), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r11)
    
    add $1, %r9
    jmp .Lu_divide_loop
    
.Lu_eliminate:
    # Eliminate: for each row i > k, subtract (A[i*n+k] * row k) from row i
    # in columns j > k
    
    mov %rbx, %r9         # r9 = i (row)
    add $1, %r9
    
.Lu_elim_row_loop:
    cmp %r9, %r12
    jge .Lu_next_column
    
    # Get A[i*n + k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13, %rax, 8), %r10
    
    movsd (%r10), %xmm2   # xmm2 = A[i*n + k]
    
    # Loop through columns j = k+1 to n-1
    mov %rbx, %r10
    add $1, %r10
    
.Lu_elim_col_loop:
    cmp %r10, %r12
    jge .Lu_elim_row_next
    
    # Get A[k*n + j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    lea (%r13, %rax, 8), %r11
    movsd (%r11), %xmm0
    
    # Get A[i*n + j]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    lea (%r13, %rax, 8), %r11
    movsd (%r11), %xmm1
    
    # A[i*n + j] -= A[i*n + k] * A[k*n + j]
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, (%r11)
    
    add $1, %r10
    jmp .Lu_elim_col_loop
    
.Lu_elim_row_next:
    add $1, %r9
    jmp .Lu_elim_row_loop
    
.Lu_next_column:
    add $1, %rbx
    jmp .Lu_col_loop
    
.Lu_zero_column:
    # Zero column found, set return value and continue
    mov %rbx, %r15
    add $1, %r15
    
    # Still need to store something in ipiv[k] (store k for safety)
    mov %rbx, (%r14, %rbx, 8)
    
    add $1, %rbx
    jmp .Lu_col_loop
    
.Lu_done:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper: compute absolute value of xmm0 (double)
.fabs_xmm0:
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm1
    andpd %xmm1, %xmm0
    ret
