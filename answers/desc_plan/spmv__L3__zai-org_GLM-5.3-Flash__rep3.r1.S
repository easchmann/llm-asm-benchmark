/*
 * spmv - CSR sparse matrix-vector multiply: y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * AVX instructions only (no AVX-512, no callees, no stack frame).
 *
 * Design notes:
 *  - The previous gather-based 4-wide version produced wrong results; the
 *    64-bit index -> dword pack (vpshufd/vpunpcklqdq) feeding vgatherdpd
 *    and the 4-lane horizontal reduce were the risky pieces. This version
 *    drops the gather entirely and uses only elementary instructions.
 *  - CSR entries are contiguous, so the col/val cursors simply advance
 *    from base + 8*rowptr[0] onward; no per-row rebasing is needed.
 *  - Registers used: rdi row counter, rdx rowptr cursor, rcx col cursor,
 *    r8 val cursor, r9 x (constant), r10 per-row count, r11 y cursor,
 *    rax/rsi scratch, xmm0 accumulator, xmm1/xmm2 scratch.
 *    No callee-saved register is touched -> no pushes, y is at 8(%rsp).
 *  - All memory operands are VEX forms, which have no alignment
 *    requirements (SSE2 packed memory operands would require 16B).
 *  - ncols is unused (no bounds checks are required).
 */

    .text
    .globl spmv
    .type spmv, @function
spmv:
    mov     8(%rsp), %r11           /* r11 = y pointer (7th argument)   */

    /* Align the cursors with the first real nonzero (rowptr[0] may in
       principle be nonzero; normally it is 0). */
    mov     (%rdx), %rax            /* rowptr[0]                        */
    lea     (%rcx,%rax,8), %rcx     /* rcx = col  + 8*rowptr[0]         */
    lea     (%r8,%rax,8), %r8       /* r8  = val  + 8*rowptr[0]         */

.Lrow_loop:
    mov     (%rdx), %rax            /* rowStart = rowptr[i]             */
    mov     8(%rdx), %r10           /* rowEnd   = rowptr[i+1]           */
    add     $8, %rdx
    sub     %rax, %r10              /* r10 = n = number of nonzeros     */

    vpxor   %xmm0, %xmm0, %xmm0     /* accumulator = 0 (empty rows -> 0)*/

    /* ---- main loop: two nonzeros per iteration ---- */
.Lvloop:
    cmp     $2, %r10
    jb      .Ltail                  /* while (n >= 2)                   */

    mov     (%rcx), %rax            /* c0                               */
    mov     8(%rcx), %rsi           /* c1                               */
    vmovsd  (%r9,%rax,8), %xmm1     /* x[c0]                            */
    vmovsd  (%r9,%rsi,8), %xmm2     /* x[c1]                            */
    vunpcklpd %xmm2, %xmm1, %xmm1   /* xmm1 = [x[c0], x[c1]]            */
    vmulpd  (%r8), %xmm1, %xmm1     /* xmm1 = [v0*x0, v1*x1]            */
    vaddpd  %xmm1, %xmm0, %xmm0     /* acc +=                           */
    add     $16, %rcx
    add     $16, %r8
    sub     $2, %r10
    jmp     .Lvloop

    /* ---- scalar tail: the last nonzero when n is odd ---- */
.Ltail:
    test    %r10, %r10
    jz      .Lhsum
    mov     (%rcx), %rax            /* column index                     */
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0  /* acc_lo *= x[col]             */
    vaddsd  (%r8), %xmm0, %xmm0     /* acc_lo += val                    */
    add     $8, %rcx
    add     $8, %r8
    dec     %r10
    jmp     .Ltail

    /* ---- finish the row: sum the two accumulator lanes ----
       pct. the shuffle uses the same register as both sources, so its
       operand order cannot matter. The upper lanes of the accumulator
       are always zero when the scalar tail ran alone. */
.Lhsum:
    vshufpd $1, %xmm0, %xmm0, %xmm1     /* xmm1 = lane1            */
    vaddsd  %xmm1, %xmm0, %xmm0         /* lane0 = lane0 + lane1   */
    vmovsd  %xmm0, (%r11)               /* store y[i]              */
    add     $8, %r11

    dec     %rdi
    jnz     .Lrow_loop

    ret
.Lend:
    .size spmv, .Lend - spmv
