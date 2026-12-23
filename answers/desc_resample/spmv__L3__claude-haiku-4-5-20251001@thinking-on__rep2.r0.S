.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq 32(%rsp), %r10
    xorq %r11, %r11
    
.L_loop_rows:
    cmpq %rdi, %r11
    jge .L_end
    
    movq (%rdx,%r11,8), %r12
    movq 8(%rdx,%r11,8), %r13
    
    xorpd %xmm0, %xmm0
    cmpq %r13, %r12
    jge .L_store_result
    
.L_loop_nnz:
    cmpq %r13, %r12
    jge .L_store_result
    
    movq (%rcx,%r12,8), %rbx
    movsd (%r8,%r12,8), %xmm1
    mulsd (%r9,%rbx,8), %xmm1
    addsd %xmm1, %xmm0
    
    incq %r12
    jmp .L_loop_nnz
    
.L_store_result:
    movsd %xmm0, (%r10,%r11,8)
    incq %r11
    jmp .L_loop_rows
    
.L_end:
    popq %r13
    popq %r12
    popq %rbx
    ret
