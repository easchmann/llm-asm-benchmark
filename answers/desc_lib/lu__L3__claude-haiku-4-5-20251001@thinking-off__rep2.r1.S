.globl lu

lu:
    # rdi = n
    # rsi = A (pointer to double array)
    # rdx = ipiv (pointer to long array)
    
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
    mov %rbx, %rcx           # rcx = p (pivot row)
    
    # Compute A[k*n + k] address
    mov %rbx, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    
    movsd (%r9), %xmm0
    call .Lfabs_xmm0
    movsd %xmm0, %xmm1       # xmm1 = max_val
    
    # Check rows k+1 to n-1
    mov %rbx, %rax
    inc %rax
    
.Lpivot_search:
    cmp %r12, %rax
    jge .Lpivot_found
    
    # Compute A[rax*n + k]
    mov %rax, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    
    movsd (%r9), %xmm0
    call .Lfabs_xmm0
    
    ucomisd %xmm1, %xmm0
    jbe .Lpivot_skip
    
    movsd %xmm0, %xmm1
    mov %rax, %rcx
    
.Lpivot_skip:
    inc %rax
    jmp .Lpivot_search
    
.Lpivot_found:
    # Check if max is zero
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jp .Lzero_column
    je .Lzero_column
    
    # Store p in ipiv[k]
    mov %rcx, (%r14,%rbx,8)
    
    # Swap rows k and p if k != p
    cmp %rbx, %rcx
    je .Lno_swap
    
    # Swap rows k and p (full length)
    xor %rax, %rax
    
.Lswap_loop:
    cmp %r12, %rax
    jge .Lno_swap
    
    mov %rbx, %r8
    imul %r12, %r8
    add %rax, %r8
    lea (%r13,%r8,8), %r9
    
    mov %rcx, %r8
    imul %r12, %r8
    add %rax, %r8
    lea (%r13,%r8,8), %r10
    
    movsd (%r9), %xmm0
    movsd (%r10), %xmm2
    movsd %xmm2, (%r9)
    movsd %xmm0, (%r10)
    
    inc %rax
    jmp .Lswap_loop
    
.Lno_swap:
    # Divide entries below diagonal by diagonal entry
    mov %rbx, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    movsd (%r9), %xmm1
    
    mov %rbx, %rax
    inc %rax
    
.Ldivide_loop:
    cmp %r12, %rax
    jge .Lsubtract_phase
    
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
    mov %rbx, %rax
    inc %rax
    
.Lsubtract_row_loop:
    cmp %r12, %rax
    jge .Lnext_column
    
    mov %rax, %r8
    imul %r12, %r8
    add %rbx, %r8
    lea (%r13,%r8,8), %r9
    movsd (%r9), %xmm2
    
    mov %rbx, %r10
    inc %r10
    
.Lsubtract_col_loop:
    cmp %r12, %r10
    jge .Lsubtract_row_next
    
    mov %rbx, %r8
    imul %r12, %r8
    add %r10, %r8
    lea (%r13,%r8,8), %r9
    
    mov %rax, %r8
    imul %r12, %r8
    add %r10, %r8
    lea (%r13,%r8,8), %r11
    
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
    test %r15, %r15
    jnz .Lskip_set_return
    mov %rbx, %r15
    inc %r15
.Lskip_set_return:
    inc %rbx
    jmp .Lcolumn_loop
    
.Ldone:
    mov %r15, %rax
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lfabs_xmm0:
    # Absolute value of double in xmm0
    push %r9
    movq %xmm0, %r9         # Move double to 64-bit register
    movabs $0x7fffffffffffffff, %rax  # Load mask with movabs
    and %rax, %r9           # Clear sign bit
    movq %r9, %xmm0         # Move back to xmm0
    pop %r9
    ret

.Lreturn_zero:
    xor %rax, %rax
    ret
