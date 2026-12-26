.globl spmv
.text
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi: nrows
    # rsi: ncols
    # rdx: rowptr
    # rcx: col
    # r8:  val
    # r9:  x
    # rsp+8: y (passed on stack)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq 16(%rbp), %r10         # r10 = y (from stack)
    xorq %r11, %r11             # r11 = row counter (i = 0)
    
    # Check if nrows < 1 (shouldn't happen per spec, but safe)
    cmpq $0, %rdi
    jle .done
    
.row_loop:
    # Process row r11
    cmpq %rdi, %r11
    jge .done
    
    # Get start and end indices for this row
    movq (%rdx, %r11, 8), %r12  # r12 = rowptr[i]
    movq 8(%rdx, %r11, 8), %r13 # r13 = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0          # xmm0 = 0.0
    
    # Check if row is empty
    cmpq %r12, %r13
    jle .store_result
    
    # Process elements in the row
    # r12 is the current index (k)
    # r13 is the end index
.element_loop:
    cmpq %r13, %r12
    jge .store_result
    
    # Load col[k]
    movq (%rcx, %r12, 8), %r14  # r14 = col[k]
    
    # Load val[k]
    movsd (%r8, %r12, 8), %xmm1 # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd (%r9, %r14, 8), %xmm2 # xmm2 = x[col[k]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1          # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0          # xmm0 += val[k] * x[col[k]]
    
    incq %r12
    jmp .element_loop
    
.store_result:
    # Store y[i] = sum
    movsd %xmm0, (%r10, %r11, 8)
    
    incq %r11
    jmp .row_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
