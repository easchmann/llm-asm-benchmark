.globl lu

lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = A
    mov %rdx, %r14            # r14 = ipiv
    xor %r15, %r15            # r15 = return value
    
    xor %rbx, %rbx            # rbx = k
    
.Lcolumn_loop:
    cmp %r12, %rbx
    jge .Ldone
    
    # Find pivot
    mov %rbx, %rcx             # rcx = pivot_row
    
    # Compute A[k, k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %r8
    movsd (%r8), %xmm0
    
    # Get absolute value
    movq %xmm0, %rax
    movabs $0x7fffffffffffffff, %r9
    and %r9, %rax
    movq %rax, %xmm1           # xmm1 = max value
    
    # Search from k+1
    mov %rbx, %rax
    inc %rax
    
.Lpivot_search:
    cmp %r12, %rax
    jge .Lpivot_found
    
    mov %rax, %r9
    imul %r12, %r9
    add %rbx, %r9
    lea (%r13,%r9,8), %r10
    movsd (%r10), %xmm0
    
    # Get absolute value
    movq %xmm0, %r9
    movabs $0x7fffffffffffffff, %r10
    and %r10, %r9
    movq %r9, %xmm0
    
    ucomisd %xmm1, %xmm0
    jbe .Lpivot_skip
    movsd %xmm0, %xmm1
    mov %rax, %rcx
    
.Lpivot_skip:
    inc %rax
    jmp .Lpivot_search
    
.Lpivot_found:
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jp .Lzero_column
    je .Lzero_column
    
    # Store pivot row
    mov %rcx, (%r14,%rbx,8)
    
    # Swap if needed
    cmp %rbx, %rcx
    je .Lno_swap
    
    # Compute addresses
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r8     # r8 = &A[k, 0]
    
    mov %rcx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r9     # r9 = &A[p, 0]
    
    xor %rax, %rax
    
.Lswap_loop:
    cmp %r12, %rax
    jge .Lno_swap
    
    movsd (%r8,%rax,8), %xmm0
    movsd (%r9,%rax,8), %xmm2
    movsd %xmm2, (%r8,%rax,8)
    movsd %xmm0, (%r9,%rax,8)
    
    inc %rax
    jmp .Lswap_loop
    
.Lno_swap:
    # Get diagonal element and divide
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %r8
    movsd (%r8), %xmm5         # xmm5 = A[k,k]
    
    mov %rbx, %rax
    inc %rax
    
.Ldivide_loop:
    cmp %r12, %rax
    jge .Lsubtract_phase
    
    mov %rax, %r9
    imul %r12, %r9
    add %rbx, %r9
    lea (%r13,%r9,8), %r10
    
    movsd (%r10), %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%r10)
    
    inc %rax
    jmp .Ldivide_loop
    
.Lsubtract_phase:
    # For each row i > k
    mov %rbx, %rax
    inc %rax
    
.Lsubtract_row_loop:
    cmp %r12, %rax
    jge .Lnext_column
    
    # Compute base address for row i
    mov %rax, %r9
    imul %r12, %r9
    lea (%r13,%r9,8), %r10     # r10 = &A[i, 0]
    
    # Get A[i, k] (multiplier)
    movsd (%r10,%rbx,8), %xmm6
    
    # Compute base address for row k  
    mov %rbx, %r9
    imul %r12, %r9
    lea (%r13,%r9,8), %r11     # r11 = &A[k, 0]
    
    # For each column j > k
    mov %rbx, %r9
    inc %r9
    
.Lsubtract_col_loop:
    cmp %r12, %r9
    jge .Lsubtract_row_next
    
    # A[i,j] -= A[i,k] * A[k,j]
    movsd (%r11,%r9,8), %xmm0  # A[k,j]
    mulsd %xmm6, %xmm0         # A[i,k] * A[k,j]
    movsd (%r10,%r9,8), %xmm1  # A[i,j]
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%r9,8)
    
    inc %r9
    jmp .Lsubtract_col_loop
    
.Lsubtract_row_next:
    inc %rax
    jmp .Lsubtract_row_loop
    
.Lnext_column:
    inc %rbx
    jmp .Lcolumn_loop
    
.Lzero_column:
    # Store current row k in ipiv[k]
    mov %rbx, (%r14,%rbx,8)
    
    # Set return value to k+1 if not already set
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
