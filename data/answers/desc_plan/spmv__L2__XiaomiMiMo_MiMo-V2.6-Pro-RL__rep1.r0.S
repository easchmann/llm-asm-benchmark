/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]   (0.0 for an empty row)
 *
 * System V AMD64 ABI:
 *   %rdi = nrows   %rsi = ncols   %rdx = rowptr   %rcx = col
 *   %r8  = val     %r9  = x       8(%rsp) = y     (7th argument is on the stack)
 *
 * Register map:
 *   %rbx          = y                     (callee saved, pushed in prologue)
 *   %rdi          = nrows                 (never modified)
 *   %rdx,%rcx,%r8,%r9 = rowptr, col, val, x   (never modified)
 *   %rax          = row index i
 *   %rsi          = element index k       (rowptr[i] .. rowptr[i+1]-1)
 *   %r10          = k_end = rowptr[i+1]
 *   %r11          = scratch (column index / loop bound test)
 *   %xmm0..%xmm3  = four independent accumulation chains of the row sum
 *   %xmm4         = scratch: current product
 *
 * Memory layout: rowptr, col and x/y are 8-byte elements (long or double),
 * val is 8-byte doubles, so every index is scaled by 8.
 *
 * Inner loop: the x elements of a row are reached through the column indices
 * in col[], i.e. the loads from x are scattered and cannot be done with a
 * contiguous vector load.  The vectorised alternative is an AVX2 gather
 * (vgatherqpd, since the indices are 64-bit), but gathers are microcoded and
 * typically slower than a plain unrolled scalar loop on CPUs with two load
 * ports.  Therefore the row body is unrolled by 4 with four independent
 * double chains (which removes the 4-cycle serial dependency of a single sum),
 * and the remaining (k_end-k) mod 4 elements go through a scalar tail.  Only
 * VEX-encoded SSE2/AVX scalar double instructions are used; no FMA (FMA3 is a
 * separate CPUID feature, not implied by AVX2), no x87, no calls.
 *
 * All bound tests are done with k < k_end (unsigned) *before* the fields are
 * fetched, so col[] and val[] are never read outside [rowptr[i], rowptr[i+1]).
 * Empty rows store +0.0 (all accumulators are explicitly zeroed).
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx                      /* only callee-saved register used  */
        movq    16(%rsp), %rbx            /* y = 7th argument                 */

        xorl    %eax, %eax                /* i = 0                            */

        .p2align 4
.Lrow_loop:
        cmpq    %rdi, %rax
        jae     .Ldone                    /* i >= nrows -> finished           */

        movq    (%rdx,%rax,8), %rsi       /* k     = rowptr[i]                */
        movq    8(%rdx,%rax,8), %r10      /* k_end = rowptr[i+1]              */

        /* zero the four accumulation chains of this row (+0.0 on empty rows) */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        /* enter the 4-fold loop only if the row has at least 4 nonzeros */
        leaq    4(%rsi), %r11
        cmpq    %r10, %r11
        ja      .Ltail

        .p2align 4
.Lquad_loop:
        /* k+0 */
        movq    (%rcx,%rsi,8), %r11               /* c = col[k]              */
        vmovsd  (%r8,%rsi,8), %xmm4               /* v = val[k]              */
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4        /* v * x[c]                */
        vaddsd  %xmm4, %xmm0, %xmm0
        /* k+1 */
        movq    8(%rcx,%rsi,8), %r11
        vmovsd  8(%r8,%rsi,8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        /* k+2 */
        movq    16(%rcx,%rsi,8), %r11
        vmovsd  16(%r8,%rsi,8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        /* k+3 */
        movq    24(%rcx,%rsi,8), %r11
        vmovsd  24(%r8,%rsi,8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $4, %rsi                          /* k += 4                   */
        leaq    4(%rsi), %r11                     /* test: k+4 <= k_end       */
        cmpq    %r10, %r11
        jbe     .Lquad_loop

        .p2align 4
.Ltail:
        /* remaining 0..3 elements (also the whole body for short rows) */
        cmpq    %r10, %rsi
        jae     .Lreduce
.Ltail_loop:
        movq    (%rcx,%rsi,8), %r11
        vmovsd  (%r8,%rsi,8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        incq    %rsi
        cmpq    %r10, %rsi
        jb      .Ltail_loop

.Lreduce:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%rax,8)              /* y[i] = row sum           */
        incq    %rax
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
