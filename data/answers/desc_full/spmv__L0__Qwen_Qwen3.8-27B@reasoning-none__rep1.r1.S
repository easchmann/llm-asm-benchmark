.text
.globl spmv
.type spmv, @function

spmv:
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rsp = y (stack argument, 7th argument)
    
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    
    movq %rdi, %rbx        # rbx = nrows
    movq %rdx, %r12        # r12 = rowptr
    movq %rcx, %r13        # r13 = col
    movq %r8, %r14         # r14 = val
    movq %r9, %r15         # r15 = x
    movq 40(%rsp), %r11    # r11 = y (offset by 5 saved regs * 8 bytes = 40)
    
    # Loop over rows
    xorq %rsi, %rsi        # i = 0
    
.sp_loop:
    cmpq %rbx, %rsi
    jge .sp_done
    
    # Load rowptr[i] and rowptr[i+1]
    movq (%r12, %rsi, 8), %rax    # rowptr[i]
    movq 8(%r12, %rsi, 8), %rcx   # rowptr[i+1]
    
    # Check if row is empty
    cmpq %rax, %rcx
    je .sp_empty_row
    
    # Initialize accumulator
    xorps %xmm2, %xmm2
    
    # rax = start index, rcx = end index
    movq %rax, %rdx        # k = start
    
.sp_inner:
    cmpq %rcx, %rdx
    jge .sp_end_inner
    
    # Load col[k]
    movq (%r13, %rdx, 8), %r8
    
    # Load val[k]
    movsd (%r14, %rdx, 8), %xmm0
    
    # Load x[col[k]]
    movsd (%r15, %r8, 8), %xmm1
    
    # Multiply
    mulsd %xmm1, %xmm0
    
    # Add to accumulator
    addsd %xmm0, %xmm2
    
    # Increment k
    addq $1, %rdx
    jmp .sp_inner
    
.sp_end_inner:
    # Store y[i] = xmm2
    movsd %xmm2, (%r11, %rsi, 8)
    
    # Increment i
    addq $1, %rsi
    jmp .sp_loop
    
.sp_empty_row:
    # y[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r11, %rsi, 8)
    
    # Increment i
    addq $1, %rsi
    jmp .sp_loop
    
.sp_done:
    # Restore callee-saved registers
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
    
.size spmv, .-spmv
