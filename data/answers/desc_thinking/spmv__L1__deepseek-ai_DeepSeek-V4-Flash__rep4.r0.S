/* spmv.S - CSR sparse matrix-vector product */
    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # stack: 8(%rbp) = y

    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load y pointer from the stack
    movq    16(%rbp), %r10    # y = 8(%rbp)+8 because of pushed regs

    xorl    %r14d, %r14d      # i = 0 (row index)

.Lrow_loop:
    cmpq    %rdi, %r14        # if (i >= nrows) goto done
    jge     .Ldone

    # Get row boundaries
    movq    (%rdx,%r14,8), %r11       # start = rowptr[i]
    movq    8(%rdx,%r14,8), %r12      # end   = rowptr[i+1]

    movq    %r11, %r13        # k = start
    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0 (in ymm0)

.Lcol_loop:
    cmpq    %r12, %r13        # if (k >= end) goto store_row
    jge     .Lstore_row

    # Load column index
    movq    (%rcx,%r13,8), %rax   # col[k]

    # Load val[k] and x[col[k]]
    vmovsd  (%r8,%r13,8), %xmm1    # val[k]
    vmovsd  (%r9,%rax,8), %xmm2    # x[col[k]]

    vmulsd  %xmm1, %xmm2, %xmm1    # val * x
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += (val * x)

    incq    %r13
    jmp     .Lcol_loop

.Lstore_row:
    # Store sum in y[i]
    vmovsd  %xmm0, (%r10,%r14,8)

    incq    %r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spmv, .-spmv
