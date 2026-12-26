.globl spmv
.text
spmv:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved (or caller-saved) registers for stable access
    movq %rdx, %r12          # r12 = rowptr
    movq %rcx, %r13          # r13 = col
    movq %r8, %r14           # r14 = val
    movq %r9, %r15           # r15 = x
    movq 16(%rbp), %r11      # r11 = y (from stack)
    movq %rdi, %r10          # r10 = nrows

    xorq %rbx, %rbx          # i = 0 (row index)

outer_loop:
    cmp %r10, %rbx
    jge .Ldone

    # Load start and end of row i in CSR
    movq (%r12,%rbx,8), %rax    # start = rowptr[i]
    movq 8(%r12,%rbx,8), %rcx   # end   = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    movq %rax, %rdx             # k = start

inner_loop:
    cmp %rcx, %rdx
    jge .Lend_inner

    # Load val[k]
    movsd (%r14,%rdx,8), %xmm1   # xmm1 = val[k]

    # Load col[k] and x[col[k]]
    movq (%r13,%rdx,8), %rax     # rax = col[k] (long)
    mulsd (%r15,%rax,8), %xmm1   # xmm1 *= x[col[k]]

    # Accumulate
    addsd %xmm1, %xmm0

    incq %rdx                    # k++
    jmp inner_loop

.Lend_inner:
    # Store y[i] = sum
    movsd %xmm0, (%r11,%rbx,8)

    incq %rbx                    # i++
    jmp outer_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
