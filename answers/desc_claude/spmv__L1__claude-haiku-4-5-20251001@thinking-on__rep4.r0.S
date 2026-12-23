.globl spmv
spmv:
    push %r12
    push %r13
    push %r14
    
    # rdi: nrows
    # rdx: rowptr
    # rcx: col
    # r8: val
    # r9: x
    # [rsp+32]: y
    
    mov 32(%rsp), %r10
    xor %r11, %r11
    
.row_loop:
    cmp %rdi, %r11
    jge .done
    
    movq (%rdx,%r11,8), %r12
    movq 8(%rdx,%r11,8), %r13
    
    xorpd %xmm1, %xmm1
    
    cmp %r13, %r12
    jge .store_y
    
.nnz_loop:
    cmp %r13, %r12
    jge .store_y
    
    movq (%rcx,%r12,8), %r14
    movsd (%r8,%r12,8), %xmm2
    movsd (%r9,%r14,8), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %r12
    jmp .nnz_loop
    
.store_y:
    movsd %xmm1, (%r10,%r11,8)
    incq %r11
    jmp .row_loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    ret
