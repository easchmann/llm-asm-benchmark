.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Arguments (after 3 pushes, y is at rsp+32):
    # rdi = nrows
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # rsp+32 = y
    
    movq 32(%rsp), %rax      # rax = y pointer
    testq %rdi, %rdi
    jz .L_return
    xorq %r10, %r10          # r10 = row index i
    
.L_row_loop:
    cmpq %rdi, %r10
    jge .L_return
    
    xorpd %xmm0, %xmm0       # xmm0 = accumulator for y[i]
    
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx, %r10, 8), %r12      # r12 = rowptr[i]
    movq 8(%rdx, %r10, 8), %r13     # r13 = rowptr[i+1]
    
    # Check if row is empty
    cmpq %r13, %r12
    jge .L_store_result
    
.L_col_loop:
    # Check if done with row
    cmpq %r13, %r12
    jge .L_store_result
    
    # Load col[j]
    movq (%rcx, %r12, 8), %r14      # r14 = col[j]
    
    # Load val[j] and x[col[j]]
    movsd (%r8, %r12, 8), %xmm1     # xmm1 = val[j]
    movsd (%r9, %r14, 8), %xmm2     # xmm2 = x[col[j]]
    
    # Accumulate: xmm0 += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r12
    jmp .L_col_loop
    
.L_store_result:
    # Store y[i] = accumulator
    movsd %xmm0, (%rax, %r10, 8)
    
    incq %r10
    jmp .L_row_loop
    
.L_return:
    # Restore saved registers
    popq %r14
    popq %r13
    popq %r12
    ret
