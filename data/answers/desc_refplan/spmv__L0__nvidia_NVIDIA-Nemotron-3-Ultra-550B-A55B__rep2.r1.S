.globl spmv
.type spmv, @function
spmv:
    /* Load the 7th argument (y) from the stack */
    movq    8(%rsp), %r10        /* r10 = y */

    /* rdi = nrows (row counter)
       rsi = ncols (unused, will be repurposed)
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       r10 = y */

    testq   %rdi, %rdi           /* if nrows == 0, nothing to do */
    jz      .Lend

.Louter:
    /* k = rowptr[i] */
    movq    (%rdx), %rax         /* rax = rowptr[i] */
    /* end = rowptr[i+1] */
    movq    8(%rdx), %rsi        /* rsi = rowptr[i+1] */

    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    cmpq    %rsi, %rax           /* if k >= end, skip inner loop */
    jge     .Linner_done

.Linner:
    /* c = col[k] */
    movq    (%rcx,%rax,8), %r11  /* r11 = col[k] */
    /* load val[k] */
    vmovsd  (%r8,%rax,8), %xmm1  /* xmm1 = val[k] */
    /* multiply by x[c] */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    /* sum += val[k] * x[c] */
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax                 /* k++ */
    cmpq    %rsi, %rax
    jl      .Linner

.Linner_done:
    /* y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* advance to next row */
    addq    $8, %rdx             /* rowptr += 1 */
    addq    $8, %r10             /* y += 1 */
    decq    %rdi                 /* nrows-- */
    jnz     .Louter

.Lend:
    ret
.size spmv, .-spmv
