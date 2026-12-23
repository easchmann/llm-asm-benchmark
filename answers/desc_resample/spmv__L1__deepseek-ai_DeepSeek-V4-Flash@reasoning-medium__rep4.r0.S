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

    # Load y from the stack (7th argument)
    # After 6 pushes, original 8(%rsp) is now 56(%rsp)
    movq    56(%rsp), %rbx        # rbx = y

    # Set up pointers and counters
    movq    %rdi, %rbp            # rbp = nrows
    movq    %rdx, %r12            # r12 = rowptr
    movq    %rcx, %r13            # r13 = col
    movq    %r8, %r14             # r14 = val
    movq    %r9, %r15             # r15 = x

    xorl    %edi, %edi            # i = 0 (row index)

.Lrow_loop:
    cmpq    %rbp, %rdi
    jge     .Ldone

    # Load start = rowptr[i], end = rowptr[i+1]
    movq    (%r12,%rdi,8), %rsi   # rsi = start
    movq    8(%r12,%rdi,8), %rcx  # rcx = end

    cmpq    %rsi, %rcx            # if start == end, row is empty
    je      .Lzero

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

.Lnz_loop:
    # Load col[j] and x[col[j]]
    movq    (%r13,%rsi,8), %rdx   # rdx = col[j]
    movsd   (%r15,%rdx,8), %xmm1  # xmm1 = x[col[j]]

    # Multiply by val[j] and add to sum
    mulsd   (%r14,%rsi,8), %xmm1  # xmm1 = val[j] * x[col[j]]
    addsd   %xmm1, %xmm0          # sum += ...

    incq    %rsi                  # j++
    cmpq    %rcx, %rsi
    jl      .Lnz_loop

    # Store result: y[i] = sum
    movsd   %xmm0, (%rbx,%rdi,8)
    jmp     .Lnext

.Lzero:
    # Row is empty: y[i] = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rdi,8)

.Lnext:
    incq    %rdi                  # i++
    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
