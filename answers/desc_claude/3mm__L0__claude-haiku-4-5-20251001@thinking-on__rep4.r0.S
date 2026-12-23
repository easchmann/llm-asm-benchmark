.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $48, %rsp          # Allocate space for 6 pointers
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters in registers
    movq %rdi, %r10         # ni
    movq %rsi, %r11         # nj
    movq %rdx, %r12         # nk
    movq %rcx, %r13         # nl
    movq %r8, %r14          # nm
    movq %r9, %r15          # E
    
    # Save other pointers on stack
    movq 16(%rbp), %rax
    movq %rax, -8(%rbp)     # A
    movq 24(%rbp), %rax
    movq %rax, -16(%rbp)    # B
    movq 32(%rbp), %rax
    movq %rax, -24(%rbp)    # F
    movq 40(%rbp), %rax
    movq %rax, -32(%rbp)    # C
    movq 48(%rbp), %rax
    movq %rax, -40(%rbp)    # D
    movq 56(%rbp), %rax
    movq %rax, -48(%rbp)    # G
    
    # ===== First: E = A * B =====
    xorq %r8, %r8           # i = 0
.L_e_i_loop:
    cmpq %r10, %r8
    jge .L_e_i_end
    xorq %r9, %r9           # j = 0
.L_e_j_loop:
    cmpq %r11, %r9
    jge .L_e_j_end
    
    xorpd %xmm0, %xmm0
    movq %r8, %rax
    imulq %r11, %rax
    addq %r9, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    xorq %rsi, %rsi         # k = 0
.L_e_k_loop:
    cmpq %r12, %rsi
    jge .L_e_k_end
    
    movq -8(%rbp), %rax
    movq %r8, %rbx
    imulq %r12, %rbx
    addq %rsi, %rbx
    movsd (%rax,%rbx,8), %xmm1
    
    movq -16(%rbp), %rax
    movq %rsi, %rbx
    imulq %r11, %rbx
    addq %r9, %rbx
    movsd (%rax,%rbx,8), %xmm2
    
    movq %r8, %rax
    imulq %r11, %rax
    addq %r9, %rax
    movsd (%r15,%rax,8), %xmm0
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    addq $1, %rsi
    jmp .L_e_k_loop
.L_e_k_end:
    addq $1, %r9
    jmp .L_e_j_loop
.L_e_j_end:
    addq $1, %r8
    jmp .L_e_i_loop
.L_e_i_end:
    
    # ===== Second: F = C * D =====
    xorq %r8, %r8           # i = 0
.L_f_i_loop:
    cmpq %r11, %r8
    jge .L_f_i_end
    xorq %r9, %r9           # j = 0
.L_f_j_loop:
    cmpq %r13, %r9
    jge .L_f_j_end
    
    xorpd %xmm0, %xmm0
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq -24(%rbp), %rbx
    movsd %xmm0, (%rbx,%rax,8)
    
    xorq %rsi, %rsi         # k = 0
.L_f_k_loop:
    cmpq %r14, %rsi
    jge .L_f_k_end
    
    movq -32(%rbp), %rax
    movq %r8, %rbx
    imulq %r14, %rbx
    addq %rsi, %rbx
    movsd (%rax,%rbx,8), %xmm1
    
    movq -40(%rbp), %rax
    movq %rsi, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    movsd (%rax,%rbx,8), %xmm2
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq -24(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm0
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    
    addq $1, %rsi
    jmp .L_f_k_loop
.L_f_k_end:
    addq $1, %r9
    jmp .L_f_j_loop
.L_f_j_end:
    addq $1, %r8
    jmp .L_f_i_loop
.L_f_i_end:
    
    # ===== Third: G = E * F =====
    xorq %r8, %r8           # i = 0
.L_g_i_loop:
    cmpq %r10, %r8
    jge .L_g_i_end
    xorq %r9, %r9           # j = 0
.L_g_j_loop:
    cmpq %r13, %r9
    jge .L_g_j_end
    
    xorpd %xmm0, %xmm0
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq -48(%rbp), %rbx
    movsd %xmm0, (%rbx,%rax,8)
    
    xorq %rsi, %rsi         # k = 0
.L_g_k_loop:
    cmpq %r11, %rsi
    jge .L_g_k_end
    
    movq %r8, %rax
    imulq %r11, %rax
    addq %rsi, %rax
    movsd (%r15,%rax,8), %xmm1
    
    movq %rsi, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq -24(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm2
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq -48(%rbp), %rbx
    movsd (%rbx,%rax,8), %xmm0
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    
    addq $1, %rsi
    jmp .L_g_k_loop
.L_g_k_end:
    addq $1, %r9
    jmp .L_g_j_loop
.L_g_j_end:
    addq $1, %r8
    jmp .L_g_i_loop
.L_g_i_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret
