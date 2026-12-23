.globl spmv
spmv:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 16(%rbp), %r10      # r10 = y pointer
    xor %r11, %r11          # r11 = i (row counter)
    
.row_loop:
    cmp %rdi, %r11
    jge .done
    
    mov (%rdx, %r11, 8), %r12   # r12 = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13  # r13 = rowptr[i+1]
    
    xorpd %xmm0, %xmm0     # sum = 0.0
    
    cmp %r12, %r13
    jle .store_result
    
    mov %r12, %r14          # r14 = k
    
.nnz_loop:
    cmp %r13, %r14
    jge .store_result
    
    mov (%rcx, %r14, 8), %r15   # r15 = col[k]
    movsd (%r9, %r15, 8), %xmm1 # xmm1 = x[col[k]]
    mulsd (%r8, %r14, 8), %xmm1 # xmm1 *= val[k]
    addsd %xmm1, %xmm0      # sum += xmm1
    
    inc %r14
    jmp .nnz_loop
    
.store_result:
    movsd %xmm0, (%r10, %r11, 8)
    
    inc %r11
    jmp .row_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    mov %rbp, %rsp
    pop %rbp
    ret
