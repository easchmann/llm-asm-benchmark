.globl spmv

.text
spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr (array of long)
    # %rcx = col (array of long)
    # %r8 = val (array of double)
    # %r9 = x (array of double)
    # 8(%rsp) = y (array of double)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    
    # Load y pointer (at 8 + 2*8 = 24 bytes from rsp)
    mov 24(%rsp), %rax
    
    # If nrows <= 0, return
    test %rdi, %rdi
    jle .done
    
    # %r10 = current row index
    xor %r10, %r10
    
.row_loop:
    # Check if all rows processed
    cmp %rdi, %r10
    jge .done
    
    # %r11 = start of non-zero elements for row %r10
    mov (%rdx, %r10, 8), %r11
    
    # %r12 = end of non-zero elements for row %r10
    mov 8(%rdx, %r10, 8), %r12
    
    # Initialize accumulator for y[r10]
    xorpd %xmm0, %xmm0
    
    # Check if row is empty
    cmp %r12, %r11
    jge .store_result
    
.element_loop:
    # Check if all elements in row processed
    cmp %r12, %r11
    jge .store_result
    
    # %rbx = col[r11] (column index)
    mov (%rcx, %r11, 8), %rbx
    
    # %xmm1 = val[r11]
    movsd (%r8, %r11, 8), %xmm1
    
    # %xmm2 = x[col[r11]]
    movsd (%r9, %rbx, 8), %xmm2
    
    # %xmm1 = val[r11] * x[col[r11]]
    mulsd %xmm2, %xmm1
    
    # %xmm0 += %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next element
    inc %r11
    jmp .element_loop
    
.store_result:
    # y[r10] = xmm0
    movsd %xmm0, (%rax, %r10, 8)
    
    # Move to next row
    inc %r10
    jmp .row_loop
    
.done:
    # Restore callee-saved registers
    pop %r12
    pop %rbx
    ret
