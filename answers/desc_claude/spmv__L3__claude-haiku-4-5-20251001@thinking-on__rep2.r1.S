.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (passed on stack, after return address)
    
    movq 8(%rsp), %r10       # r10 = y pointer
    testq %rdi, %rdi         # if nrows == 0, jump to return
    jz .L_return
    xorq %r11, %r11          # r11 = row index i (initialize to 0)
    
.L_row_loop:
    cmpq %rdi, %r11          # if i >= nrows, return
    jge .L_return
    
    xorpd %xmm0, %xmm0       # xmm0 = 0.0 (accumulator for y[i])
    
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx, %r11, 8), %r12   # r12 = rowptr[i]
    movq 8(%rdx, %r11, 8), %r13  # r13 = rowptr[i+1]
    
    # Check if row is empty (rowptr[i] >= rowptr[i+1])
    cmpq %r13, %r12
    jge .L_store_result
    
.L_col_loop:
    # Loop over nonzeros in row i
    cmpq %r13, %r12          # if current position >= rowptr[i+1], done with row
    jge .L_store_result
    
    # Load col[j] where j = r12
    movq (%rcx, %r12, 8), %r14   # r14 = col[j]
    
    # Load val[j]
    movsd (%r8, %r12, 8), %xmm1  # xmm1 = val[j]
    
    # Load x[col[j]]
    movsd (%r9, %r14, 8), %xmm2  # xmm2 = x[col[j]]
    
    # Multiply: val[j] * x[col[j]]
    mulsd %xmm2, %xmm1           # xmm1 *= xmm2
    
    # Accumulate: y[i] += val[j] * x[col[j]]
    addsd %xmm1, %xmm0           # xmm0 += xmm1
    
    incq %r12                    # j++
    jmp .L_col_loop
    
.L_store_result:
    # Store y[i] = xmm0
    movsd %xmm0, (%r10, %r11, 8) # y[i] = xmm0
    
    # Move to next row
    incq %r11                    # i++
    jmp .L_row_loop
    
.L_return:
    ret
