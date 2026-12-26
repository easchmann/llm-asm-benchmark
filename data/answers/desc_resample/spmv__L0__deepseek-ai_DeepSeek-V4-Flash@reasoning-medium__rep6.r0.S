.text
.globl spmv
.type spmv, @function

spmv:
    pushq %r12
    pushq %r13
    pushq %r14
    movq 32(%rsp), %r10         # y (first stack argument)

    xorl %eax, %eax             # i = 0

.Louter:
    cmpq %rdi, %rax             # while (i < nrows)
    jge .Ldone

    movq (%rdx,%rax,8), %r11    # start = rowptr[i]
    movq 8(%rdx,%rax,8), %r12   # end = rowptr[i+1]

    xorpd %xmm0, %xmm0          # sum = 0.0

    movq %r11, %r13             # k = start
    cmpq %r12, %r13
    jge .Lrow_end

.Linner:
    movq (%rcx,%r13,8), %r14    # col[k]
    movsd (%r8,%r13,8), %xmm1   # val[k]
    mulsd (%r9,%r14,8), %xmm1   # * x[col[k]]
    addsd %xmm1, %xmm0          # sum += val[k] * x[col[k]]

    incq %r13
    cmpq %r12, %r13
    jl .Linner

.Lrow_end:
    movsd %xmm0, (%r10,%rax,8)  # y[i] = sum
    incq %rax
    jmp .Louter

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
