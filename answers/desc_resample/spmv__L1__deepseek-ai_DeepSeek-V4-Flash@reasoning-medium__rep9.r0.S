    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into safe registers
    movq %rdi, %r15        # nrows
    movq %rdx, %rbx        # rowptr
    movq %rcx, %rbp        # col
    movq %r8, %r12         # val
    movq %r9, %r13         # x
    movq 56(%rsp), %r14    # y (after 6 pushes, y is at rsp+56)

    xorq %rsi, %rsi        # i = 0

.Lrow_loop:
    cmpq %r15, %rsi        # if (i >= nrows) goto done
    jge .Ldone

    # load start = rowptr[i], end = rowptr[i+1]
    movq (%rbx,%rsi,8), %rax
    movq 8(%rbx,%rsi,8), %r10

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # k = start
    movq %rax, %rdx
    cmpq %r10, %rdx
    jge .Lrow_store       # if start >= end, skip the inner loop

.Lcol_loop:
    # load val[k]
    movsd (%r12,%rdx,8), %xmm1
    # load col[k]
    movq (%rbp,%rdx,8), %rcx
    # load x[col[k]]
    movsd (%r13,%rcx,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    cmpq %r10, %rdx
    jl .Lcol_loop

.Lrow_store:
    # store sum to y[i]
    movsd %xmm0, (%r14,%rsi,8)

    incq %rsi
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size spmv, .-spmv
