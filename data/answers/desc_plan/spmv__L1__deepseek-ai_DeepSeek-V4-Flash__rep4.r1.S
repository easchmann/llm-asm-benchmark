.globl spmv
spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer from stack (after 5 pushes: 8 + 40 = 48(%rsp))
    movq 48(%rsp), %r15

    # Use nrows in %rdi as outer loop counter
    # i = 0 in %r10
    xorl %r10d, %r10d

.Louter_loop:
    # Check if i == nrows
    cmpq %rdi, %r10
    jge .Ldone

    # rowptr[i] -> %r11
    movq (%rdx, %r10, 8), %r11
    # rowptr[i+1] -> %r12
    movq 8(%rdx, %r10, 8), %r12

    # If row empty (start == end) store 0.0
    cmpq %r12, %r11
    jne .Lnonempty

    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15, %r10, 8)
    jmp .Lnext_row

.Lnonempty:
    # Acc = 0.0
    xorpd %xmm0, %xmm0

    # Set k = start index
    movq %r11, %r13

.Linner_loop:
    # while k < end
    cmpq %r12, %r13
    jge .Linner_done

    # rbx = col[k]
    movq (%rcx, %r13, 8), %rbx
    # load val[k] into xmm1
    movsd (%r8, %r13, 8), %xmm1
    # load x[col[k]] into xmm2
    movsd (%r9, %rbx, 8), %xmm2
    # acc += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %r13
    jmp .Linner_loop

.Linner_done:
    # Store acc to y[i]
    movsd %xmm0, (%r15, %r10, 8)

.Lnext_row:
    # i++
    incq %r10
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
