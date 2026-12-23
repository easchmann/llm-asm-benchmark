	.text
	.globl spmv
	.type spmv, @function

spmv:
    # Parameters (System V x86-64):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y
    
    # Save callee-saved registers
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12   # nrows
    movq %rdx, %r13   # rowptr
    movq %rcx, %r14   # col
    movq %r8, %r15    # val
    movq %r9, %r11    # x
    movq %r10, %r10   # y (base pointer)
    
    movq $0, %rax     # i = 0
.row_loop:
    cmpq %rax, %r12
    jge .end_loop
    
    # rbx = &rowptr[i]
    leaq (%r13, %rax, 8), %rbx
    movq (%rbx), %rcx       # rcx = rowptr[i]
    movq 8(%rbx), %rdi      # rdi = rowptr[i+1]
    
    # xmm0 = 0.0 (accumulator for sum)
    xorpd %xmm0, %xmm0
    
    movq %rcx, %r11k        # Can't use %r11 as it holds x. Use another register.
    # Let me use %rsi for k? No, %rsi might be needed. Let me use %r8 for k.
    
    movq %rcx, %r8          # r8 = k
.inner_loop:
    cmpq %r8, %rdi
    jge .inner_done
    
    # col[k]
    movq (%r14, %r8, 8), %rsi   # rsi = col[k]
    
    # val[k]
    movsd (%r15, %r8, 8), %xmm1
    
    # x[col[k]]
    movsd (%r11, %rsi, 8), %xmm2
    
    # s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r8
    jmp .inner_loop
.inner_done:
    
    # y[i] = s
    movsd %xmm0, (%r10, %rax, 8)
    
    incq %rax
    jmp .row_loop
.end_loop:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size spmv, .-spmv
