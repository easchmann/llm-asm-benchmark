.globl lu

lu:
    # rdi = n
    # rsi = A (pointer to double array)
    # rdx = ipiv (pointer to long array)
    
    # Handle n <= 0 (though n >= 1 is guaranteed)
    cmp $0, %rdi
    jle .Lreturn_zero
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = A
    mov %rdx, %r14           # r14 = ipiv
    xor %r15, %r15           # r15 = return value (0 initially)
    
    xor %rbx, %rbx           # rbx = k (column index)
    
.Lcolumn_loop:
    cmp %r12, %rbx
    jge .Ldone
    
    # Find pivot in column k, rows k to n-1
    # Start at row k
    mov %rbx, %rax           # rax = k
    mov %rbx, %rcx           # rcx = p (pivot row)
    
    # Compute A[k*n + k] address
    mov %rbx, %r8            # r8 = k
    imul %r12, %r8           # r8 = k*n
    add %rbx, %r8            # r8 = k*n + k
    lea (%r13,%r8,8), %r9    # r9 = &A[k*n + k]
    
    movsd (%r9), %xmm0       # xmm0 = A[k*n + k]
    call .Lfabs_xmm0         # xmm0 = |A[k*n + k]|
    movsd %xmm0, %xmm1       # xmm1 = max_val
    
    mov %rbx, %rcx           # rcx = p (pivot row)
    
    # Check rows k+1 to n-1
    mov %rbx, %rax
    inc %rax                 # rax = k+1
    
.Lpivot_search:
    cmp %r12, %rax
    jge .Lpivot_found
    
    # Compute A[rax*n + k] address
    mov %rax, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    
    movsd (%r9), %xmm0
    call .Lfabs_xmm0
    
    # Compare with current max
    ucomisd %xmm1, %xmm0
    jbe .Lpivot_skip
    
    # Update max and pivot row
    movsd %xmm0, %xmm1
    mov %rax, %rcx
    
.Lpivot_skip:
    inc %rax
    jmp .Lpivot_search
    
.Lpivot_found:
    # rcx = p (pivot row)
    # Check if max is zero
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jp .Lzero_column         # NaN case
    je .Lzero_column         # Zero pivot
    
    # Store p in ipiv[k]
    mov %rcx, (%r14,%rbx,8)
    
    # Swap rows k and p if k != p
    cmp %rbx, %rcx
    je .Lno_swap
    
    # Swap rows k and p (full length)
    xor %rax, %rax           # rax = j (column index)
    
.Lswap_loop:
    cmp %r12, %rax
    jge .Lno_swap
    
    # Compute A[k*n + rax] and A[p*n + rax]
    mov %rbx, %r8
    imul %r12, %r8
    add %rax, %r8
    lea (%r13,%r8,8), %r9    # r9 = &A[k*n + rax]
    
    mov %rcx, %r8
    imul %r12, %r8
    add %rax, %r8
    lea (%r13,%r8,8), %r10   # r10 = &A[p*n + rax]
    
    movsd (%r9), %xmm0
    movsd (%r10), %xmm2
    movsd %xmm2, (%r9)
    movsd %xmm0, (%r10)
    
    inc %rax
    jmp .Lswap_loop
    
.Lno_swap:
    # Divide entries below diagonal by diagonal entry
    # Compute A[k*n + k]
    mov %rbx, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    movsd (%r9), %xmm1       # xmm1 = A[k*n + k]
    
    mov %rbx, %rax
    inc %rax                 # rax = k+1
    
.Ldivide_loop:
    cmp %r12, %rax
    jge .Lsubtract_phase
    
    # Compute A[rax*n + k]
    mov %rax, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    
    movsd (%r9), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r9)
    
    inc %rax
    jmp .Ldivide_loop
    
.Lsubtract_phase:
    # For each row i > k, subtract (A[i*n+k] * A[k*j]) from A[i*n+j] for j > k
    mov %rbx, %rax
    inc %rax                 # rax = i (row index)
    
.Lsubtract_row_loop:
    cmp %r12, %rax
    jge .Lnext_column
    
    # Compute A[i*n + k]
    mov %rax, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    movsd (%r9), %xmm2       # xmm2 = A[i*n + k]
    
    mov %rbx, %r10
    inc %r10                 # r10 = j
    
.Lsubtract_col_loop:
    cmp %r12, %r10
    jge .Lsubtract_row_next
    
    # Compute A[k*n + j] and A[i*n + j]
    mov %rbx, %r8
    imul %r12, %r8
    add %r10, %r8
    lea (%r13,%r8,8), %r9    # r9 = &A[k*n + j]
    
    mov %rax, %r8
    imul %r12, %r8
    add %r10, %r8
    lea (%r13,%r8,8), %r11   # r11 = &A[i*n + j]
    
    movsd (%r9), %xmm0
    mulsd %xmm2, %xmm0
    movsd (%r11), %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, (%r11)
    
    inc %r10
    jmp .Lsubtract_col_loop
    
.Lsubtract_row_next:
    inc %rax
    jmp .Lsubtract_row_loop
    
.Lnext_column:
    inc %rbx
    jmp .Lcolumn_loop
    
.Lzero_column:
    # Set return value if not already set
    test %r15, %r15
    jnz .Lskip_set_return
    mov %rbx, %r15
    inc %r15                 # return k+1
.Lskip_set_return:
    inc %rbx
    jmp .Lcolumn_loop
    
.Ldone:
    mov %r15, %rax           # Return value in rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lfabs_xmm0:
    # Take absolute value of xmm0
    mov $0x7fffffffffffffff, %rax
    mov %rax, %xmm3
    psllq $32, %xmm3
    psrlq $32, %xmm3
    andpd %xmm3, %xmm0
    ret

.Lreturn_zero:
    xor %rax, %rax
    ret
