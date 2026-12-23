.globl spmv
spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (after return address)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    
    # Get y pointer from stack
    movq 24(%rsp), %rbx
    
    # Initialize row counter
    xorq %r11, %r11
    
loop_rows:
    # Check if i >= nrows
    cmpq %rdi, %r11
    jge done
    
    # Get rowptr[i] and rowptr[i+1]
    movq (%rdx, %r11, 8), %r10
    movq 8(%rdx, %r11, 8), %rax
    
    # Initialize accumulator for y[i] to 0.0
    pxor %xmm0, %xmm0
    
    # Skip inner loop if row is empty
    cmpq %rax, %r10
    jge store_result
    
inner_loop:
    # Load column index j = col[k]
    movq (%rcx, %r10, 8), %r12
    
    # Load val[k] into xmm1
    movsd (%r8, %r10, 8), %xmm1
    
    # Load x[j] into xmm2
    movsd (%r9, %r12, 8), %xmm2
    
    # Multiply: xmm1 = val[k] * x[j]
    mulsd %xmm2, %xmm1
    
    # Add to accumulator: xmm0 += val[k] * x[j]
    addsd %xmm1, %xmm0
    
    # Increment k
    incq %r10
    
    # Check if k < rowptr[i+1]
    cmpq %rax, %r10
    jl inner_loop
    
store_result:
    # Store y[i] = accumulator
    movsd %xmm0, (%rbx, %r11, 8)
    
    # Increment i
    incq %r11
    jmp loop_rows
    
done:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    retq
