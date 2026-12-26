.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8, 32(%rsp)
    mov %r9, 40(%rsp)
    mov 16(%rbp), %rax
    mov %rax, 48(%rsp)
    
    mov 0(%rsp), %rax
    imul 8(%rsp), %rax
    imul 16(%rsp), %rax
    mov %rax, 56(%rsp)
    
    mov 48(%rsp), %rbx
    mov %rax, %r12
    mov %rbx, %r13
    lea (%rbx,%rax,8), %r14
    lea (%r14,%rax,8), %r15
    
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    mov 16(%rsp), %rdx
    mov 40(%rsp), %rcx
    mov %r15, %r8
    push %r12
    push %r13
    push %r14
    push %r15
    call apply_impl
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
    xor %rax, %rax
    mov %r12, %rcx
.init_loop:
    cmp %rcx, %rax
    jge .init_done
    mov 32(%rsp), %rsi
    movsd (%rsi,%rax,8), %xmm0
    movsd (%r15,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    movsd %xmm0, (%r14,%rax,8)
    inc %rax
    jmp .init_loop
.init_done:
    
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r13, %rdx
    push %r12
    push %r13
    push %r14
    push %r15
    call dot_impl
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    movsd %xmm0, 64(%rsp)
    
    xor %r8, %r8
.iter_loop:
    cmp 24(%rsp), %r8
    jge .iter_done
    
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    mov 16(%rsp), %rdx
    mov %r14, %rcx
    mov %r15, %r9
    push %r8
    push %r12
    push %r13
    push %r14
    push %r15
    mov %r9, %r8
    call apply_impl
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r8
    
    mov %r12, %rdi
    mov %r14, %rsi
    mov %r15, %rdx
    push %r8
    push %r12
    push %r13
    push %r14
    push %r15
    call dot_impl
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r8
    movsd %xmm0, %xmm1
    movsd 64(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)
    
    xor %rax, %rax
.update_loop:
    cmp %r12, %rax
    jge .update_done
    movsd 72(%rsp), %xmm0
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    mov 40(%rsp), %rsi
    movsd (%rsi,%rax,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rsi,%rax,8)
    
    movsd 72(%rsp), %xmm0
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r13,%rax,8), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%rax,8)
    inc %rax
    jmp .update_loop
.update_done:
    
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r13, %rdx
    push %r8
    push %r12
    push %r13
    push %r14
    push %r15
    call dot_impl
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r8
    movsd %xmm0, 80(%rsp)
    
    movsd 64(%rsp), %xmm1
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)
    divsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)
    
    xor %rax, %rax
.beta_loop:
    cmp %r12, %rax
    jge .beta_done
    movsd 88(%rsp), %xmm0
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r13,%rax,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r14,%rax,8)
    inc %rax
    jmp .beta_loop
.beta_done:
    
    inc %r8
    jmp .iter_loop
.iter_done:
    
    movsd 64(%rsp), %xmm0
    
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

apply_impl:
    push %rbx
    push %r9
    push %r10
    push %r11
    sub $24, %rsp
    
    mov %rdi, %r9
    mov %rsi, %r10
    mov %rdx, %r11
    mov %rcx, %rbx
    
    xor %rax, %rax
.apply_i_loop:
    cmp %r9, %rax
    jge .apply_i_done
    
    xor %rcx, %rcx
.apply_j_loop:
    cmp %r10, %rcx
    jge .apply_j_done
    
    xor %rdx, %rdx
.apply_k_loop:
    cmp %r11, %rdx
    jge .apply_k_done
    
    mov %rax, %r12
    imul %r10, %r12
    add %rcx, %r12
    imul %r11, %r12
    add %rdx, %r12
    
    movsd (%rbx,%r12,8), %xmm0
    mulsd six_double(%rip), %xmm0
    
    test %rax, %rax
    jz .apply_skip_i_minus
    mov %r10, %r13
    imul %r11, %r13
    mov %r12, %r14
    sub %r13, %r14
    movsd (%rbx,%r14,8), %xmm1
    subsd %xmm1, %xmm0
.apply_skip_i_minus:
    
    mov %rax, %r13
    inc %r13
    cmp %r9, %r13
    jge .apply_skip_i_plus
    mov %r10, %r13
    imul %r11, %r13
    mov %r12, %r14
    add %r13, %r14
    movsd (%rbx,%r14,8), %xmm1
    subsd %xmm1, %xmm0
.apply_skip_i_plus:
    
    test %rcx, %rcx
    jz .apply_skip_j_minus
    mov %r12, %r13
    sub %r11, %r13
    movsd (%rbx,%r13,8), %xmm1
    subsd %xmm1, %xmm0
.apply_skip_j_minus:
    
    mov %rcx, %r13
    inc %r13
    cmp %r10, %r13
    jge .apply_skip_j_plus
    mov %r12, %r13
    add %r11, %r13
    movsd (%rbx,%r13,8), %xmm1
    subsd %xmm1, %xmm0
.apply_skip_j_plus:
    
    test %rdx, %rdx
    jz .apply_skip_k_minus
    mov %r12, %r13
    dec %r13
    movsd (%rbx,%r13,8), %xmm1
    subsd %xmm1, %xmm0
.apply_skip_k_minus:
    
    mov %rdx, %r13
    inc %r13
    cmp %r11, %r13
    jge .apply_skip_k_plus
    mov %r12, %r13
    inc %r13
    movsd (%rbx,%r13,8), %xmm1
    subsd %xmm1, %xmm0
.apply_skip_k_plus:
    
    movsd %xmm0, (%r8,%r12,8)
    
    inc %rdx
    jmp .apply_k_loop
.apply_k_done:
    inc %rcx
    jmp .apply_j_loop
.apply_j_done:
    inc %rax
    jmp .apply_i_loop
.apply_i_done:
    
    add $24, %rsp
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    ret

dot_impl:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.dot_loop:
    cmp %rdi, %rax
    jge .dot_done
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_loop
.dot_done:
    ret

.section .rodata
six_double:
    .double 6.0
