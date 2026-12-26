.section .text
.globl spmv
spmv:
    movq 8(%rsp), %rax           # rax = y pointer
    xorq %r10, %r10              # i = 0
    
.loop_rows:
    cmpq %rdi, %r10              # if i >= nrows
    jge .done
    
    movq (%rdx, %r10, 8), %r11   # row_start = rowptr[i]
    movq 8(%rdx, %r10, 8), %r12  # row_end = rowptr[i+1]
    
    xorpd %xmm0, %xmm0           # sum = 0.0
    
    movq %r11, %r13              # j = row_start
    
.loop_nnz:
    cmpq %r12, %r13              # if j >= row_end
    jge .store_sum
    
    movq (%rcx, %r13, 8), %r14   # col_idx = col[j]
    movsd (%r8, %r13, 8), %xmm1  # val_j = val[j]
    mulsd (%r9, %r14, 8), %xmm1  # val_j *= x[col_idx]
    addsd %xmm1, %xmm0           # sum += val_j * x[col_idx]
    
    incq %r13
    jmp .loop_nnz
    
.store_sum:
    movsd %xmm0, (%rax, %r10, 8) # y[i] = sum
    incq %r10
    jmp .loop_rows
    
.done:
    ret
