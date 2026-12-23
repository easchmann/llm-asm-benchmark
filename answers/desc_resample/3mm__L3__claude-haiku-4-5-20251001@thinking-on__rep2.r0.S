.text
.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $40, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save dimension arguments to local variables
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # nm
    
    # Load array pointers from stack arguments
    mov 16(%rbp), %r10      # A
    mov 24(%rbp), %r11      # B
    mov 32(%rbp), %r12      # F
    mov 40(%rbp), %r13      # C
    mov 48(%rbp), %r14      # D
    mov 56(%rbp), %r15      # G
    
    # E is already in r9
    
    # Task 1: E = A * B (ni x nk) * (nk x nj) = (ni x nj)
    xor %rax, %rax
.L_i_ab:
    cmp %rax, -8(%rbp)
    jge .L_end_ab
    
    xor %rbx, %rbx
.L_j_ab:
    cmp %rbx, -16(%rbp)
    jge .L_next_i_ab
    
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.L_k_ab:
    cmp %rcx, -24(%rbp)
    jge .L_store_ab
    
    mov %rax, %rdx
    imul -24(%rbp), %rdx
    add %rcx, %rdx
    movsd (%r10, %rdx, 8), %xmm1
    
    mov %rcx, %rdx
    imul -16(%rbp), %rdx
    add %rbx, %rdx
    movsd (%r11, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_k_ab
    
.L_store_ab:
    mov %rax, %rdx
    imul -16(%rbp), %rdx
    add %rbx, %rdx
    movsd %xmm0, (%r9, %rdx, 8)
    
    inc %rbx
    jmp .L_j_ab
    
.L_next_i_ab:
    inc %rax
    jmp .L_i_ab

.L_end_ab:
    
    # Task 2: F = C * D (nj x nm) * (nm x nl) = (nj x nl)
    xor %rax, %rax
.L_i_cd:
    cmp %rax, -16(%rbp)
    jge .L_end_cd
    
    xor %rbx, %rbx
.L_j_cd:
    cmp %rbx, -32(%rbp)
    jge .L_next_i_cd
    
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.L_k_cd:
    cmp %rcx, -40(%rbp)
    jge .L_store_cd
    
    mov %rax, %rdx
    imul -40(%rbp), %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx, 8), %xmm1
    
    mov %rcx, %rdx
    imul -32(%rbp), %rdx
    add %rbx, %rdx
    movsd (%r14, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_k_cd
    
.L_store_cd:
    mov %rax, %rdx
    imul -32(%rbp), %rdx
    add %rbx, %rdx
    movsd %xmm0, (%r12, %rdx, 8)
    
    inc %rbx
    jmp .L_j_cd
    
.L_next_i_cd:
    inc %rax
    jmp .L_i_cd

.L_end_cd:
    
    # Task 3: G = E * F (ni x nj) * (nj x nl) = (ni x nl)
    xor %rax, %rax
.L_i_ef:
    cmp %rax, -8(%rbp)
    jge .L_end_ef
    
    xor %rbx, %rbx
.L_j_ef:
    cmp %rbx, -32(%rbp)
    jge .L_next_i_ef
    
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.L_k_ef:
    cmp %rcx, -16(%rbp)
    jge .L_store_ef
    
    mov %rax, %rdx
    imul -16(%rbp), %rdx
    add %rcx, %rdx
    movsd (%r9, %rdx, 8), %xmm1
    
    mov %rcx, %rdx
    imul -32(%rbp), %rdx
    add %rbx, %rdx
    movsd (%r12, %rdx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_k_ef
    
.L_store_ef:
    mov %rax, %rdx
    imul -32(%rbp), %rdx
    add %rbx, %rdx
    movsd %xmm0, (%r15, %rdx, 8)
    
    inc %rbx
    jmp .L_j_ef
    
.L_next_i_ef:
    inc %rax
    jmp .L_i_ef

.L_end_ef:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
