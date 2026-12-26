/* call-id: 525547 */
/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * SysV AMD64 argument registers:
 *   rdi = nrows
 *   rsi = ncols   (unused in the computation itself)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = 7th arg, passed on the stack at [rsp+8] (return address at [rsp+0])
 *         (but after pushing callee-saved regs, offset changes)
 */

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* After 3 pushes, return address is at rsp+24, 7th arg at rsp+32 */
    movq    32(%rsp), %r10      /* r10 = y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11          /* r11 = i = 0 */
    movq    (%rdx), %r12        /* r12 = rowptr[0] = start of current row */

.Lrow_loop:
    cmpq    %rdi, %r11
    jge     .Ldone

    movq    8(%rdx,%r11,8), %r13   /* r13 = rowptr[i+1] = end of current row */

    vxorpd  %xmm0, %xmm0, %xmm0    /* accumulator */

    movq    %r12, %r14             /* k = start */

.Lnz_loop:
    cmpq    %r13, %r14
    jge     .Lnz_done

    movq    (%rcx,%r14,8), %rax    /* col[k] */
    vmovsd  (%r8,%r14,8), %xmm1    /* val[k] */
    vmovsd  (%r9,%rax,8), %xmm2    /* x[col[k]] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r14
    jmp     .Lnz_loop

.Lnz_done:
    vmovsd  %xmm0, (%r10,%r11,8)

    movq    %r13, %r12             /* next row's start = this row's end */
    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size spmv, .-spmv
