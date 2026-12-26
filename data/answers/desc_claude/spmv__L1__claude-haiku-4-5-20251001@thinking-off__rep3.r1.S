.globl spmv
.text
.align 16
spmv:
    push %rbp
    mov %rsp, %rbp
    
    mov 16(%rbp), %r10        # r10 = y
    xor %r11, %r11            # i = 0
    
.L_row_loop:
    cmp %rdi, %r11
    jge .L_row_loop_end
    
    mov (%rdx, %r11, 8), %r12
    mov 8(%rdx, %r11, 8), %r13
    
    xorpd %xmm0, %xmm0
    mov %r12, %r14
    
.L_nnz_loop:
    cmp %r13, %r14
    jge .L_nnz_loop_end
    
    mov (%rcx, %r14, 8), %rax
    movsd (%r8, %r14, 8), %xmm1
    movsd (%r9, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r14
    jmp .L_nnz_loop
    
.L_nnz_loop_end:
    movsd %xmm0, (%r10, %r11, 8)
    
    inc %r11
    jmp .L_row_loop
    
.L_row_loop_end:
    pop %rbp
    ret
