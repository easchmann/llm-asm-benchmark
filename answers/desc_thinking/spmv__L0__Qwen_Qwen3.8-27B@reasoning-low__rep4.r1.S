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

    movq %rdi, %r12            # r12 = nrows
    movq %rdx, %r14            # r14 = rowptr
    movq %rcx, %r15            # r15 = col
    # r8 = val, r9 = x (keep in original registers)
    movq 16(%rbp), %rbx        # rbx = y (7th arg on stack)

    xorl %eax, %eax            # i = 0

.row_loop:
    cmpq %rax, %r12
    jge .done

    movq (%r14, %rax, 8), %rcx      # rcx = rowptr[i]
    movq 8(%r14, %rax, 8), %rdx     # rdx = rowptr[i+1]

    xorpd %xmm0, %xmm0              # accumulator = 0.0

.inner_loop:
    cmpq %rcx, %rdx
    jge .end_inner

    movq (%r15, %rcx, 8), %rsi      # rsi = col[k]
    movsd (%r8, %rcx, 8), %xmm1     # xmm1 = val[k]
    movsd (%r9, %rsi, 8), %xmm2     # xmm2 = x[col[k]]
    mulsd %xmm1, %xmm2              # xmm2 = val[k] * x[col[k]]
    addsd %xmm2, %xmm0              # accumulate
    incq %rcx
    jmp .inner_loop

.end_inner:
    movsd %xmm0, (%rbx, %rax, 8)    # y[i] = sum
    incq %rax
    jmp .row_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spmv, .-spmv
