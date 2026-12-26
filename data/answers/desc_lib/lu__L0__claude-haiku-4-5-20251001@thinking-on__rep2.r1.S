.globl lu
lu:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    xorq %r11, %r11          # info = 0 (using r11 instead of rax)
    testq %rdi, %rdi
    jle .L_done
    
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = A
    movq %rdx, %r14          # r14 = ipiv
    
    xorq %r15, %r15          # r15 = k
.L_k_loop:
    cmpq %r15, %r12
    jge .L_done
    
    # Find pivot: p = k
    movq %r15, %r8           # r8 = p
    
    # Get initial pivot value absolute value
    movq %r15, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%r13, %rax, 8), %xmm14   # xmm14 = A[k*n + k]
    andpd sign_mask(%rip), %xmm14   # xmm14 = |A[k*n + k]|
    
    # i loop for pivot: for (long i = k + 1; i < n; i++)
    movq %r15, %r9
    incq %r9                 # r9 = i = k + 1
.L_pivot_loop:
    cmpq %r9, %r12
    jge .L_pivot_done
    
    # Calculate index for A[i*n + k]
    movq %r9, %rax
    imulq %r12, %rax
    addq %r15, %rax
    
    # Load and get absolute value
    movsd (%r13, %rax, 8), %xmm0    # xmm0 = A[i*n + k]
    movsd %xmm0, %xmm1
    andpd sign_mask(%rip), %xmm1    # xmm1 = |A[i*n + k]|
    
    # Compare with current max
    comisd %xmm14, %xmm1
    jbe .L_pivot_no_update
    
    movq %r9, %r8            # p = i
    movsd %xmm1, %xmm14      # Update max absolute value
    
.L_pivot_no_update:
    incq %r9
    jmp .L_pivot_loop
    
.L_pivot_done:
    # ipiv[k] = p
    movq %r8, (%r14, %r15, 8)
    
    # Check if A[p*n + k] == 0.0
    movq %r8, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%r13, %rax, 8), %xmm0   # xmm0 = A[p*n + k]
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .L_zero_pivot
    
    # Non-zero pivot: swap rows if p != k
    cmpq %r15, %r8
    je .L_skip_swap
    
    # for (long j = 0; j < n; j++)
    xorq %r10, %r10
.L_swap_loop:
    cmpq %r10, %r12
    jge .L_swap_done
    
    # Index for k*n + j
    movq %r15, %rax
    imulq %r12, %rax
    addq %r10, %rax
    
    # Index for p*n + j
    movq %r8, %rcx
    imulq %r12, %rcx
    addq %r10, %rcx
    
    movsd (%r13, %rax, 8), %xmm0
    movsd (%r13, %rcx, 8), %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    movsd %xmm0, (%r13, %rcx, 8)
    
    incq %r10
    jmp .L_swap_loop
    
.L_swap_done:
.L_skip_swap:
    
    # Divide elements below pivot
    movq %r15, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%r13, %rax, 8), %xmm0   # xmm0 = A[k*n + k]
    
    movq %r15, %r9
    incq %r9                 # r9 = i = k + 1
.L_divide_loop:
    cmpq %r9, %r12
    jge .L_divide_done
    
    movq %r9, %rax
    imulq %r12, %rax
    addq %r15, %rax
    
    movsd (%r13, %rax, 8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    
    incq %r9
    jmp .L_divide_loop
    
.L_divide_done:
    jmp .L_elimination
    
.L_zero_pivot:
    # Check if info is still 0
    testq %r11, %r11
    jnz .L_elimination
    
    # Set info = k + 1
    movq %r15, %r11
    incq %r11
    
.L_elimination:
    # for (long i = k + 1; i < n; i++)
    movq %r15, %r9
    incq %r9
.L_elim_i_loop:
    cmpq %r9, %r12
    jge .L_next_k
    
    # Get A[i*n + k]
    movq %r9, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%r13, %rax, 8), %xmm2   # xmm2 = A[i*n + k]
    
    # for (long j = k + 1; j < n; j++)
    movq %r15, %r10
    incq %r10
.L_elim_j_loop:
    cmpq %r10, %r12
    jge .L_elim_j_done
    
    # Get A[k*n + j]
    movq %r15, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # A[i*n + k] * A[k*n + j]
    mulsd %xmm2, %xmm0
    
    # Get A[i*n + j]
    movq %r9, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # A[i*n + j] -= A[i*n + k] * A[k*n + j]
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    
    incq %r10
    jmp .L_elim_j_loop
    
.L_elim_j_done:
    incq %r9
    jmp .L_elim_i_loop
    
.L_next_k:
    incq %r15
    jmp .L_k_loop
    
.L_done:
    movq %r11, %rax          # Return info in rax
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.section .rodata
.align 16
sign_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
