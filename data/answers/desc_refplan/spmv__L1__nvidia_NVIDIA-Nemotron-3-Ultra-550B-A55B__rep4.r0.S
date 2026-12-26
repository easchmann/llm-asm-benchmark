.text
.globl spmv
.type spmv, @function
spmv:
    /* Load 7th argument (y) from stack */
    movq    8(%rsp), %r10

    /* Outer loop over rows (nrows >= 1) */
.L_outer_loop:
    /* k = rowptr[i] */
    movq    (%rdx), %rax
    /* end = rowptr[i+1] */
    movq    8(%rdx), %rsi

    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Inner loop over nonzeros in row i */
.L_inner_loop:
    cmpq    %rsi, %rax
    jge     .L_inner_done

    /* r11 = col[k] */
    movq    (%rcx, %rax, 8), %r11
    /* xmm1 = x[col[k]] */
    vmovsd  (%r9, %r11, 8), %xmm1
    /* xmm1 *= val[k] */
    vmulsd  (%r8, %rax, 8), %xmm1, %xmm1
    /* sum += xmm1 */
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .L_inner_loop

.L_inner_done:
    /* y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* Advance to next row */
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .L_outer_loop

    ret
