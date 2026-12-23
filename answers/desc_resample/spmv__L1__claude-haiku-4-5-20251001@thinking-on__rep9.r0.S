.text
.globl spmv

spmv:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    
    mov 16(%rbp), %r10      # r10 = y pointer from stack
    xor %r11, %r11          # r11 = row index i
    
row_loop:
    cmp %rdi, %r11          # if i >= nrows
    jge done                # exit
    
    mov (%rdx, %r11, 8), %r12       # r12 = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13      # r13 = rowptr[i+1]
    
    pxor %xmm0, %xmm0       # xmm0 = 0.0 (accumulator for y[i])
    mov %r12, %rax          # rax = k (nonzero index)
    
nonzero_loop:
    cmp %r13, %rax          # if k >= rowptr[i+1]
    jge next_row            # process next row
    
    mov (%rcx, %rax, 8), %r14       # r14 = col[k]
    movsd (%r8, %rax, 8), %xmm1     # xmm1 = val[k]
    movsd (%r9, %r14, 8), %xmm2     # xmm2 = x[col[k]]
    
    mulsd %xmm2, %xmm1      # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0      # xmm0 += val[k] * x[col[k]]
    
    inc %rax                # k++
    jmp nonzero_loop
    
next_row:
    movsd %xmm0, (%r10, %r11, 8)    # y[i] = xmm0
    inc %r11                # i++
    jmp row_loop
    
done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
