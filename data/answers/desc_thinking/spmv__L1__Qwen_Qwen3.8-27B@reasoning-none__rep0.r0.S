	.section .text
	.globl spmv
	.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rsp+8 = y (7th arg)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Register allocation:
    # %r12 = nrows
    # %r13 = rowptr
    # %r14 = col
    # %r15 = val
    # %r10 = x
    # %r11 = y
    # %rbx = i (row index)
    # %r10 used for x, %r11 for y
    # Inner loop: %rax = k, %rcx = end
    
    movq %rdi, %r12         # nrows
    movq %rdx, %r13         # rowptr
    movq %rcx, %r14         # col
    movq %r8,  %r15         # val
    movq %r9,  %r10         # x
    movq 8(%rsp), %r11      # y
    
    xorl %ebx, %ebx         # i = 0
    
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone
    
    # Load rowptr[i] and rowptr[i+1]
    movq (%r13, %rbx, 8), %rax     # start = rowptr[i]
    movq 8(%r13, %rbx, 8), %rcx    # end = rowptr[i+1]
    
    # Accumulator for this row
    xorps %xmm0, %xmm0
    
    # Inner loop: for k from start to end-1
    .Linner_loop:
    cmpq %rcx, %rax
    je  .Linner_done
    
    # Load col[k]
    movq (%r14, %rax, 8), %r8
    
    # Load x[col[k]] into xmm1
    movsd (%r10, %r8, 8), %xmm1
    
    # Load val[k] into xmm2
    movsd (%r15, %rax, 8), %xmm2
    
    # xmm1 = xmm1 * xmm2
    mulsd %xmm2, %xmm1
    
    # xmm0 += xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    
    jmp .Linner_loop
    
    .Linner_done:
    # y[i] = xmm0
    movsd %xmm0, (%r11, %rbx, 8)
    
    incq %rbx
    jmp .Lrow_loop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
