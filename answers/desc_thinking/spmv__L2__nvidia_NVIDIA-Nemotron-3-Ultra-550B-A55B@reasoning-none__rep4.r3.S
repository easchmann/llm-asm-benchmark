.text
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 calling convention:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x
    # [rsp+8] = y (return address at [rsp])

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 5 pushes, stack pointer is misaligned by 8 (5*8=40).
    # Argument y is at [rsp + 40 + 8] = [rsp + 48]
    movq    48(%rsp), %r15        # r15 = y

    testq   %rdi, %rdi
    jle     .Lend

    xorq    %rbx, %rbx            # rbx = row index i = 0

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx,%rbx,8), %r12        # r12 = rowptr[i]
    movq    8(%rdx,%rbx,8), %r13       # r13 = rowptr[i+1]
    cmpq    %r12, %r13
    je      .Lrow_empty                # Empty row

    vxorpd  %xmm0, %xmm0, %xmm0        # Clear accumulator (xmm0 = 0.0)
    movq    %r12, %r14                 # r14 = current element index k

.Linner_loop:
    # Load col[k]
    movq    (%rcx,%r14,8), %r12        # r12 = col[k]
    # Load x[col[k]]
    vmovsd  (%r9,%r12,8), %xmm1        # xmm1 = x[col[k]]
    # Load val[k]
    vmovsd  (%r8,%r14,8), %xmm2        # xmm2 = val[k]
    # Multiply and accumulate: xmm0 += val[k] * x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1        # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0        # xmm0 += xmm1

    incq    %r14
    cmpq    %r13, %r14
    jne     .Linner_loop

    # Store result y[i] = accumulator
    vmovsd  %xmm0, (%r15,%rbx,8)

.Lrow_empty:
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .Louter_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size spmv, .-spmv
