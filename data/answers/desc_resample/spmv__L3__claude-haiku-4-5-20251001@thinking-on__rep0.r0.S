.globl spmv
.align 16
spmv:
    # Arguments (System V x86-64 calling convention):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr (pointer to long array of size nrows+1)
    # rcx = col (pointer to long array of column indices)
    # r8 = val (pointer to double array of values)
    # r9 = x (pointer to double array, input vector of size ncols)
    # [rsp+8] = y (pointer to double array, output vector of size nrows)
    
    # Get y pointer from stack before modifying rsp
    mov r10, [rsp+8]
    
    # Save callee-saved register rbx
    push rbx
    
    # r11 = current row index (outer loop counter)
    xor r11, r11
    
row_loop:
    # Check if all rows processed
    cmp r11, rdi
    jge done
    
    # Get row boundaries from rowptr
    mov r12, [rdx + r11*8]        # r12 = rowptr[r11] (start of non-zeros)
    mov r13, [rdx + r11*8 + 8]    # r13 = rowptr[r11+1] (end of non-zeros)
    
    # Initialize accumulator for this row to 0.0
    xorpd xmm0, xmm0
    
    # rbx = inner loop counter through non-zeros in this row
    mov rbx, r12
    
nnz_loop:
    # Check if all non-zeros in this row processed
    cmp rbx, r13
    jge store_row
    
    # Get column index: rax = col[rbx]
    mov rax, [rcx + rbx*8]
    
    # Load value: xmm1 = val[rbx]
    movsd xmm1, [r8 + rbx*8]
    
    # Load x element: xmm2 = x[col[rbx]]
    movsd xmm2, [r9 + rax*8]
    
    # Multiply: xmm1 = val[rbx] * x[col[rbx]]
    mulsd xmm1, xmm2
    
    # Accumulate: xmm0 += xmm1
    addsd xmm0, xmm1
    
    # Next non-zero in this row
    inc rbx
    jmp nnz_loop
    
store_row:
    # Store accumulated result: y[r11] = xmm0
    movsd [r10 + r11*8], xmm0
    
    # Next row
    inc r11
    jmp row_loop
    
done:
    # Restore callee-saved register
    pop rbx
    ret
