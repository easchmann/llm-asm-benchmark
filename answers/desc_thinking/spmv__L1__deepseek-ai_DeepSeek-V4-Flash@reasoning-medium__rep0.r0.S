    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save argument registers to callee-saved registers
    movq %r9, %rbx          # x
    movq %r8, %r15          # val
    movq %rcx, %r14         # col
    movq %rdx, %r13         # rowptr
    # nrows is in %rdi, keep it there

    xorq %r12, %r12         # i = 0

.Lrow_loop:
    cmpq %rdi, %r12
    jge .Lend

    # Load rowptr[i] and rowptr[i+1]
    movq %r13, %rax
    movq %r12, %rdx
    movq (%rax,%rdx,8), %r9     # start = rowptr[i]
    incq %rdx
    movq (%rax,%rdx,8), %r8     # end = rowptr[i+1]

    xorpd %xmm0, %xmm0          # sum = 0.0

    cmpq %r8, %r9
    jge .Lrow_done              # empty row if start >= end

    # k = start, limit = end
    movq %r9, %rcx
    movq %r8, %r10

.Linner_loop:
    movq (%r14,%rcx,8), %rax    # col[k]
    movsd (%rbx,%rax,8), %xmm1  # x[col[k]]
    mulsd (%r15,%rcx,8), %xmm1  # * val[k]
    addsd %xmm1, %xmm0          # sum +=
    incq %rcx
    cmpq %r10, %rcx
    jl .Linner_loop

.Lrow_done:
    movq 16(%rbp), %rax         # y
    movsd %xmm0, (%rax,%r12,8)  # y[i] = sum
    incq %r12
    jmp .Lrow_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spmv, .-spmv
