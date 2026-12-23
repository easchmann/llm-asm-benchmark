.globl bicg
bicg:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.init_s:
    cmp %rdi, %rax
    jge .init_s_done
    movsd %xmm0, (%rcx, %rax, 8)
    add $1, %rax
    jmp .init_s
    
.init_s_done:
    xor %r10, %r10
    
.row_loop:
    cmp %rsi, %r10
    jge .done
    
    # Cache i*m for index calculations
    mov %r10, %r11
    imul %rdi, %r11
    mov %r11, -8(%rbp)
    
    # Calculate q[i] = sum of A[i*m+j] * p[j]
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.q_loop:
    cmp %rdi, %rax
    jge .q_loop_end
    
    # Calculate A[i*m+j]
    mov -8(%rbp), %r11
    add %rax, %r11
    
    movsd (%rdx, %r11, 8), %xmm1
    movsd (%r9, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rax
    jmp .q_loop
    
.q_loop_end:
    movsd %xmm0, (%r8, %r10, 8)
    
    # Load r[i] for s update
    mov 16(%rbp), %r11
    movsd (%r11, %r10, 8), %xmm3
    
    xor %rax, %rax
    
.s_loop:
    cmp %rdi, %rax
    jge .s_loop_end
    
    # Calculate A[i*m+j]
    mov -8(%rbp), %r11
    add %rax, %r11
    
    # s[j] = s[j] + r[i] * A[i*m+j]
    movsd (%rdx, %r11, 8), %xmm1
    movsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rcx, %rax, 8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rcx, %rax, 8)
    
    add $1, %rax
    jmp .s_loop
    
.s_loop_end:
    add $1, %r10
    jmp .row_loop
    
.done:
    add $8, %rsp
    pop %rbp
    ret
