.globl bicg
.text
bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # [rsp+8] = r (stack argument, after return address)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = m
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = s
    mov %r8, %rbx         # rbx = q
    mov %r9, %r10         # r10 = p
    mov 16(%rbp), %r11    # r11 = r (from stack)
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0    # xmm0 = 0.0
    xor %rcx, %rcx        # counter
    
    cmp $0, %r12
    jle .init_done
    
.init_loop:
    movsd %xmm0, (%r15, %rcx, 8)
    add $1, %rcx
    cmp %r12, %rcx
    jl .init_loop
    
.init_done:
    # Main loop over rows i
    xor %r8d, %r8d        # i = 0
    
.row_loop:
    cmp %r13, %r8
    jge .row_loop_end
    
    # Load r[i]
    movsd (%r11, %r8, 8), %xmm1
    
    # Compute q[i] = sum of A[i][j] * p[j]
    xorpd %xmm2, %xmm2    # accumulator for q[i]
    xor %rcx, %rcx        # j = 0
    
.q_loop:
    cmp %r12, %rcx
    jge .q_loop_end
    
    # Calculate offset for A[i*m + j]
    mov %r8, %rax
    imul %r12, %rax
    add %rcx, %rax
    
    # Load A[i*m + j]
    movsd (%r14, %rax, 8), %xmm3
    
    # Load p[j]
    movsd (%r10, %rcx, 8), %xmm4
    
    # A[i][j] * p[j]
    mulsd %xmm4, %xmm3
    
    # Accumulate
    addsd %xmm3, %xmm2
    
    add $1, %rcx
    jmp .q_loop
    
.q_loop_end:
    # Store q[i]
    movsd %xmm2, (%rbx, %r8, 8)
    
    # Update s for this row: s[j] += r[i] * A[i][j]
    xor %rcx, %rcx        # j = 0
    
.s_loop:
    cmp %r12, %rcx
    jge .s_loop_end
    
    # Calculate offset for A[i*m + j]
    mov %r8, %rax
    imul %r12, %rax
    add %rcx, %rax
    
    # Load A[i*m + j]
    movsd (%r14, %rax, 8), %xmm3
    
    # r[i] * A[i][j]
    mulsd %xmm1, %xmm3
    
    # Load s[j]
    movsd (%r15, %rcx, 8), %xmm4
    
    # s[j] += r[i] * A[i][j]
    addsd %xmm3, %xmm4
    
    # Store s[j]
    movsd %xmm4, (%r15, %rcx, 8)
    
    add $1, %rcx
    jmp .s_loop
    
.s_loop_end:
    add $1, %r8
    jmp .row_loop
    
.row_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
