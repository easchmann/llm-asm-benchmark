.text
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument registers (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col
    # r8  = val, r9 = x
    # Stack: 6 pushes (48 bytes) + return address (8 bytes) = 56 bytes offset to 6th arg (y)
    
    movq %rdi, %r12          # r12 = nrows (loop counter)
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq 56(%rsp), %r11      # r11 = y (6th argument, corrected offset)
    movq %r9, %r10           # r10 = x

    testq %r12, %r12
    jle .L_done              # Handle nrows <= 0 (though spec says >= 1)

    xorq %rbp, %rbp          # rbp = i (row index), callee-saved, preserved across calls

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r13,%rbp,8), %rax     # rax = rowptr[i] (start index)
    movq 8(%r13,%rbp,8), %rdx    # rdx = rowptr[i+1] (end index)
    
    cmpq %rax, %rdx
    je .L_empty_row             # If start == end, row is empty

    xorpd %xmm0, %xmm0          # xmm0 = sum = 0.0
    movq %rax, %rbx             # rbx = k (inner loop index)

.L_inner_loop:
    # Load col[k] and val[k]
    movq (%r14,%rbx,8), %rax     # rax = col[k] (column index)
    movsd (%r15,%rbx,8), %xmm1   # xmm1 = val[k]
    
    # Load x[col[k]] and multiply
    mulsd (%r10,%rax,8), %xmm1   # xmm1 = val[k] * x[col[k]]
    
    # Accumulate
    addsd %xmm1, %xmm0           # sum += ...
    
    incq %rbx                    # k++
    cmpq %rdx, %rbx
    jne .L_inner_loop

.L_store_result:
    movsd %xmm0, (%r11,%rbp,8)   # y[i] = sum

.L_empty_row:
    incq %rbp                    # i++
    cmpq %r12, %rbp
    jne .L_outer_loop

.L_done:
    # Epilogue: restore registers in reverse order
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
