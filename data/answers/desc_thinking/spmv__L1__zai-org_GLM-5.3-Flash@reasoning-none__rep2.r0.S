/* ============================================================================
 *  spmv — compressed sparse row (CSR) matrix-vector multiply
 *
 *      void spmv(long nrows, long ncols,
 *                const long *rowptr, const long *col,
 *                const double *val, const double *x, double *y)
 *
 *      y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1} val[k] * x[col[k]]
 *
 *  x86-64, GNU assembler (AT&T syntax), System V AMD64 calling convention.
 *
 *  Arguments:
 *      rdi = nrows      rsi = ncols (not needed for the arithmetic)
 *      rdx = rowptr     rcx = col   r8 = val   r9 = x
 *      y   = 7th argument, passed on the stack (8(%rsp) at entry)
 *
 *  Method:
 *      Consecutive CSR rows are contiguous, so the col/val streams are walked
 *      once with monotonically advancing cursors (the row limit is
 *      val_base + rowptr[i+1]*8).  Blocks of 8 and 4 pending nonzeros are
 *      processed with AVX2 double gathers (VGATHERQPD indexes x with the
 *      64-bit column indices) and vector multiply/add; the final 1..3
 *      nonzeros of a row are handled serially.  Empty rows immediately store
 *      +0.0.  The row sum is the 4-lane vector sum plus the serial tail sum.
 *      Uses only SSE2/AVX/AVX2 encodings (no AVX-512, no FMA3).
 * ========================================================================== */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function

spmv:
        /* callee-saved registers used below */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register map */
        movq    56(%rsp), %rbx          /* rbx = y (first stack argument)     */
        movq    %rdi,     %rbp          /* rbp = rows remaining               */
        movq    %rdx,     %r12          /* r12 -> rowptr, advances every row  */
        movq    %rcx,     %r13          /* r13 -> col,   advances over nonzeros */
        movq    %r8,      %r14          /* r14 -> val,   advances over nonzeros */
        movq    %r8,      %rsi          /* rsi = val base (for per-row limits) */
        movq    %r9,      %r15          /* r15 = x                            */

        vpcmpeqd %ymm4, %ymm4, %ymm4     /* ymm4 = constant: all-ones mask     */

        testq   %rbp, %rbp              /* defensive: nrows == 0 -> nothing   */
        je      .Ldone

        .p2align 4
.Lnext_row:                             /* ---------------- one row ------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0  : vector accumulator          */
        vxorpd  %ymm9, %ymm9, %ymm9     /* ymm9  : second vector accumulator   */
        vxorps  %xmm10, %xmm10, %xmm10  /* xmm10 : serial accumulator (tail)   */

        movq    8(%r12), %rax           /* rax = rowptr[i+1]                   */
        addq    $8, %r12                /* advance rowptr cursor               */
        leaq    (%rsi,%rax,8), %rcx     /* rcx = val + rowptr[i+1]*8 = first
                                           byte after this row's nonzeros     */

        .p2align 4
.Lvec8:                                 /* ---------- blocks of 8 nonzeros ---- */
        leaq    64(%r14), %rax          /* 8 or more elements pending?         */
        cmpq    %rcx, %rax
        ja      .Lvec4

        vmovdqu (%r13), %ymm1           /* col[k] .. col[k+3] (longs)          */
        vmovupd (%r14), %ymm5           /* val[k] .. val[k+3]                  */
        vmovaps %ymm4, %ymm3            /* fresh all-ones mask (gather zeroes it) */
        vgatherqpd %ymm3, (%r15,%ymm1,8), %ymm7   /* ymm7 = x[col[k]..col[k+3]] */
        vmulpd  %ymm5, %ymm7, %ymm7     /* products                            */
        vaddpd  %ymm7, %ymm0, %ymm0     /* accumulate                          */

        vmovdqu 32(%r13), %ymm2         /* col[k+4] .. col[k+7]                */
        vmovupd 32(%r14), %ymm6         /* val[k+4] .. val[k+7]                */
        addq    $64, %r13
        addq    $64, %r14
        vmovaps %ymm4, %ymm3
        vgatherqpd %ymm3, (%r15,%ymm2,8), %ymm8
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm9, %ymm9     /* second accumulator                  */
        jmp     .Lvec8

        .p2align 4
.Lvec4:                                 /* ---------- blocks of 4 nonzeros ---- */
        leaq    32(%r14), %rax          /* 4 or more elements pending?         */
        cmpq    %rcx, %rax
        ja      .Lscalar

        vmovdqu (%r13), %ymm1
        vmovupd (%r14), %ymm5
        addq    $32, %r13
        addq    $32, %r14
        vmovaps %ymm4, %ymm3
        vgatherqpd %ymm3, (%r15,%ymm1,8), %ymm7
        vmulpd  %ymm5, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        jmp     .Lvec4

        .p2align 4
.Lscalar:                               /* ---------- remaining 0..3 elements -- */
        cmpq    %rcx, %r14              /* whole row consumed?                 */
        jae     .Lstore
        movq    (%r13), %rax            /* col[k]                              */
        vmovsd  (%r15,%rax,8), %xmm1    /* x[col[k]]                           */
        vmovsd  (%r14), %xmm2           /* val[k]                              */
        vmulsd  %xmm1, %xmm2, %xmm2     /* val[k] * x[col[k]]                  */
        vaddsd  %xmm2, %xmm10, %xmm10   /* serial accumulate                   */
        addq    $8, %r13
        addq    $8, %r14
        jmp     .Lscalar

        .p2align 4
.Lstore:                                /* ---------- horizontal sum, store --- */
        vaddpd  %ymm9, %ymm0, %ymm0     /* merge the two vector accumulators   */
        vextractf128 $1, %ymm0, %xmm1   /* lanes 2,3                           */
        vaddpd  %xmm1, %xmm0, %xmm0     /* { p0+p2 , p1+p3 }                   */
        vpermilpd $1, %xmm0, %xmm1      /* upper pair into low lane            */
        vaddsd  %xmm1, %xmm0, %xmm0     /* sum of the 4 lanes                  */
        vaddsd  %xmm10, %xmm0, %xmm0    /* add serial tail sum                 */
        vmovsd  %xmm0, (%rbx)           /* y[i]                                */
        addq    $8, %rbx

        decq    %rbp
        jne     .Lnext_row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
