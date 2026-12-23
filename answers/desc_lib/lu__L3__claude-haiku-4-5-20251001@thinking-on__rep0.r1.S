.globl lu
lu:
    # rdi = n
    # rsi = A (pointer to n x n matrix of doubles, row-major)
    # rdx = ipiv (pointer to array of n longs)
    # Return value in rax
    
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = A
    mov %rdx, %r14      # r14 = ipiv
    xor %r15, %r15      # r15 = return value (0 initially)
    
    # Check if n < 1
    cmp $1, %r12
    jl .Lreturn_final
    
    xor %r8, %r8        # r8 = k (column index)
    
.Lcolumn_loop:
    cmp %r12, %r8
    jge .Lreturn_final
    
    # Find pivot in column k (rows k to n-1)
    mov %r8, %rbx       # rbx = pivot row (initially k)
    
    # Get A[k, k] and compute its absolute value
    mov %r8, %rax
    imul %r12, %rax     # rax = k * n
    add %r8, %rax       # rax = k * n + k
    movsd (%r13, %rax, 8), %xmm0
    
    xorpd %xmm1, %xmm1  # xmm1 = 0.0
    ucomisd %xmm1, %xmm0
    jae .Lk_positive    # if A[k,k] >= 0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0  # xmm0 = -xmm0
.Lk_positive:
    movsd %xmm0, %xmm7  # xmm7 = max absolute value
    
    # Loop through rows k+1 to n-1
    mov %r8, %rcx
    inc %rcx             # rcx = k + 1
    
.Lfind_pivot_loop:
    cmp %r12, %rcx
    jge .Lpivot_found
    
    # Get A[rcx, k] and compute its absolute value
    mov %rcx, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lrcx_positive
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0  # xmm0 = -xmm0
.Lrcx_positive:
    
    # Compare with current max
    ucomisd %xmm7, %xmm0
    jbe .Lnot_larger    # if new value <= max, skip update
    
    mov %rcx, %rbx      # update pivot row
    movsd %xmm0, %xmm7  # update max value
    
.Lnot_larger:
    inc %rcx
    jmp .Lfind_pivot_loop
    
.Lpivot_found:
    # Store pivot row in ipiv[k]
    mov %rbx, (%r14, %r8, 8)
    
    # Check if pivot is zero
    xorpd %xmm0, %xmm0
    ucomisd %xmm7, %xmm0
    je .Lzero_pivot
    
    # Swap rows k and rbx if rbx != k
    cmp %r8, %rbx
    je .Lno_swap
    
    xor %r10, %r10      # r10 = j
    
.Lswap_loop:
    cmp %r12, %r10
    jge .Lno_swap
    
    # Calculate addresses: A[k, j] and A[rbx, j]
    mov %r8, %rax
    imul %r12, %rax
    add %r10, %rax
    
    mov %rbx, %r11
    imul %r12, %r11
    add %r10, %r11
    
    # Swap
    movsd (%r13, %rax, 8), %xmm2
    movsd (%r13, %r11, 8), %xmm3
    movsd %xmm3, (%r13, %rax, 8)
    movsd %xmm2, (%r13, %r11, 8)
    
    inc %r10
    jmp .Lswap_loop
    
.Lno_swap:
    # Get pivot value A[k, k]
    mov %r8, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Process rows below: divide by pivot and eliminate
    mov %r8, %r9
    inc %r9             # r9 = k + 1
    
.Leliminate_loop:
    cmp %r12, %r9
    jge .Lnext_column
    
    # Get A[i, k] and divide by pivot
    mov %r9, %rax
    imul %r12, %rax
    add %r8, %rax
    
    movsd (%r13, %rax, 8), %xmm1
    divsd %xmm0, %xmm1  # xmm1 = A[i,k] / A[k,k]
    movsd %xmm1, (%r13, %rax, 8)
    
    # Subtract scaled row k from row i, for columns > k
    mov %r8, %r10
    inc %r10            # r10 = k + 1
    
.Lsubtract_loop:
    cmp %r12, %r10
    jge .Lnext_row
    
    # Get A[k, j]
    mov %r8, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    movsd (%r13, %rcx, 8), %xmm2
    
    # Multiply by multiplier
    mulsd %xmm1, %xmm2
    
    # Get A[i, j]
    mov %r9, %r11
    imul %r12, %r11
    add %r10, %r11
    movsd (%r13, %r11, 8), %xmm3
    
    # Subtract and store
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r13, %r11, 8)
    
    inc %r10
    jmp .Lsubtract_loop
    
.Lnext_row:
    inc %r9
    jmp .Leliminate_loop
    
.Lzero_pivot:
    # Record return value as k+1, but only for first zero column
    test %r15, %r15
    jnz .Lnext_column_skip
    
    mov %r8, %r15
    inc %r15
    
.Lnext_column_skip:
    
.Lnext_column:
    inc %r8
    jmp .Lcolumn_loop
    
.Lreturn_final:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
