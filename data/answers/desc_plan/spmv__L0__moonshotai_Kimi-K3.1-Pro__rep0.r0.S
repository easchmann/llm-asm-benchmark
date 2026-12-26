    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr
    #   rcx = col, r8 = val, r9 = x, 8(%rsp) = y
    movq    %rdi, %r11              # rows remaining
    movq    8(%rsp), %r10           # current y pointer

.Lspmv_row:
    movq    (%rdx), %rax            # k = rowptr[i]
    movq    8(%rdx), %rsi           # row_end = rowptr[i + 1]
    vxorpd  %ymm0, %ymm0, %ymm0     # four-lane accumulator = 0.0

    # vector_stop = k + (row_length & ~3)
    movq    %rsi, %rdi
    subq    %rax, %rdi
    andq    $-4, %rdi
    addq    %rax, %rdi

    cmpq    %rdi, %rax
    jae     .Lspmv_reduce

.Lspmv_vector:
    # Load four column indices and four matrix values.
    vmovdqu (%rcx,%rax,8), %ymm1
    vmovupd (%r8,%rax,8), %ymm2

    # Gather x[col[k]], ..., x[col[k+3]].  The gather clears its
    # mask, so recreate an all-ones mask for every iteration.
    vpcmpeqd %ymm4, %ymm4, %ymm4
    vgatherqpd %ymm4, (%r9,%ymm1,8), %ymm3

    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .Lspmv_vector

.Lspmv_reduce:
    # Add the high 128-bit half to the low half, then add the two
    # remaining doubles.  The scalar result is in xmm0[63:0].
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rsi, %rax
    jae     .Lspmv_store

.Lspmv_scalar:
    movq    (%rcx,%rax,8), %rdi     # column index
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  (%r9,%rdi,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lspmv_scalar

.Lspmv_store:
    vmovsd  %xmm0, (%r10)
    addq    $8, %rdx                # advance to rowptr[i + 1]
    addq    $8, %r10                # advance to y[i + 1]
    decq    %r11
    jnz     .Lspmv_row

    vzeroupper
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
