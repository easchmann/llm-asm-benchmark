/* trmv.s - AVX2 implementation of y = L x for lower triangular L */
.text
.p2align 4
.globl trmv
.type trmv, @function

trmv:
    /* System V ABI: RDI=n, RSI=L, RDX=x, RCX=y */
    mov     %rdi, %r10          /* %r10 = n (stride in elements) */
    mov     %rsi, %r11          /* %r11 = current row pointer (L + i*n) */
    xor     %r8, %r8            /* %r8  = i = 0 */

.outer_loop:
    cmp     %r8, %r10
    jge     .done               /* if i >= n, exit */

    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0 */

    /* vector_limit = (i+1) & -4 */
    lea     1(%r8), %rax        /* %rax = i+1 */
    and     $-4, %rax           /* %rax = largest multiple of 4 <= i+1 */
    xor     %r9, %r9            /* %r9 = j = 0 */

    cmp     %rax, %r9
    jge     .scalar_loop        /* skip vector loop if vector_limit == 0 */

.vector_loop:
    vmovupd (%r11,%r9,8), %ymm1 /* load 4 doubles from L row */
    vmovupd (%rdx,%r9,8), %ymm2 /* load 4 doubles from x */
    vfmadd231pd %ymm1, %ymm2, %ymm0  /* ymm0 += ymm1 * ymm2 */
    add     $4, %r9
    cmp     %rax, %r9
    jl      .vector_loop

.scalar_loop:
    cmp     %r8, %r9
    jg      .horizontal_sum     /* if j > i, remainder done */
    movsd   (%r11,%r9,8), %xmm3 /* load L[i][j] */
    mulsd   (%rdx,%r9,8), %xmm3 /* multiply by x[j] */
    addsd   %xmm3, %xmm0        /* add to low lane of accumulator (preserves upper bits of YMM0) */
    inc     %r9
    jmp     .scalar_loop

.horizontal_sum:
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add -> result in low 64 bits */

    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = result */

    /* advance to next row: row_ptr += n * 8 bytes */
    lea     (%r11,%r10,8), %r11
    inc     %r8
    jmp     .outer_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
