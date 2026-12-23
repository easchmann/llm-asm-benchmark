.globl bicg
.align 16
bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # [rsp+8] = r (before push; at [rsp+16] after push %r12)
    
    push %r12
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0
    xor %r10, %r10
    cmp %rdi, %r10
    jge .init_done
    
.init_loop:
    movsd %xmm0, (%rcx, %r10, 8)
    inc %r10
    cmp %rdi, %r10
    jl .init_loop
    
.init_done:
    # Load r pointer from stack
    mov 16(%rsp), %r12
    
    # Initialize row counter
    xor %r11, %r11
    cmp %rsi, %r11
    jge .row_loop_done
    
.row_loop:
    # Calculate q[i] = sum of A[i][j] * p[j]
    xorpd %xmm1, %xmm1
    xor %r10, %r10
    cmp %rdi, %r10
    jge .col_q_done
    
.col_q_loop:
    mov %r11, %rax
    imul %rdi, %rax
    add %r10, %rax
    
    movsd (%rdx, %rax, 8), %xmm2
    movsd (%r9, %r10, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    cmp %rdi, %r10
    jl .col_q_loop
    
.col_q_done:
    movsd %xmm1, (%r8, %r11, 8)
    
    # Update s[j] += r[i] * A[i][j]
    movsd (%r12, %r11, 8), %xmm4
    xor %r10, %r10
    cmp %rdi, %r10
    jge .col_s_done
    
.col_s_loop:
    mov %r11, %rax
    imul %rdi, %rax
    add %r10, %rax
    
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm4, %xmm2
    addsd (%rcx, %r10, 8), %xmm2
    movsd %xmm2, (%rcx, %r10, 8)
    
    inc %r10
    cmp %rdi, %r10
    jl .col_s_loop
    
.col_s_done:
    inc %r11
    cmp %rsi, %r11
    jl .row_loop
    
.row_loop_done:
    pop %r12
    ret
