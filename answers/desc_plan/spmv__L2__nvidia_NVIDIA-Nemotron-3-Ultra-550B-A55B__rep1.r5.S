/* spmv.S - Sparse matrix-vector multiply (CSR format) using AVX2 */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col, */
/*           const double *val, const double *x, double *y) */

.text
.global spmv
.type spmv, @function

spmv:
    /* Argument registers on entry (System V AMD64 ABI):
     *   rdi = nrows
     *   rsi = ncols          (unused in computation)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   y is at 8(%rsp) on entry (7th argument)
     */

    /* Save callee-saved rbx (used as temporary in scalar loop) */
    pushq   %rbx

    /* Load y pointer from stack (now at 16(%rsp) because of push) */
    movq    16(%rsp), %r10          # r10 = y (base address)

    /* Row counter: nrows -> r11 */
    movq    %rdi, %r11             # r11 = nrows
    testq   %r11, %r11
    jz      .Louter_end            # if nrows == 0, return (though nrows >= 1 per spec)

    /* Initialize constant all-ones mask in ymm2 (for gather) */
    vpcmpeqq %ymm2, %ymm2, %ymm2   # ymm2 = all 64-bit lanes = 0xFFFFFFFFFFFFFFFF

    /* Row index i in rax, start at 0 */
    xorq    %rax, %rax             # i = 0

.Louter:
    /* Compute row bounds: start = rowptr[i], end = rowptr[i+1] */
    movq    (%rdx,%rax,8), %rsi    # rsi = start index (rowptr[i])
    movq    8(%rdx,%rax,8), %rdi   # rdi = end index   (rowptr[i+1])
    subq    %rsi, %rdi             # rdi = count = end - start

    /* Initialize accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0    # vector sum = 0 (ymm0)
    vxorpd  %xmm1, %xmm1, %xmm1    # scalar sum = 0 (xmm1)

    /* Vector loop: process 4 nonzeros per iteration while count >= 4 */
    cmpq    $4, %rdi
    jl      .Lscalar               # fewer than 4 elements -> skip vector loop

.Lvector:
    /* Load 4 column indices (64-bit each) from col[start] */
    vmovdqu (%rcx,%rsi,8), %ymm1   # ymm1 = col[j..j+3]
    /* Load 4 values from val[start] */
    vmovdqu (%r8,%rsi,8), %ymm4    # ymm4 = val[j..j+3]
    /* Set mask/destination to all-ones */
    vmovdqa %ymm2, %ymm3           # ymm3 = all-ones mask
    /* Gather x[col] using indices in ymm1, base %r9, scale 8, mask in ymm3, result in ymm3 */
    vgatherdpd (%r9,%ymm1,8), %ymm3, %ymm3   # ymm3 = x[col[j..j+3]]
    /* Multiply val * x */
    vmulpd  %ymm4, %ymm3, %ymm3    # ymm3 = val * x
    /* Accumulate */
    vaddpd  %ymm3, %ymm0, %ymm0    # ymm0 += ymm3

    /* Advance index and decrement count */
    addq    $4, %rsi               # j += 4
    subq    $4, %rdi               # count -= 4
    cmpq    $4, %rdi
    jge     .Lvector               # continue while count >= 4

    /* Scalar loop: handle remaining 0-3 elements */
.Lscalar:
    testq   %rdi, %rdi
    jz      .Lreduce               # no remainder

    /* Load column index (scalar) */
    movq    (%rcx,%rsi,8), %rbx    # rbx = col[j]
    /* Load val[j] */
    movsd   (%r8,%rsi,8), %xmm2    # xmm2 = val[j]
    /* Load x[col[j]] */
    movsd   (%r9,%rbx,8), %xmm3    # xmm3 = x[col[j]]
    /* Multiply and accumulate */
    mulsd   %xmm2, %xmm3           # xmm3 = val * x
    addsd   %xmm3, %xmm1           # scalar accumulator += xmm3

    incq    %rsi                   # j++
    decq    %rdi                   # count--
    jmp     .Lscalar

    /* Reduce vector accumulator (ymm0) to scalar and add scalar remainder (xmm1) */
.Lreduce:
    /* Extract high 128 bits of ymm0 to xmm2 */
    vextractf128 $1, %ymm0, %xmm2  # xmm2 = ymm0[2..3]
    /* Add low and high halves */
    vaddpd  %xmm2, %xmm0, %xmm0    # xmm0 = [sum0+sum2, sum1+sum3]
    /* Horizontal add: xmm0[0] += xmm0[1] */
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = sum0+sum1+sum2+sum3
    /* Add scalar remainder */
    addsd   %xmm1, %xmm0           # xmm0 = total sum
    /* Store result to y[i] */
    movsd   %xmm0, (%r10,%rax,8)   # y[i] = result

    /* Next row */
    incq    %rax                   # i++
    decq    %r11                   # nrows--
    jnz     .Louter

.Louter_end:
    popq    %rbx
    ret

.size spmv, .-spmv
