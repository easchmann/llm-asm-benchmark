.globl spmv
.text
.align 16
spmv:
    push %r12
    
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x, 16(%rsp) = y
    
    mov 16(%rsp), %r10        # r10 = y
    xor %r11, %r11            # i = 0
    
.L_row_loop:
    cmp %rdi, %r11
    jge .L_row_loop_end
    
    mov (%rdx, %r11, 8), %rax    # rax = rowptr[i]
    mov 8(%rdx, %r11, 8), %rsi   # rsi = rowptr[i+1]
    
    xorpd %xmm0, %xmm0
    
.L_nnz_loop:
    cmp %rsi, %rax
    jge .L_nnz_loop_end
    
    mov (%rcx, %rax, 8), %r12    # r12 = col[k]
    movsd (%r8, %rax, 8), %xmm1  # xmm1 = val[k]
    movsd (%r9, %r12, 8), %xmm2  # xmm2 = x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .L_nnz_loop
    
.L_nnz_loop_end:
    movsd %xmm0, (%r10, %r11, 8)
    
    inc %r11
    jmp .L_row_loop
    
.L_row_loop_end:
    pop %r12
    ret
