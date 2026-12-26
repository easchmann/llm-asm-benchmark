    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   (stack) = y

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                    # align stack

    # Save arguments in callee-saved registers
    movq    %rdi, %r14                  # r14 = nrows
    movq    %rsi, %r15                  # r15 = ncols
    movq    %rdx, %rbx                  # rbx = rowptr
    movq    %rcx, %r12                  # r12 = col
    movq    %r8,  %r13                  # r13 = val
    movq    %r9,  %r11                  # r11 = x (caller-saved, need to save)
    movq    40(%rsp), %r10              # r10 = y (from stack)

    xorl    %r8d, %r8d                  # row index i = 0

.Lrow_loop:
    cmpq    %r14, %r8
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rbx,%r8,8), %r9           # start = rowptr[i]
    movq    8(%rbx,%r8,8), %rax         # end = rowptr[i+1]

    # Initialize sum to 0
    xorpd   %xmm0, %xmm0

    # Check if empty row
    cmpq    %rax, %r9
    jge     .Lstore_sum

    # r9 = start, rdx = current index, rbx = end
    movq    %r9, %rdx                   # rdx = start index

    # Process elements one at a time (simple scalar loop)
.Literate_row:
    cmpq    %rax, %rdx                  # idx >= end?
    jge     .Lstore_sum

    movq    (%r12,%rdx,8), %rcx        # col[idx]
    movsd   (%r11,%rcx,8), %xmm1       # x[col[idx]]
    movsd   (%r13,%rdx,8), %xmm2       # val[idx]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Literate_row

.Lstore_sum:
    # Store y[i] = sum
    movsd   %xmm0, (%r10,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
