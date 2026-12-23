    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12          # r12 = nrows
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq %r9, %rbx           # rbx = x
    movq 56(%rsp), %rbp      # rbp = y (7th argument on stack)

    xorl %r10d, %r10d        # i = 0
.Louter:
    cmpq %r12, %r10          # if i >= nrows, done
    jge .Ldone

    # Load start and end for row i
    movq (%r13, %r10, 8), %r11   # start = rowptr[i]
    movq 8(%r13, %r10, 8), %r8   # end = rowptr[i+1]

    xorps %xmm0, %xmm0           # s = 0.0

    cmpq %r11, %r8
    jle .Lstore                 # if start >= end, store 0

.Linner:
    # k = r11
    movsd (%r15, %r11, 8), %xmm1 # val[k]
    movq (%r14, %r11, 8), %rax   # col[k]
    movsd (%rbx, %rax, 8), %xmm2 # x[col[k]]
    mulsd %xmm2, %xmm1           # val[k] * x[col[k]]
    addsd %xmm1, %xmm0           # s += product
    incq %r11
    cmpq %r11, %r8
    jne .Linner

.Lstore:
    movsd %xmm0, (%rbp, %r10, 8) # y[i] = s
    incq %r10
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
