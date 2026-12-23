.globl bicg
.align 16
bicg:
    push %rbp
    mov %rsp, %rbp
    
    # Load 7th argument (r pointer) from stack
    mov 16(%rbp), %r11
    
    # Initialize s array to 0
    pxor %xmm0, %xmm0
    xor %rax, %rax
    
bicg_clear_s:
    cmp %rax, %rdi
    jge bicg_clear_done
    movsd %xmm0, (%rcx, %rax, 8)
    add $1, %rax
    jmp bicg_clear_s
    
bicg_clear_done:
    # Main loop over rows (i = 0 to n-1)
    xor %r10, %r10  # i counter
    
bicg_row_loop:
    cmp %r10, %rsi
    jge bicg_done
    
    # Initialize q[i] accumulator to 0
    pxor %xmm1, %xmm1
    
    # Load r[i]
    movsd (%r11, %r10, 8), %xmm5
    
    # Compute row offset: i*m
    mov %r10, %rax
    imul %rdi, %rax
    
    # Inner loop over columns (j = 0 to m-1)
    xor %r13, %r13  # j counter
    
bicg_j_loop:
    cmp %r13, %rdi
    jge bicg_j_done
    
    # Compute index in matrix: i*m + j
    mov %rax, %r12
    add %r13, %r12
    
    # Load A[i][j]
    movsd (%rdx, %r12, 8), %xmm2
    
    # Load p[j]
    movsd (%r9, %r13, 8), %xmm3
    
    # q[i] += A[i][j] * p[j]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    
    # s[j] += r[i] * A[i][j]
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd (%rcx, %r13, 8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rcx, %r13, 8)
    
    add $1, %r13
    jmp bicg_j_loop
    
bicg_j_done:
    # Store q[i]
    movsd %xmm1, (%r8, %r10, 8)
    
    add $1, %r10
    jmp bicg_row_loop
    
bicg_done:
    pop %rbp
    ret
