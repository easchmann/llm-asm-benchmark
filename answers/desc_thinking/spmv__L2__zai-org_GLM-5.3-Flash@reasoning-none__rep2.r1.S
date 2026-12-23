# =============================================================================
# spmv.S - sparse matrix-vector product  y = M * x  for a CSR matrix.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
#   rdi = nrows          rsi = ncols (not needed by the algorithm)
#   rdx = rowptr         rcx = col          r8  = val
#   r9  = x              8(%rsp) = y  (7th argument, on the stack)
#
# Row i:  y[i] = sum_{k in [rowptr[i], rowptr[i+1])}  val[k] * x[col[k]]
#
# Only plain SSE2 instructions are used.  SSE2 is part of the mandatory
# x86-64 baseline, so this cannot hit an unsupported-instruction fault
# (an earlier AVX2/gather version of this code died with SIGILL on a
# host that does not implement those extensions).
#
# Strategy:
#   - The rows occupy consecutive ranges of col/val, so one running
#     cursor (plus the running element index k, which equals
#     rowptr[i] at the top of each row) is enough.
#   - The bulk of a row is processed 4 nonzeros at a time: the two
#     x[] values of a pair are merged into one XMM register with
#     movsd/movhpd, multiplied by the unaligned val pair and added
#     into one of two independent 2-lane partial sums (xmm0 / xmm5).
#   - The leftover 2 nonzeros use the same pairing; the final 0..1
#     nonzeros are done by a scalar loop.
#   - The two partial sums are combined and folded horizontally, and
#     the total is stored to y[i] (an empty row simply stores 0.0).
# =============================================================================

        .text
        .globl          spmv
        .type           spmv, @function
        .p2align        4
spmv:
        movq            8(%rsp), %rsi           /* %rsi = y (7th argument)   */

        testq           %rdi, %rdi              /* nrows == 0 -> done        */
        jz              .Ldone

        movq            (%rdx), %rax            /* %rax = k = rowptr[0]      */
        leaq            (%rcx,%rax,8), %rcx     /* col cursor = col + k      */
        leaq            (%r8,%rax,8), %r8       /* val cursor = val + k      */

/* ---- row loop ----
   Entry invariant:
     %rax = k == rowptr[i],  %rcx = col + k,  %r8 = val + k,
     %rdx = &rowptr[i],      %rsi = &y[i],    %rdi = rows left, %r9 = x.  */
        .p2align        4
.Lrow:
        movq            8(%rdx), %r10           /* %r10 = end = rowptr[i+1]  */
        addq            $8, %rdx                /* rowptr -> next entry      */
        pxor            %xmm0, %xmm0            /* partial sum A = {0,0}     */
        pxor            %xmm5, %xmm5            /* partial sum B = {0,0}     */

/* ---- bulk: 4 nonzeros per iteration --------------------------------------- */
        .p2align        4
.Lblock4:
        movq            %r10, %r11
        subq            %rax, %r11              /* %r11 = end - k            */
        cmpq            $4, %r11
        jb              .Lblock2                /* fewer than 4 left         */

        movq            0(%rcx), %r11           /* c0 = col[k]               */
        movsd           (%r9,%r11,8), %xmm1     /* {x[c0], 0}                */
        movq            8(%rcx), %r11           /* c1 = col[k+1]             */
        movhpd          (%r9,%r11,8), %xmm1     /* {x[c0], x[c1]}            */
        movupd          0(%r8), %xmm2           /* {v0, v1}                  */
        mulpd           %xmm2, %xmm1            /* {v0*x[c0], v1*x[c1]}      */
        addpd           %xmm1, %xmm0            /* A += products             */

        movq            16(%rcx), %r11          /* c2 = col[k+2]             */
        movsd           (%r9,%r11,8), %xmm3     /* {x[c2], 0}                */
        movq            24(%rcx), %r11          /* c3 = col[k+3]             */
        movhpd          (%r9,%r11,8), %xmm3     /* {x[c2], x[c3]}            */
        movupd          16(%r8), %xmm2          /* {v2, v3}                  */
        mulpd           %xmm2, %xmm3
        addpd           %xmm3, %xmm5            /* B += products             */

        addq            $32, %rcx
        addq            $32, %r8
        addq            $4, %rax
        jmp             .Lblock4

/* ---- final pair (end - k is 2 or 3) ---------------------------------------- */
        .p2align        4
.Lblock2:
        cmpq            $2, %r11
        jb              .Ltail

        movq            0(%rcx), %r11           /* c0 = col[k]               */
        movsd           (%r9,%r11,8), %xmm1     /* {x[c0], 0}                */
        movq            8(%rcx), %r11           /* c1 = col[k+1]             */
        movhpd          (%r9,%r11,8), %xmm1     /* {x[c0], x[c1]}            */
        movupd          0(%r8), %xmm2           /* {v0, v1}                  */
        mulpd           %xmm2, %xmm1
        addpd           %xmm1, %xmm0            /* A += products             */

        addq            $16, %rcx
        addq            $16, %r8
        addq            $2, %rax

/* ---- 0 or 1 nonzero left: scalar loop -------------------------------------- */
        .p2align        4
.Ltail:
        cmpq            %r10, %rax              /* k >= end -> row complete  */
        jae             .Lstore
        movq            (%rcx), %r11            /* c = col[k]                */
        movsd           (%r8), %xmm1            /* v = val[k]                */
        mulsd           (%r9,%r11,8), %xmm1     /* v * x[c]                  */
        addsd           %xmm1, %xmm0            /* A.lane0 += product        */
        addq            $8, %rcx
        addq            $8, %r8
        addq            $1, %rax
        jmp             .Ltail

/* ---- horizontal reduction, store y[i], next row ---------------------------- */
        .p2align        4
.Lstore:
        addpd           %xmm5, %xmm0            /* A = A + B                 */
        movhlps         %xmm0, %xmm1            /* xmm1.lane0 = A.lane1      */
        addsd           %xmm0, %xmm1            /* total = A.lane0 + A.lane1 */
        movsd           %xmm1, (%rsi)           /* y[i] = total              */
        addq            $8, %rsi
        decq            %rdi
        jnz             .Lrow

.Ldone:
        ret
        .size           spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
