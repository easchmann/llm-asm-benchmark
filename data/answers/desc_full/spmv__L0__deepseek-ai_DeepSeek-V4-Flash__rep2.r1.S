    .text
    .globl spmv
    .type spmv, @function

# Function: spmv
# Input:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y (after return address)

spmv:
    pushq %rbp
    movq  %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load y pointer from stack (after 5 pushes + rbp)
    movq  8(%rbp), %r10        # y
    
    # Initialize outer loop counter
    xorq  %r11, %r11           # i = 0
    
.Louter:
    cmpq  %rdi, %r11           # i < nrows
    jge   .Ldone
    
    # Initialize sum to 0.0 using SSE
    xorpd %xmm0, %xmm0        # sum = 0.0
    
    # Get row bounds
    movq  (%rdx,%r11,8), %r12 # k = rowptr[i]
    movq  8(%rdx,%r11,8), %r13 # k_end = rowptr[i+1]
    
    # Check if row is empty
    cmpq  %r13, %r12
    jge   .Lstore_row
    
    # Inner loop - process scalar for simplicity and correctness
.Linner:
    # Load col[k]
    movq  (%rcx,%r12,8), %r14 # column index
    
    # Load val[k]
    movsd (%r8,%r12,8), %xmm1 # val[k]
    
    # Load x[col[k]]
    movsd (%r9,%r14,8), %xmm2 # x[col[k]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1        # val[k] * x[col[k]]
    addsd %xmm1, %xmm0        # sum += val[k] * x[col[k]]
    
    # Increment k
    incq  %r12
    cmpq  %r13, %r12
    jl    .Linner
    
.Lstore_row:
    # Store result to y[i]
    movsd %xmm0, (%r10,%r11,8)
    
    # Increment i
    incq  %r11
    jmp   .Louter
    
.Ldone:
    # Restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    
    .size spmv, .-spmv
