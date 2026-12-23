.text
.globl spmv

spmv:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    movq 24(%rsp), %rax          # rax = y (7th argument on stack, adjusted for 2 pushes)
    xorq %r10, %r10              # r10 = 0 (row index i)
    
.row_loop:
    cmpq %rdi, %r10              # if i >= nrows
    jge .done
    
    movq (%rdx, %r10, 8), %r11   # r11 = rowptr[i] (row start index)
    movq 8(%rdx, %r10, 8), %r12  # r12 = rowptr[i+1] (row end index)
    
    xorpd %xmm0, %xmm0           # xmm0 = 0.0 (accumulator for y[i])
    
.elem_loop:
    cmpq %r12, %r11              # if j >= rowptr[i+1]
    jge .store_result
    
    movq (%rcx, %r11, 8), %r13   # r13 = col[j] (column index)
    movsd (%r8, %r11, 8), %xmm1  # xmm1 = val[j] (matrix value)
    movsd (%r9, %r13, 8), %xmm2  # xmm2 = x[col[j]] (vector element)
    
    mulsd %xmm2, %xmm1           # xmm1 = val[j] * x[col[j]]
    addsd %xmm1, %xmm0           # xmm0 += val[j] * x[col[j]]
    
    incq %r11                    # j++ (next non-zero in row)
    jmp .elem_loop
    
.store_result:
    movsd %xmm0, (%rax, %r10, 8) # y[i] = accumulator
    incq %r10                    # i++ (next row)
    jmp .row_loop
    
.done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
