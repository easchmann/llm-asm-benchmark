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
    #   stack: y (at 8(%rsp))

    push   %rbp
    mov    %rsp, %rbp

    # Save callee-saved registers
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Load y pointer from stack
    mov    16(%rbp), %r10          # y pointer

    xor    %r11, %r11              # row index i = 0

.Lrow_loop:
    cmp    %rdi, %r11
    jae    .Ldone

    mov    (%rdx,%r11,8), %r12     # r12 = rowptr[i]
    mov    8(%rdx,%r11,8), %r13    # r13 = rowptr[i+1]
    
    # y[i] = 0
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator (possibly multiple sums)
    # We will accumulate in xmm0 and use a scalar final add if needed.

    # Handle rows that have multiple of many elements
    cmp    %r12, %r13
    je     .Lempty_row            # if rowptr[i] == rowptr[i+1], row is empty

    # Process the elements of this row
    mov    %r12, %r14             # j = rowptr[i]

.Lcol_loop:
    cmp    %r13, %r14
    jae    .Lrow_done

    # Load column index and value
    mov    (%rcx,%r14,8), %rax    # rax = col[j]
    movsd  (%r8,%r14,8), %xmm1    # xmm1 = val[j]
    
    # Load x[col[j]]
    movsd  (%r9,%rax,8), %xmm2    # xmm2 = x[col[j]]
    
    # Multiply val[j] * x[col[j]]
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0           # accumulate in xmm0

    inc    %r14
    jmp    .Lcol_loop

.Lrow_done:
    # Store result to y[i]
    movsd  %xmm0, (%r10,%r11,8)

    inc    %r11
    jmp    .Lrow_loop

.Lempty_row:
    # y[i] = 0
    movq   $0, (%r10,%r11,8)
    inc    %r11
    jmp    .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size spmv, .-spmv
