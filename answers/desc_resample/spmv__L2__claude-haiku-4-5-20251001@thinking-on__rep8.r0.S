.globl spmv
spmv:
    # Arguments (System V calling convention):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # 8(%rsp) = y
    
    xor %rax, %rax              # rax = i (row counter)
    mov 8(%rsp), %r10           # r10 = y pointer
    
loop_rows:
    cmp %rdi, %rax              # if i >= nrows, done
    jge done
    
    mov (%rdx,%rax,8), %r11     # r11 = rowptr[i]
    mov 8(%rdx,%rax,8), %r12    # r12 = rowptr[i+1]
    
    pxor %xmm0, %xmm0           # xmm0 = 0.0 (accumulator for y[i])
    
loop_nnz:
    cmp %r12, %r11              # if j >= rowptr[i+1], store result
    jge store_result
    
    mov (%rcx,%r11,8), %r13     # r13 = col[j]
    movsd (%r8,%r11,8), %xmm1   # xmm1 = val[j]
    mulsd (%r9,%r13,8), %xmm1   # xmm1 *= x[col[j]]
    addsd %xmm1, %xmm0          # xmm0 += val[j] * x[col[j]]
    
    inc %r11                    # j++
    jmp loop_nnz
    
store_result:
    movsd %xmm0, (%r10,%rax,8)  # y[i] = accumulator
    
    inc %rax                    # i++
    jmp loop_rows
    
done:
    ret
