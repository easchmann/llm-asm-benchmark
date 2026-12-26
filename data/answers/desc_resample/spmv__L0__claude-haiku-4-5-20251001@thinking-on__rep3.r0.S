.text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V x86-64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (after call, before push)
    
    push rbx
    
    # r10 = y pointer
    mov r10, [rsp + 16]
    
    # rax = i (row counter)
    xor rax, rax
    
.L_row_loop:
    # if i >= nrows, done
    cmp rax, rdi
    jge .L_done
    
    # Get row boundaries from CSR structure
    mov r11, [rdx + rax*8]       # r11 = rowptr[i]
    mov r12, [rdx + rax*8 + 8]   # r12 = rowptr[i+1]
    
    # Initialize accumulator for dot product: s = 0.0
    xorpd xmm0, xmm0
    
    # rbx = k (index counter for nonzeros in row i)
    mov rbx, r11
    
.L_col_loop:
    # if k >= rowptr[i+1], done with this row
    cmp rbx, r12
    jge .L_col_loop_end
    
    # r11 = col[k] (column index)
    mov r11, [rcx + rbx*8]
    
    # xmm1 = val[k]
    movsd xmm1, [r8 + rbx*8]
    
    # xmm2 = x[col[k]]
    movsd xmm2, [r9 + r11*8]
    
    # xmm1 *= xmm2 (val[k] * x[col[k]])
    mulsd xmm1, xmm2
    
    # xmm0 += xmm1 (accumulate)
    addsd xmm0, xmm1
    
    # k++
    inc rbx
    jmp .L_col_loop
    
.L_col_loop_end:
    # y[i] = s (store accumulated dot product)
    movsd [r10 + rax*8], xmm0
    
    # i++
    inc rax
    jmp .L_row_loop
    
.L_done:
    pop rbx
    ret
