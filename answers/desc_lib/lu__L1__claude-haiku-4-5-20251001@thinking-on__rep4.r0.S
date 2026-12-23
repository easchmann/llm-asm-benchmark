.globl lu
lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %r15, %r15          # info = 0
    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv
    
    cmp $1, %r12
    jl .done
    
    xor %r8, %r8            # k = 0
    
.col_loop:
    cmp %r12, %r8
    jge .col_loop_end
    
    # Find pivot: p = index with largest |A[i][k]| for i >= k
    mov %r8, %r9            # p = k
    
    # Load |A[k][k]|
    mov %r8, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm0
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm1
    andpd %xmm1, %xmm0      # xmm0 = |A[k][k]|
    
    mov %r8, %r10
    inc %r10                # i = k + 1
    
.find_pivot_loop:
    cmp %r12, %r10
    jge .pivot_found
    
    # Load |A[i][k]|
    mov %r10, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm2
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm3
    andpd %xmm3, %xmm2      # xmm2 = |A[i][k]|
    
    comisd %xmm0, %xmm2
    jbe .pivot_no_update
    
    mov %r10, %r9           # p = i
    movsd %xmm2, %xmm0      # update max
    
.pivot_no_update:
    inc %r10
    jmp .find_pivot_loop
    
.pivot_found:
    # ipiv[k] = p
    mov %r9, (%r14, %r8, 8)
    
    # Load A[p][k]
    mov %r9, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm4
    
    # Check if A[p][k] != 0
    pxor %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je .zero_pivot_case
    
    # Non-zero pivot: swap rows k and p if needed
    cmp %r8, %r9
    je .no_swap_needed
    
    # Swap rows
    xor %r10, %r10          # j = 0
.swap_rows:
    cmp %r12, %r10
    jge .swap_done
    
    mov %r8, %rcx
    imul %r12, %rcx
    add %r10, %rcx
    shl $3, %rcx
    
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    shl $3, %rax
    
    movsd (%r13, %rcx), %xmm6
    movsd (%r13, %rax), %xmm7
    movsd %xmm7, (%r13, %rcx)
    movsd %xmm6, (%r13, %rax)
    
    inc %r10
    jmp .swap_rows
    
.swap_done:
.no_swap_needed:
    
    # Divide A[i][k] by A[k][k] for i > k
    mov %r8, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm4  # A[k][k]
    
    mov %r8, %r10
    inc %r10
    
.divide_loop:
    cmp %r12, %r10
    jge .divide_done
    
    mov %r10, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    shl $3, %rcx
    
    movsd (%r13, %rcx), %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, (%r13, %rcx)
    
    inc %r10
    jmp .divide_loop
    
.divide_done:
    jmp .update_submatrix
    
.zero_pivot_case:
    # Set info = k + 1 if info == 0
    cmp $0, %r15
    jne .update_submatrix
    
    mov %r8, %r15
    inc %r15
    
.update_submatrix:
    # Update A[i][j] -= A[i][k] * A[k][j] for i, j > k
    mov %r8, %r10
    inc %r10
    
.outer_update_loop:
    cmp %r12, %r10
    jge .outer_update_done
    
    mov %r8, %r11
    inc %r11
    
.inner_update_loop:
    cmp %r12, %r11
    jge .inner_update_done
    
    # Load A[i][k]
    mov %r10, %rcx
    imul %r12, %rcx
    add %r8, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm5
    
    # Load A[k][j]
    mov %r8, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm6
    
    # Load A[i][j]
    mov %r10, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    shl $3, %rcx
    movsd (%r13, %rcx), %xmm7
    
    # A[i][j] -= A[i][k] * A[k][j]
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm7
    movsd %xmm7, (%r13, %rcx)
    
    inc %r11
    jmp .inner_update_loop
    
.inner_update_done:
    inc %r10
    jmp .outer_update_loop
    
.outer_update_done:
    inc %r8
    jmp .col_loop
    
.col_loop_end:
    mov %r15, %rax
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
