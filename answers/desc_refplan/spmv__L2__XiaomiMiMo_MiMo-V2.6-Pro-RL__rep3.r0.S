/*
 * spmv -- sparse matrix-vector product in CSR format
 *
 * Computes y = M*x where M is an nrows x ncols matrix in compressed
 * sparse row format (rowptr, col, val).  Evaluation order of the row
 * sum is the natural order of the nonzeros (k = rowptr[i] .. rowptr[i+1]-1).
 *
 * SysV x86-64 ABI: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 * r8 = val, r9 = x, y is at 8(%rsp).
 * Only caller-saved registers are used, no stack frames / no calls.
 */

        .section .text
        .globl spmv
        .type spmv, @function
        .align 16
spmv:
        movq    8(%rsp), %r10           /* r10 = y (current row)            */

.Lrow_loop:
        testq   %rdi, %rdi              /* nrows remaining                  */
        jle     .Ldone

        movq    (%rdx), %rax            /* k   = rowptr[i]                  */
        movq    8(%rdx), %rsi           /* end = rowptr[i+1]                */
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0.0                        */

        cmpq    %rsi, %rax              /* empty row? k >= end              */
        jge     .Lstore

.Linner:
        movq    (%rcx,%rax,8), %r11     /* j      = col[k]                  */
        vmovsd  (%r9,%r11,8), %xmm1     /* xmm1   = x[j]                    */
        vmulsd  (%r8,%rax,8), %xmm1, %xmm1 /*   = val[k] * x[j]             */
        vaddsd  %xmm1, %xmm0, %xmm0     /* sum   += product                 */
        incq    %rax                    /* k++                              */
        cmpq    %rsi, %rax
        jl      .Linner                 /* while k < end                    */

.Lstore:
        vmovsd  %xmm0, (%r10)           /* y[i] = sum                       */

        addq    $8, %rdx                /* advance rowptr pointer           */
        addq    $8, %r10                /* advance y pointer                */
        decq    %rdi                    /* nrows--                          */
        jmp     .Lrow_loop

.Ldone:
        ret

        .size spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
