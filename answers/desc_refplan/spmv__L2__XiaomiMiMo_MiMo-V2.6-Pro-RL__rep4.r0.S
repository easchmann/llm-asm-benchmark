/*
 * spmv: y = M *x for an nrows x ncols matrix M in CSR format.
 *
 * System V AMD64 ABI argument registers:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, and y is on the stack at 8(%rsp).
 *
 * The stack is never modified, so 8(%rsp) stays the address of the
 * seventh argument; it is loaded into r10 once at entry.
 *
 * The inner loop is scalar because the column indices are irregular.
 * Separate vmulsd/vaddsd are used (no FMA) so the accumulation is the
 * same round-for-round as the plain sequential double sum in C.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           /* r10 = y (output array) */

.Lrow:
        testq   %rdi, %rdi              /* while (nrows remaining > 0) */
        jle     .Ldone

        movq    (%rdx), %rax            /*   rax = k      = rowptr[i]   */
        movq    8(%rdx), %rsi           /*   rsi = end    = rowptr[i+1] */
        vxorpd  %xmm0, %xmm0, %xmm0     /*   sum = 0.0                  */

        cmpq    %rsi, %rax              /*   empty row? */
        jge     .Lstore

.Lnz:
        movq    (%rcx,%rax,8), %r11     /*     c  = col[k]              */
        vmovsd  (%r9,%r11,8), %xmm1     /*     t  = x[c]                */
        vmulsd  (%r8,%rax,8), %xmm1, %xmm1  /* t = val[k] * x[c]       */
        vaddsd  %xmm1, %xmm0, %xmm0     /*     sum += t                 */
        incq    %rax                    /*     k++                      */
        cmpq    %rsi, %rax
        jl      .Lnz

.Lstore:
        vmovsd  %xmm0, (%r10)           /*   y[i] = sum                 */
        addq    $8, %rdx                /*   &rowptr[i+1]               */
        addq    $8, %r10                /*   &y[i+1]                    */
        decq    %rdi                    /*   one row done               */
        jmp     .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
