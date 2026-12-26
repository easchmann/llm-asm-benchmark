.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $48, %rsp
    
    # Load array pointers from arguments
    movq 16(%rbp), %rax   # A
    movq 24(%rbp), %r10   # B
    movq 32(%rbp), %r11   # F
    movq 40(%rbp), %r12   # C
    movq 48(%rbp), %r13   # D
    movq 56(%rbp), %r14   # G
    
    # Store pointers in local space
    movq %rax, (%rsp)        # A
    movq %r10, 8(%rsp)       # B
    movq %r11, 16(%rsp)      # F
    movq %r12, 24(%rsp)      # C
    movq %r13, 32(%rsp)      # D
    movq %r14, 40(%rsp)      # G
    
    # ============ FIRST: E = A * B ============
    xorq %r15, %r15          # i = 0
.L_e_i_loop:
    cmpq %rdi, %r15
    jge .L_e_done
    
    xorq %rbx, %rbx          # j = 0
.L_e_j_loop:
    cmpq %rsi, %rbx
    jge .L_e_i_next
    
    xorpd %xmm0, %xmm0       # sum = 0
    xorq %r14, %r14          # k = 0
    
.L_e_k_loop:
    cmpq %rdx, %r14
    jge .L_e_k_done
    
    # Load A[i][k]
    movq %r15, %r12
    imulq %rdx, %r12
    addq %r14, %r12
    movq (%rsp), %rax
    movsd (%rax, %r12, 8), %xmm1
    
    # Load B[k][j]
    movq %r14, %r13
    imulq %rsi, %r13
    addq %rbx, %r13
    movq 8(%rsp), %r10
    movsd (%r10, %r13, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .L_e_k_loop
    
.L_e_k_done:
    # Store E[i][j]
    movq %r15, %r12
    imulq %rsi, %r12
    addq %rbx, %r12
    movsd %xmm0, (%r9, %r12, 8)
    
    incq %rbx
    jmp .L_e_j_loop
    
.L_e_i_next:
    incq %r15
    jmp .L_e_i_loop
    
.L_e_done:
    # ============ SECOND: F = C * D ============
    xorq %r15, %r15          # i = 0
.L_f_i_loop:
    cmpq %rsi, %r15
    jge .L_f_done
    
    xorq %rbx, %rbx          # j = 0
.L_f_j_loop:
    cmpq %rcx, %rbx
    jge .L_f_i_next
    
    xorpd %xmm0, %xmm0       # sum = 0
    xorq %r14, %r14          # k = 0
    
.L_f_k_loop:
    cmpq %r8, %r14
    jge .L_f_k_done
    
    # Load C[i][k]
    movq %r15, %r12
    imulq %r8, %r12
    addq %r14, %r12
    movq 24(%rsp), %r13
    movsd (%r13, %r12, 8), %xmm1
    
    # Load D[k][j]
    movq %r14, %r12
    imulq %rcx, %r12
    addq %rbx, %r12
    movq 32(%rsp), %r13
    movsd (%r13, %r12, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .L_f_k_loop
    
.L_f_k_done:
    # Store F[i][j]
    movq %r15, %r12
    imulq %rcx, %r12
    addq %rbx, %r12
    movq 16(%rsp), %r13
    movsd %xmm0, (%r13, %r12, 8)
    
    incq %rbx
    jmp .L_f_j_loop
    
.L_f_i_next:
    incq %r15
    jmp .L_f_i_loop
    
.L_f_done:
    # ============ THIRD: G = E * F ============
    xorq %r15, %r15          # i = 0
.L_g_i_loop:
    cmpq %rdi, %r15
    jge .L_g_done
    
    xorq %rbx, %rbx          # j = 0
.L_g_j_loop:
    cmpq %rcx, %rbx
    jge .L_g_i_next
    
    xorpd %xmm0, %xmm0       # sum = 0
    xorq %r14, %r14          # k = 0
    
.L_g_k_loop:
    cmpq %rsi, %r14
    jge .L_g_k_done
    
    # Load E[i][k]
    movq %r15, %r12
    imulq %rsi, %r12
    addq %r14, %r12
    movsd (%r9, %r12, 8), %xmm1
    
    # Load F[k][j]
    movq %r14, %r12
    imulq %rcx, %r12
    addq %rbx, %r12
    movq 16(%rsp), %r13
    movsd (%r13, %r12, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r14
    jmp .L_g_k_loop
    
.L_g_k_done:
    # Store G[i][j]
    movq %r15, %r12
    imulq %rcx, %r12
    addq %rbx, %r12
    movq 40(%rsp), %r13
    movsd %xmm0, (%r13, %r12, 8)
    
    incq %rbx
    jmp .L_g_j_loop
    
.L_g_i_next:
    incq %r15
    jmp .L_g_i_loop
    
.L_g_done:
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
