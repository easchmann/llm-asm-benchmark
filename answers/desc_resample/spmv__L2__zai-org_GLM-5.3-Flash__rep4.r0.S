<arg_value># spmv - sparse matrix-vector multiply, CSR format
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 args:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     8(%rsp) = y
#
# Strategy:
#   For each row, accumulate sum of val[k]*x[col[k]].
#   Inner loop first tries a vectorized path: when 8 consecutive nonzeros
#   have consecutive column indices, load 8 contiguous doubles of x with
#   one vmovupd, multiply by the 8 contiguous values and accumulate into
#   an AVX (YMM) accumulator. Two vector accumulators are alternated to
#   shorten dependency chains. Otherwise fall back to a scalar SSE loop
#   with two alternating scalar accumulators.

    .text
    .globl spmv
    .p2align 4
spmv:
    pushq %rbx
    pushq %r13
    pushq %r14
    pushq %r15
    # y is now at 8 + 4*8 = 40(%rsp)
    movq    40(%rsp), %r15          # r15 = y (output pointer, advances per row)
    movq    %rdi, %rbx              # rbx = rows remaining
    testq   %rbx, %rbx
    jz      .Ldone
    movq    (%rdx), %r13            # r13 = rowptr[0] = start of row 0
    leaq    8(%rdx), %r10           # r10 = &rowptr[1]

.Lrow:
    movq    (%r10), %r14            # r14 = end of current row = rowptr[i+1]
    addq    $8, %r10
    # zero accumulators:
    #   xmm0, xmm1 : scalar accumulators
    #   ymm2, ymm3 : vector accumulators (xmm write zeroes full ymm)
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vpxor   %xmm2, %xmm2, %xmm2
    vpxor   %xmm3, %xmm3, %xmm3

.Linner:
    # --- try vector path: need 8 remaining nonzeros ---
    leaq    8(%r14), %rax
    cmpq    %rax, %r13
    jb      .Lscal                  # fewer than 8 left -> scalar
    # check col[k+1..k+7] == col[k]+1..+7
    movq    (%rcx,%r14,8), %r11     # r11 = col[k] (base index into x)
    leaq    8(%r11), %rax
    cmpq    %rax, 8(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 16(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 24(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 32(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 40(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 48(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 56(%rcx,%r14,8)
    jne     .Lscal
    # 8 consecutive columns: vectorized multiply-accumulate
    vmovupd (%r9,%r11,8), %ymm4     # x[col[k] .. col[k]+7]
    vmulpd  (%r8,%r14,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %r14

    # --- try a second vector block with the other accumulator ---
    leaq    8(%r14), %rax
    cmpq    %rax, %r13
    jb      .Lscal
    movq    (%rcx,%r14,8), %r11
    leaq    8(%r11), %rax
    cmpq    %rax, 8(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 16(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 24(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 32(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 40(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 48(%rcx,%r14,8)
    jne     .Lscal
    leaq    8(%rax), %rax
    cmpq    %rax, 56(%rcx,%r14,8)
    jne     .Lscal
    vmovupd (%r9,%r11,8), %ymm4
    vmulpd  (%r8,%r14,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $8, %r14
    jmp     .Linner

.Lscal:
    # --- scalar fallback (up to 2 per pass, alternating accumulators) ---
    cmpq    %r13, %r14
    jae     .Lrowend
    movq    (%rcx,%r14,8), %rax     # column index
    vmovsd  (%r9,%rax,8), %xmm4     # x[col[k]]
    vmulsd  (%r8,%r14,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r14

    cmpq    %r13, %r14
    jae     .Lrowend
    movq    (%rcx,%r14,8), %rax
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  (%r8,%r14,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    incq    %r14
    jmp     .Linner

.Lrowend:
    # horizontal reduction of the four accumulators
    vaddpd          %ymm3, %ymm2, %ymm2
    vextractf128    $1, %ymm2, %xmm4
    vaddpd          %xmm4, %xmm2, %xmm2    # both lanes hold the vector sum
    vaddsd          %xmm1, %xmm0, %xmm0    # add scalar accs together
    vaddsd          %xmm2, %xmm0, %xmm0    # add vector sum (low lane)
    movsd           %xmm0, (%r15)          # y[i] = row sum
    addq            $8, %r15
    decq            %rbx
    jnz             .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    ret
 Upper
