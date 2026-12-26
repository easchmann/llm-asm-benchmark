    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load y from stack (7th argument is at 8(%rsp) after 5 pushes)
    movq    48(%rsp), %r14    # y pointer

    # Register usage:
    # rdi = nrows (keep), rsi = ncols (unused), rdx = rowptr
    # rcx = col, r8 = val, r9 = x
    # r10 = row index i
    # r11 = temporary
    # rbx = row_start
    # r12 = current col pointer
    # r13 = row_end address (col + 8*row_end)
    # r15 = current val pointer
    # r14 = y pointer

    xorl    %r10d, %r10d      # i = 0

.Louter_loop:
    cmpq    %rdi, %r10         # i < nrows?
    jge     .Ldone

    # Load row_start = rowptr[i], row_end = rowptr[i+1]
    movq    (%rdx,%r10,8), %rbx       # row_start = rowptr[i]
    movq    8(%rdx,%r10,8), %r11      # row_end = rowptr[i+1]

    # Check if row is empty
    cmpq    %rbx, %r11
    jne     .Lnonempty

    # Empty row: y[i] = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r14,%r10,8)
    jmp     .Lnext_row

.Lnonempty:
    # Initialize accumulator = 0.0
    xorpd   %xmm0, %xmm0

    # Set pointers: col + 8*row_start, val + 8*row_start
    leaq    (%rcx,%rbx,8), %r12       # col_ptr = col + 8*row_start
    leaq    (%r8,%rbx,8), %r15        # val_ptr = val + 8*row_start
    leaq    (%rcx,%r11,8), %r13       # end_ptr = col + 8*row_end

.Linner_loop:
    cmpq    %r13, %r12                # col_ptr < end_ptr?
    jae     .Linner_done

    # Load column index
    movq    (%r12), %rax              # j = col[k]

    # Load val[k]
    movsd   (%r15), %xmm1

    # Load x[j]
    movsd   (%r9,%rax,8), %xmm2

    # acc += val[k] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Advance pointers
    addq    $8, %r12
    addq    $8, %r15
    jmp     .Linner_loop

.Linner_done:
    # Store result to y[i]
    movsd   %xmm0, (%r14,%r10,8)

.Lnext_row:
    incq    %r10
    jmp     .Louter_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
