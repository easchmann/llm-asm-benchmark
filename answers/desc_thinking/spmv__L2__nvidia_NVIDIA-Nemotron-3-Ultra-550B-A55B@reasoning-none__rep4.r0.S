.text
.globl spmv
.type spmv, @function
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x
    # [rsp+8] = y

    movq    8(%rsp), %r10     # r10 = y
    testq   %rdi, %rdi
    jle     .Lend

    xorq    %r11, %r11        # r11 = row index i = 0
    vxorpd  %ymm0, %ymm0, %ymm0

.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx,%r11,8), %rax        # rax = rowptr[i]
    movq    8(%rdx,%r11,8), %r12       # r12 = rowptr[i+1]
    cmpq    %rax, %r12
    je      .Lrow_empty                # Empty row

    vxorpd  %ymm1, %ymm1, %ymm1        # ymm1 = accumulator (sum)
    movq    %rax, %r13                 # r13 = current index k

.Linner_loop:
    # Load col[k]
    movq    (%rcx,%r13,8), %r14        # r14 = col[k]
    # Load x[col[k]]
    vmovsd  (%r9,%r14,8), %xmm2        # xmm2 = x[col[k]]
    # Load val[k]
    vmovsd  (%r8,%r13,8), %xmm3        # xmm3 = val[k]
    # Multiply and accumulate
    vmulsd  %xmm2, %xmm3, %xmm2        # xmm2 = val[k] * x[col[k]]
    vaddsd  %xmm2, %xmm0, %xmm0        # ymm0 += xmm2 (using low 64 bits of ymm0 as scalar acc)
    # Actually, better to use xmm1 for scalar accumulation to avoid partial register issues
    # Let's redo: use xmm1 for accumulation

    # Wait, let's use a scalar register for accumulation to be simple and correct.
    # xmm0 = 0 initially.
    # vaddsd %xmm2, %xmm0, %xmm0
    # This is fine.

    incq    %r13
    cmpq    %r12, %r13
    jne     .Linner_loop

    # Store result
    vmovsd  %xmm0, (%r10,%r11,8)

.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0        # Reset accumulator for next row
    incq    %r11
    cmpq    %rdi, %r11
    jne     .Louter_loop

.Lend:
    vzeroupper
    ret
.size spmv, .-spmv
