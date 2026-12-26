.globl lu
.align 16
lu:
    # Arguments:
    # rdi = n
    # rsi = A (double* array)
    # rdx = ipiv (long* array)
    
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
    # r15 = info (return value)
    # rbx = k (current column)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %r15, %r15  # info = 0
    
    # Main loop over columns
    xor %rbx, %rbx  # k = 0
.L_col_loop:
    cmp %rbx, %r12
    jle .L_col_loop_end
    
    # Find pivot: p = argmax_{i >= k} |A[i][k]|
    mov %rbx, %r8   # p = k
    
    # Calculate index for A[k][k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0  # max_val = |A[k][k]|
    call .L_fabs_xmm0
    
    # Loop over rows i = k+1 to n-1
    mov %rbx, %r9
    inc %r9          # i = k+1
.L_find_pivot_loop:
    cmp %r9, %r12
    jle .L_find_pivot_loop_end
    
    # Get A[i][k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    call .L_fabs_xmm1
    
    # Compare |A[i][k]| with max_val
    ucomisd %xmm0, %xmm1
    jbe .L_find_pivot_skip
    
    # Update max_val and p
    movsd %xmm1, %xmm0
    mov %r9, %r8     # p = i
    
.L_find_pivot_skip:
    inc %r9
    jmp .L_find_pivot_loop
    
.L_find_pivot_loop_end:
    # ipiv[k] = p
    mov %r8, (%r14,%rbx,8)
    
    # Get A[p][k]
    mov %r8, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # Check if A[p][k] != 0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .L_zero_pivot
    
    # Non-zero pivot: swap rows k and p
    cmp %r8, %rbx
    je .L_swap_done
    
    # Swap rows k and p (all n columns)
    xor %r9, %r9    # j = 0
.L_swap_loop:
    cmp %r9, %r12
    jle .L_swap_loop_end
    
    # Swap A[k][j] and A[p][j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    
    mov %r8, %r10
    imul %r12, %r10
    add %r9, %r10
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%r10,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%r10,8)
    
    inc %r9
    jmp .L_swap_loop
    
.L_swap_loop_end:
.L_swap_done:
    
    # Scale A[i][k] for i = k+1 to n-1
    # First get A[k][k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm0  # A[k][k]
    
    mov %rbx, %r9
    inc %r9          # i = k+1
.L_scale_loop:
    cmp %r9, %r12
    jle .L_scale_loop_end
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r9
    jmp .L_scale_loop
    
.L_scale_loop_end:
    jmp .L_update_matrix
    
.L_zero_pivot:
    # Zero pivot: set info if not already set
    cmp $0, %r15
    jne .L_update_matrix
    mov %rbx, %r15
    inc %r15         # info = k + 1
    
.L_update_matrix:
    # Update A[i][j] for i,j > k
    mov %rbx, %r9
    inc %r9          # i = k+1
    
.L_update_i_loop:
    cmp %r9, %r12
    jle .L_update_i_loop_end
    
    # Get A[i][k]
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    
    mov %rbx, %r10
    inc %r10         # j = k+1
    
.L_update_j_loop:
    cmp %r10, %r12
    jle .L_update_j_loop_end
    
    # A[i][j] -= A[i][k] * A[k][j]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax   # A[i][j]
    
    mov %rbx, %r11
    imul %r12, %r11
    add %r10, %r11   # A[k][j]
    
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    
    inc %r10
    jmp .L_update_j_loop
    
.L_update_j_loop_end:
    inc %r9
    jmp .L_update_i_loop
    
.L_update_i_loop_end:
    
    inc %rbx
    jmp .L_col_loop
    
.L_col_loop_end:
    # Return info
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper: Compute absolute value of xmm0 (double)
.L_fabs_xmm0:
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm2
    pand %xmm2, %xmm0
    ret

# Helper: Compute absolute value of xmm1 (double)
.L_fabs_xmm1:
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm2
    pand %xmm2, %xmm1
    ret
