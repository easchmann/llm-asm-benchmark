# x86-64 (System V, GNU assembler, AT&T syntax) implementation of
#
#   void mvt(long n, double *x1, double *x2,
#            const double *y_1, const double *y_2, const double *A);
#
# which computes
#   x1 = x1 + A   * y_1
#   x2 = x2 + A^T * y_2
#
# A is n x n stored row-major (element (i,j) = A[i*n + j]), all arrays hold
# doubles (element stride 8 bytes, row stride 8*n bytes).  Nothing is called;
# AVX (256-bit) is used for the bulk work and scalar VEX-SSE2 for leftovers.
# All vector accesses use the unaligned forms (vmovupd), since only 8-byte
# alignment of the arrays can be assumed.

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4,,15
mvt:
        pushq   %rbx
        movq    %r9, %rbx               /* rbx = base of A (kept for whole call)  */
        leaq    (,%rdi,8), %r11         /* r11 = row stride of A in bytes = 8*n   */

        testq   %rdi, %rdi              /* n <= 0 -> nothing to do               */
        jle     .Ldone

        # -----------------------------------------------------------------
        # Pass 1:  x1 += A * y_1   (dot product of every row of A with y_1)
        #
        #   rdi = n (constant), rbx = A base, r11 = 8*n,
        #   rdx = x2 base and r8 = y_2 are NOT touched during this pass.
        #   rax = rows left, rsi = x1 cursor, rcx = y_1 cursor,
        #   r9  = A cursor (advances exactly one row per outer iteration),
        #   r10 = columns left in the current row.
        # -----------------------------------------------------------------
        movq    %rdi, %rax              /* rows left                            */

.Lp1_row:
        movq    %rdi, %r10              /* columns of this row                  */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0 (4 doubles)            */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 (4 doubles)            */

        cmpq    $8, %r10                /* need a full 8-column group?          */
        jb      .Lp1_tail

        .p2align 4
.Lp1_vec:                               /* 8 columns per iteration              */
        vmovupd (%rcx), %ymm2           /* y_1[j .. j+3]                        */
        vmovupd 32(%rcx), %ymm3         /* y_1[j+4 .. j+7]                      */
        vmulpd  (%r9), %ymm2, %ymm2     /* A[i,j .. j+3] * y_1[j .. j+3]        */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  32(%r9), %ymm3, %ymm3   /* A[i,j+4 .. j+7] * y_1[j+4 .. j+7]    */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rcx
        addq    $64, %r9
        subq    $8, %r10
        cmpq    $8, %r10
        jae     .Lp1_vec

        # horizontal reduction: sum of the 8 lanes -> low lane of xmm0
        vaddpd    %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd    %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1      /* [b, a]                               */
        vaddsd    %xmm1, %xmm0, %xmm0   /* a + b                                */

.Lp1_tail:                              /* 0..7 remaining columns, one by one   */
        testq   %r10, %r10
        jz      .Lp1_rowdone
.Lp1_tail_loop:
        vmovsd  (%rcx), %xmm4
        vmulsd  (%r9), %xmm4, %xmm4     /* A[i,j] * y_1[j]                      */
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r10
        jnz     .Lp1_tail_loop

.Lp1_rowdone:
        vaddsd  (%rsi), %xmm0, %xmm0    /* x1[i] += row sum                     */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi                /* next x1 element                      */
        subq    %r11, %rcx              /* rewind y_1 cursor (exactly 8*n used) */
        decq    %rax
        jnz     .Lp1_row
        # r9 already points at the first element of the next row of A

        # -----------------------------------------------------------------
        # Pass 2:  x2 += A^T * y_2   (axpy along each row of A)
        #   x2[i] += A[j,i] * y_2[j]  for every i, for every row j of A.
        #   rdi = n, rdx = x2 base, r8 = y_2 cursor (advances one element/row),
        #   r9  = A row cursor, rsi = x2 cursor (reset each row),
        #   r10 = columns left in the current row.
        # -----------------------------------------------------------------
        movq    %rbx, %r9               /* start of A                           */
        movq    %rdi, %rax              /* rows left                            */

.Lp2_row:
        movq    %rdi, %r10              /* columns of this row                  */
        movq    %rdx, %rsi              /* x2 cursor, back to x2[0]             */
        vbroadcastsd (%r8), %ymm3       /* ymm3 = y_2[j] in all 4 lanes         */

        cmpq    $8, %r10                /* full 8-column group?                 */
        jb      .Lp2_half

        .p2align 4
.Lp2_vec:                               /* 8 columns per iteration              */
        vmovupd (%r9), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1     /* A[j,i .. i+3] * y_2[j]               */
        vmovupd (%rsi), %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        vmovupd 32(%r9), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1     /* A[j,i+4 .. i+7] * y_2[j]             */
        vmovupd 32(%rsi), %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, 32(%rsi)
        addq    $64, %r9
        addq    $64, %rsi
        subq    $8, %r10
        cmpq    $8, %r10
        jae     .Lp2_vec

.Lp2_half:                              /* one extra 4-column group if 4..7 left*/
        cmpq    $4, %r10
        jb      .Lp2_scal
        vmovupd (%r9), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%rsi), %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %r9
        addq    $32, %rsi
        subq    $4, %r10

.Lp2_scal:                              /* 0..3 remaining columns               */
        testq   %r10, %r10
        jz      .Lp2_rowdone
.Lp2_scal_loop:
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0     /* A[j,i] * y_2[j]                      */
        vaddsd  (%rsi), %xmm0, %xmm0    /* x2[i] += ...                         */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %r9
        addq    $8, %rsi
        decq    %r10
        jnz     .Lp2_scal_loop

.Lp2_rowdone:
        addq    $8, %r8                 /* next element of y_2                  */
        decq    %rax
        jnz     .Lp2_row
        # r9 has advanced exactly 8*n bytes per row and points at the next row

.Ldone:
        vzeroupper
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
