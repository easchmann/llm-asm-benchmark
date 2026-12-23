.globl bicg
.align 16
bicg:
    # Arguments:
    # rdi = m (number of columns)
    # rsi = n (number of rows)
    # rdx = A (pointer to matrix)
    # rcx = s (pointer to output vector, m elements)
    # r8 = q (pointer to output vector, n elements)
    # r9 = p (pointer to input vector, m elements)
    # rsp+8 = r (pointer to input vector, n elements)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    # r8 = q (already there)
    # r9 = p (already there)
    
    mov 16(%rbp), %rax  # rax = r (from stack)
    push %rax           # Save r pointer
    
    # Initialize s to 0
    xor %rbx, %rbx      # Counter for s initialization
    xorpd %xmm0, %xmm0  # xmm0 = 0.0
    
    cmp %r12, %rbx
    jge .init_done
    
.init_loop:
    movsd %xmm0, (%r15, %rbx, 8)
    add $1, %rbx
    cmp %r12, %rbx
    jl .init_loop
    
.init_done:
    # Process each row i
    xor %r10, %r10      # i = 0 (row counter)
    
.row_loop:
    cmp %r13, %r10
    jge .done
    
    # Load r[i]
    mov 8(%rsp), %rax   # Get r pointer from stack
    movsd (%rax, %r10, 8), %xmm0  # xmm0 = r[i]
    
    # Initialize q[i] accumulator
    xorpd %xmm1, %xmm1  # xmm1 = 0.0 (accumulator for q[i])
    
    # Process columns j for this row
    xor %r11, %r11      # j = 0 (column counter)
    
.col_loop:
    cmp %r12, %r11
    jge .col_loop_done
    
    # Load A[i][j]
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax      # rax = i*m + j
    movsd (%r14, %rax, 8), %xmm2  # xmm2 = A[i][j]
    
    # Load p[j]
    movsd (%r9, %r11, 8), %xmm3   # xmm3 = p[j]
    
    # q[i] += A[i][j] * p[j]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    
    # s[j] += r[i] * A[i][j]
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4  # xmm4 = r[i] * A[i][j]
    
    movsd (%r15, %r11, 8), %xmm5  # xmm5 = s[j]
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r15, %r11, 8)  # s[j] += ...
    
    add $1, %r11
    jmp .col_loop
    
.col_loop_done:
    # Store q[i]
    movsd %xmm1, (%r8, %r10, 8)
    
    add $1, %r10
    jmp .row_loop
    
.done:
    pop %rax            # Clean up stack
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
