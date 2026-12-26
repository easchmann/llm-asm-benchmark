    .text
    .globl spmv
spmv:
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp)=y
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load y pointer from stack
    movq    16(%rbp), %r10          # y

    xorl    %r12d, %r12d            # row index i = 0
.Lrow_loop:
    cmpq    %rdi, %r12              # i < nrows?
    jge     .Ldone

    # r13 = rowptr[i]
    movq    (%rdx,%r12,8), %r13
    # r14 = rowptr[i+1]
    movq    8(%rdx,%r12,8), %r14

    # Initialize y[i] = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%r12,8)

    cmpq    %r14, %r13              # for k = rowptr[i]; k < rowptr[i+1]; k++
    jge     .Lnext_row

    xorl    %r15d, %r15d            # local sum (double in xmm1) – we'll use xmm0
    # We'll keep accumulating in xmm0

.Lcol_loop:
    # Load col index j = col[k]
    movq    (%rcx,%r13,8), %rax
    # Load val[k]
    movsd   (%r8,%r13,8), %xmm1
    # Load x[j]
    movsd   (%r9,%rax,8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r13
    cmpq    %r14, %r13
    jl      .Lcol_loop

    # Store result y[i]
    movsd   %xmm0, (%r10,%r12,8)

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
