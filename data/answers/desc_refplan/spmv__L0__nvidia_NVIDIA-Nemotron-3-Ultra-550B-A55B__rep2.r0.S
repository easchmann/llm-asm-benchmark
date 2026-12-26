.globl spmv
.type spmv, @function
spmv:
    /* Load the 7th argument (y) from the stack */
    mov     r10, 8(%rsp)        /* r10 = y */

    /* rdi = nrows (row counter)
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       rsi = ncols (unused, will be repurposed) */

    test    rdi, rdi            /* if nrows == 0, nothing to do */
    jz      .Lend

.Louter:
    /* k = rowptr[i] */
    mov     rax, [rdx]          /* rax = rowptr[i] */
    /* end = rowptr[i+1] */
    mov     rsi, [rdx + 8]      /* rsi = rowptr[i+1] */

    /* sum = 0.0 */
    vxorpd  xmm0, xmm0, xmm0

    cmp     rax, rsi            /* if k >= end, skip inner loop */
    jge     .Linner_done

.Linner:
    /* c = col[k] */
    mov     r11, [rcx + rax*8]  /* r11 = col[k] */
    /* load val[k] */
    vmovsd  xmm1, [r8 + rax*8]  /* xmm1 = val[k] */
    /* multiply by x[c] */
    vmulsd  xmm1, xmm1, [r9 + r11*8]
    /* sum += val[k] * x[c] */
    vaddsd  xmm0, xmm0, xmm1

    inc     rax                 /* k++ */
    cmp     rax, rsi
    jl      .Linner

.Linner_done:
    /* y[i] = sum */
    vmovsd  [r10], xmm0

    /* advance to next row */
    add     rdx, 8              /* rowptr += 1 */
    add     r10, 8              /* y += 1 */
    dec     rdi                 /* nrows-- */
    jnz     .Louter

.Lend:
    ret
.size spmv, .-spmv
