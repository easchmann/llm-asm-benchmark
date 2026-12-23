.globl spmv
.text
spmv:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12        # nrows
    movq %rdx, %r13        # rowptr
    movq %rcx, %r14        # col
    movq %r8, %r15         # val
    movq %r9, %rbx         # x
    movq 16(%rbp), %r10    # y (7th argument)

    xorl %eax, %eax        # i = 0

.Lrow_loop:
    cmpq %r12, %rax        # if (i >= nrows) break
    jge .Ldone

    # start = rowptr[i], end = rowptr[i+1]
    movq (%r13,%rax,8), %r8   # start
    movq 8(%r13,%rax,8), %r9   # end

    movq %r8, %rdi         # j = start
    xorpd %xmm0, %xmm0     # sum = 0.0

.Lcol_loop:
    cmpq %r9, %rdi         # if (j >= end) break
    jge .Lcol_done

    # load col[j]
    movq (%r14,%rdi,8), %rcx  # col_idx
    # load val[j]
    movsd (%r15,%rdi,8), %xmm1
    # load x[col_idx]
    movsd (%rbx,%rcx,8), %xmm2
    # sum += val[j] * x[col_idx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdi
    jmp .Lcol_loop

.Lcol_done:
    # y[i] = sum
    movsd %xmm0, (%r10,%rax,8)
    incq %rax
    jmp .Lrow_loop

.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
