.globl cholesky
cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    xor %r14, %r14
    
row_loop:
    cmp %r12, %r14
    jge done_success
    
    xor %r15, %r15
    
col_loop:
    cmp %r14, %r15
    jg next_row
    
    xorpd %xmm0, %xmm0
    xor %rbx, %rbx
    
sum_loop:
    cmp %r15, %rbx
    jge sum_done
    
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    
    mov %r15, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp sum_loop
    
sum_done:
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    
    cmp %r15, %r14
    je diagonal
    
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    
    mov %r15, %rcx
    imul %r12, %rcx
    add %r15, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    divsd %xmm2, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r15
    jmp col_loop
    
diagonal:
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe not_positive
    
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    
    inc %r15
    jmp col_loop
    
not_positive:
    mov %r14, %rax
    inc %rax
    jmp cleanup
    
next_row:
    inc %r14
    jmp row_loop
    
done_success:
    xor %rax, %rax
    
cleanup:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
