.globl spmv
.align 16
spmv:
    mov 8(%rsp), %r10
    test %rdi, %rdi
    jle .L_end
    xor %rax, %rax
    
.L_row_loop:
    cmp %rax, %rdi
    jge .L_end
    
    mov (%rdx, %rax, 8), %r11
    mov 8(%rdx, %rax, 8), %r12
    xorpd %xmm0, %xmm0
    
    cmp %r11, %r12
    je .L_next_row
    
    mov %r11, %r13
    
.L_nnz_loop:
    cmp %r13, %r12
    jge .L_next_row
    
    mov (%rcx, %r13, 8), %r14
    movsd (%r8, %r13, 8), %xmm1
    movsd (%r9, %r14, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp .L_nnz_loop
    
.L_next_row:
    movsd %xmm0, (%r10, %rax, 8)
    inc %rax
    jmp .L_row_loop
    
.L_end:
    ret
