.section .text
.globl spmv
.type spmv, @function
.p2align 4
spmv:
    .cfi_startproc
    /* Load y (7th argument) from stack */
    movq    8(%rsp), %r10          # y
    /* Save callee-saved register rbx (used as row index) */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    xorq    %rbx, %rbx             # i = 0
    testq   %rdi, %rdi             # nrows
    jle     .Lend

.Lrow_loop:
    .p2align 4
    /* start = rowptr[i] */
    movq    (%rdx,%rbx,8), %r11
    /* end = rowptr[i+1] */
    movq    8(%rdx,%rbx,8), %r12
    /* count = end - start */
    subq    %r11, %r12
    je      .Lzero_row

    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %r13             # j = start

.Linner_loop:
    .p2align 4
    /* col_idx = col[j] */
    movq    (%rcx,%r13,8), %r14
    /* val_j = val[j] */
    vmovsd  (%r8,%r13,8), %xmm1
    /* x_val = x[col_idx] */
    vmovsd  (%r9,%r14,8), %xmm2
    /* product = val_j * x_val */
    vmulsd  %xmm2, %xmm1, %xmm1
    /* sum += product */
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r13
    decq    %r12
    jne     .Linner_loop

    /* y[i] = sum */
    vmovsd  %xmm0, (%r10,%rbx,8)

.Lnext_row:
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .Lrow_loop

.Lend:
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret

.Lzero_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx,8)
    jmp     .Lnext_row

    .cfi_endproc
.size spmv, .-spmv
