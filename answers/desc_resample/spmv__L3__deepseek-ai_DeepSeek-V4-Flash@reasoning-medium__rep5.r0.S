    .text
    .globl spmv
spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load y pointer from stack (first stack argument)
    # After six pushes, y is at offset 56 from current rsp
    movq    56(%rsp), %r12        # r12 = y

    # Move arguments to safe registers
    movq    %rdi, %r13            # r13 = nrows
    movq    %rdx, %r14            # r14 = rowptr
    movq    %rcx, %r15            # r15 = col
    movq    %r8, %rbx             # rbx = val
    movq    %r9, %rbp             # rbp = x

    # Loop index i = 0
    xorl    %edi, %edi            # rdi = 0

.Louter:
    # while (i < nrows)
    cmpq    %r13, %rdi
    jge     .Ldone

    # start = rowptr[i], end = rowptr[i+1], length = end - start
    movq    (%r14,%rdi,8), %rax   # rax = start
    movq    8(%r14,%rdi,8), %rcx  # rcx = end
    subq    %rax, %rcx            # rcx = length

    # If row is empty, store 0.0
    testq   %rcx, %rcx
    jz      .Lzero_row

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    # j = start
    movq    %rax, %rdx

.Linner:
    # while (j < end) i.e. length > 0
    testq   %rcx, %rcx
    jz      .Linner_done

    # Load val[j]
    movsd   (%rbx,%rdx,8), %xmm1

    # Load col[j] and then x[col[j]]
    movq    (%r15,%rdx,8), %rax   # rax = col[j]
    movsd   (%rbp,%rax,8), %xmm2

    # sum += val[j] * x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # j++, length--
    incq    %rdx
    decq    %rcx
    jmp     .Linner

.Linner_done:
    # y[i] = sum
    movsd   %xmm0, (%r12,%rdi,8)
    jmp     .Lnext

.Lzero_row:
    # y[i] = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12,%rdi,8)

.Lnext:
    incq    %rdi
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
