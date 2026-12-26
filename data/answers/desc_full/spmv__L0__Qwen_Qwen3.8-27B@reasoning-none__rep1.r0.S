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
    # %rsp+8 = y (stack argument, 6th integer/pointer arg)
    
    # Load y pointer from stack
    movq (%rsp), %r11
    
    # %rdi = nrows
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r11 = y
    
    movq %rdi, %rbx        # rbx = nrows
    movq %rdx, %r12        # r12 = rowptr
    movq %rcx, %r13        # r13 = col
    movq %r8, %r14         # r14 = val
    movq %r9, %r15         # r15 = x
    # r11 = y
    
    # Loop over rows
    xorq %rsi, %rsi        # i = 0
    
.sp_loop:
    cmpq %rbx, %rsi
    jge .sp_done
    
    # Load rowptr[i] and rowptr[i+1]
    movq (%r12, %rsi, 8), %rax    # rowptr[i]
    movq 8(%r12, %rsi, 8), %rcx   # rowptr[i+1]
    
    # If rowptr[i] == rowptr[i+1], y[i] = 0
    cmpq %rax, %rcx
    je .sp_empty_row
    
    # rax = start index, rcx = end index
    # We'll iterate k from rax to rcx-1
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
    ret
    
.size spmv, .-spmv
