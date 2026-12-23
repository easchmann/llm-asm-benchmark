    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # At this point:
    #   0(%rbp)  = old rbp
    #   8(%rbp)  = return address
    #   16(%rbp) = y (7th argument)
    movq  16(%rbp), %r15      # r15 = y
    movq  %r9,  %r10          # r10 = x
    movq  %rdx, %r12          # r12 = rowptr
    movq  %rcx, %r13          # r13 = col
    movq  %r8,  %r14          # r14 = val
    # %rdi = nrows

    xorl  %ecx, %ecx          # i = 0

.Louter:
    cmpq  %rdi, %rcx
    jge   .Ldone

    movq  (%r12, %rcx, 8), %rax       # rax = rowptr[i] (start)
    movq  8(%r12, %rcx, 8), %rdx      # rdx = rowptr[i+1] (end)
    xorpd %xmm0, %xmm0                # s = 0.0

.Linner:
    cmpq  %rdx, %rax
    jge   .Lstore
    movq  (%r13, %rax, 8), %r8        # r8 = col[k]
    movsd (%r10, %r8, 8), %xmm1       # xmm1 = x[col[k]]
    mulsd (%r14, %rax, 8), %xmm1      # xmm1 = x[col[k]] * val[k]
    addsd %xmm1, %xmm0                # s += val[k] * x[col[k]]
    incq  %rax
    jmp   .Linner

.Lstore:
    movsd %xmm0, (%r15, %rcx, 8)      # y[i] = s
    incq  %rcx
    jmp   .Louter

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    ret
    .size spmv, .-spmv
