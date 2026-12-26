.globl lu

lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = A
    mov %rdx, %r14        # r14 = ipiv
    xor %r15, %r15        # r15 = return value (0 initially)
    
    cmp $1, %r12
    jl .ret
    
    xor %rbx, %rbx        # rbx = k (column)
    
.col_loop:
    cmp %rbx, %r12
    jge .ret
    
    # Find pivot: largest absolute value in column k from row k to n-1
    mov %rbx, %r8         # r8 = pivot row
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Get absolute value
    movabs $0x7fffffffffffffff, %rax
    movq %rax, %xmm1
    movsd %xmm0, %xmm2
    andpd %xmm1, %xmm2    # xmm2 = fabs(A[k,k])
    
    mov %rbx, %r9
    add $1, %r9
    
.find_pivot_loop:
    cmp %r9, %r12
    jge .pivot_found
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0
    movsd %xmm0, %xmm3
    andpd %xmm1, %xmm3
    
    comisd %xmm3, %xmm2
    jae .skip_update
    
    movsd %xmm3, %xmm2
    mov %r9, %r8
    
.skip_update:
    inc %r9
    jmp .find_pivot_loop
    
.pivot_found:
    # xmm2 has absolute value of pivot
    xorpd %xmm0, %xmm0
    comisd %xmm2, %xmm0
    je .zero_pivot
    jp .zero_pivot
    
    # Non-zero pivot
    mov %r8, (%r14, %rbx, 8)
    
    # Swap rows if needed
    cmp %rbx, %r8
    je .skip_swap
    
    xor %r9, %r9
.swap_loop:
    cmp %r9, %r12
    jge .skip_swap
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    mov %r8, %r10
    imul %r12, %r10
    add %r9, %r10
    movsd (%r13, %r10, 8), %xmm3
    
    movsd %xmm3, (%r13, %rax, 8)
    movsd %xmm0, (%r13, %r10, 8)
    
    inc %r9
    jmp .swap_loop
    
.skip_swap:
    # Get diagonal
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # Divide column entries below diagonal
    mov %rbx, %r9
    inc %r9
    
.divide_loop:
    cmp %r9, %r12
    jge .do_eliminate
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    
    inc %r9
    jmp .divide_loop
    
.do_eliminate:
    # Elimination
    mov %rbx, %r9
    inc %r9
    
.elim_row_loop:
    cmp %r9, %r12
    jge .next_col
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mov %rbx, %r10
    inc %r10
    
.elim_col_loop:
    cmp %r10, %r12
    jge .next_row
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm3
    movsd %xmm3, (%r13, %rax, 8)
    
    inc %r10
    jmp .elim_col_loop
    
.next_row:
    inc %r9
    jmp .elim_row_loop
    
.next_col:
    inc %rbx
    jmp .col_loop
    
.zero_pivot:
    cmp $0, %r15
    jne .next_col
    mov %rbx, %r15
    inc %r15
    jmp .next_col
    
.ret:
    mov %r15, %rax
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
