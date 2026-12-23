    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 16(%rbp), %r10          # y = 7th argument (on stack)
    movq %rdi, %r13              # r13 = nrows
    xorq %r11, %r11              # i = 0

.Louter:
    cmpq %r13, %r11
    jge .Ldone

    movq (%rdx, %r11, 8), %r14   # start = rowptr[i]
    movq 8(%rdx, %r11, 8), %r12  # end = rowptr[i+1]

    xorpd %xmm0, %xmm0           # sum = 0.0

.Linner:
    cmpq %r12, %r14
    jge .Lrow_done

    movq (%rcx, %r14, 8), %r15   # col[j]
    movsd (%r8, %r14, 8), %xmm1  # val[j]
    movsd (%r9, %r15, 8), %xmm2  # x[col[j]]
    mulsd %xmm2, %xmm1           # val[j] * x[col[j]]
    addsd %xmm1, %xmm0           # sum += ...

    incq %r14
    jmp .Linner

.Lrow_done:
    movsd %xmm0, (%r10, %r11, 8) # y[i] = sum
    incq %r11
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
.size spmv, .-spmv

.section .note.GNU-stack,"",@progbits
