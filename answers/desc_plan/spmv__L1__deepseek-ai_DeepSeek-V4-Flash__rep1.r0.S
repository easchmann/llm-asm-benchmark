    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments in callee-saved registers
    movq    %rdx, %rbx      # rbx = rowptr
    movq    %rcx, %r12      # r12 = col
    movq    %r8,  %r13      # r13 = val
    movq    %r9,  %r14      # r14 = x
    movq    40(%rsp), %r15  # r15 = y (after 5 pushes, y is at rsp+40)

    # rdi = nrows (kept throughout)
    # rsi = ncols (unused except maybe for debug)

    xorl    %ecx, %ecx      # i = 0 (row index)

.Louter_loop:
    cmpq    %rdi, %rcx      # if i >= nrows, done
    jge     .Ldone

    # Load start and end indices for row i
    movq    (%rbx,%rcx,8), %r10    # r10 = rowptr[i]
    movq    8(%rbx,%rcx,8), %r11   # r11 = rowptr[i+1]

    # Check for empty row
    cmpq    %r11, %r10
    je      .Lempty_row

    # Initialize accumulator to 0.0
    xorpd   %xmm2, %xmm2

    # Inner loop: k from r10 to r11-1
    movq    %r10, %r8               # k = start

.Linner_loop:
    cmpq    %r11, %r8
    jge     .Linner_done

    # Load val[k] into xmm0
    movsd   (%r13,%r8,8), %xmm0

    # Load col[k] into rax
    movq    (%r12,%r8,8), %rax

    # Load x[col[k]] into xmm1
    movsd   (%r14,%rax,8), %xmm1

    # multiply and accumulate
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2

    # increment k
    incq    %r8
    jmp     .Linner_loop

.Linner_done:
    # Store result to y[i]
    movsd   %xmm2, (%r15,%rcx,8)
    jmp     .Lnext_row

.Lempty_row:
    # Store 0.0 to y[i]
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rcx,8)

.Lnext_row:
    incq    %rcx
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
