.globl bicg
.text
bicg:
    # Arguments:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # 24(%rsp) = r (after two pushes below)
    
    # Save callee-saved registers
    pushq %r13
    pushq %r12
    
    # Load r pointer from stack
    mov 24(%rsp), %r10
    
    # Initialize s to 0
    xor %r11, %r11
.s_init_loop:
    cmp %rdi, %r11
    jge .s_init_done
    movq $0, (%rcx, %r11, 8)
    inc %r11
    jmp .s_init_loop
.s_init_done:
    
    # Loop over rows
    xor %r13, %r13
.row_loop:
    cmp %rsi, %r13
    jge .done
    
    # Load r[i]
    movsd (%r10, %r13, 8), %xmm5
    
    # Compute i*m (array offset for row i)
    mov %r13, %r11
    imul %rdi, %r11
    
    # Initialize q[i] = 0
    pxor %xmm0, %xmm0
    
    # Loop over columns
    xor %rax, %rax
.col_loop:
    cmp %rdi, %rax
    jge .col_loop_done
    
    # Load A[i*m + j]
    lea (%rdx, %r11, 8), %r12
    movsd (%r12, %rax, 8), %xmm1
    
    # Load p[j]
    movsd (%r9, %rax, 8), %xmm2
    
    # q[i] += A[i*m + j] * p[j]
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %rax, 8), %xmm4
    movsd %xmm1, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx, %rax, 8)
    
    inc %rax
    jmp .col_loop
.col_loop_done:
    
    # Store q[i]
    movsd %xmm0, (%r8, %r13, 8)
    
    inc %r13
    jmp .row_loop
.done:
    
    # Restore callee-saved registers
    popq %r12
    popq %r13
    ret
