.globl cholesky

cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    
    cmp $1, %r12
    jl .L_return_0
    
    xor %r14, %r14
    
.L_j_loop:
    cmp %r14, %r12
    jge .L_return_0
    
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    xor %r15, %r15
    
.L_k_loop_1:
    cmp %r15, %r14
    jge .L_k_loop_1_end
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    inc %r15
    jmp .L_k_loop_1
    
.L_k_loop_1_end:
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .L_d_positive
    
    mov %r14, %rax
    add $1, %rax
    jmp .L_return
    
.L_d_positive:
    sqrtsd %xmm0, %xmm0
    
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    movsd %xmm0, %xmm14
    
    mov %r14, %rbx
    add $1, %rbx
    
.L_i_loop:
    cmp %rbx, %r12
    jle .L_i_loop_end
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    xor %r15, %r15
    
.L_k_loop_2:
    cmp %r15, %r14
    jge .L_k_loop_2_end
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    inc %r15
    jmp .L_k_loop_2
    
.L_k_loop_2_end:
    divsd %xmm14, %xmm2
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm2, (%r13, %rax, 8)
    
    inc %rbx
    jmp .L_i_loop
    
.L_i_loop_end:
    inc %r14
    jmp .L_j_loop
    
.L_return_0:
    xor %rax, %rax
    
.L_return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    ret
