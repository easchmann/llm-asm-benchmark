/* spmv: y = M x, CSR sparse matrix M (x86-64, System V AMD64, AVX2)
 *
 * Arguments (System V AMD64):
 *   rdi = nrows
 *   rsi = ncols   (unused: col indices are contractually in range)
 *   rdx = rowptr  (nrows+1 longs)
 *   rcx = col     (nnz longs)
 *   r8  = val     (nnz doubles)
 *   r9  = x       (ncols doubles)
 *   y   = 7th argument, passed on the stack: [rsp+8] at entry
 *
 * Internal register allocation:
 *   rbx = i (row index, callee-saved)
 *   r13 = start of current row (rolling, callee-saved)
 *   r15 = y base pointer (callee-saved)
 *   r10 = j (current nonzero index), indexes col and val
 *   r11 = end of current row (rowptr[i+1])
 *   rsi = remaining length of current row
 *   rax = scratch (one column index for the scalar tail)
 *   ymm0 = 4-lane accumulator (lane 0 also absorbs the scalar tail)
 *   ymm1 = four 64-bit column indices (gather index vector)
 *   ymm2 = gather mask (all-ones; MUST be rebuilt before each gather,
 *          because vgatherqpd zeroes its mask operand)
 *   ymm3 = gathered x values, then products
 *   ymm4 = four val elements (vector loop) / scalar temp (tail)
 *   xmm1 = horizontal-reduction temp
 *
 * Fix vs. previous version: the operands of vgatherqpd were reversed.
 * AT&T order is `vgatherqpd <mask>, (base, idxvec, scale), <dest>`,
 * i.e. Intel's `VGATHERQPD dest, mem, mask` with the register operands
 * swapped.  The old code gathered into the mask register using a
 * garbage mask; the real destination stayed zero, so every 4-wide
 * block contributed 0.0 to the sum.
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %r13
    pushq   %r15
    movq    32(%rsp), %r15          /* y: 8 (ret addr) + 24 (3 pushes) */

    xorl    %ebx, %ebx              /* i = 0 */
    movq    (%rdx), %r13            /* start = rowptr[0] (nrows >= 1) */

.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone                  /* exit when i >= nrows */

    movq    8(%rdx,%rbx,8), %r11    /* end = rowptr[i+1] */
    movq    %r11, %rsi
    subq    %r13, %rsi              /* len = end - start (0 for empty rows) */
    movq    %r13, %r10              /* j = start */
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc = (0.0, 0.0, 0.0, 0.0) */

    /* vector inner loop: 4 nonzeros per iteration, while len >= 4 */
.Lvec_loop:
    cmpq    $4, %rsi
    jb      .Lreduce
    vmovdqu (%rcx,%r10,8), %ymm1    /* col[j..j+3] (64-bit indices) */
    vpcmpeqd %ymm2, %ymm2, %ymm2    /* all-ones mask (gather zeroes it) */
    vgatherqpd %ymm2, (%r9,%ymm1,8), %ymm3  /* ymm3 = x[col[j..j+3]] */
    vmovupd (%r8,%r10,8), %ymm4     /* val[j..j+3] */
    vmulpd  %ymm4, %ymm3, %ymm3     /* val * x */
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    subq    $4, %rsi
    jmp     .Lvec_loop

    /* horizontal reduction of ymm0 into xmm0 lane 0.  This must run
     * BEFORE the scalar tail: VEX scalar ops (vaddsd) zero the
     * destination's upper 128 bits, which would destroy lanes 2-3. */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = (a2, a3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = (a0+a2, a1+a3) */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1.lo = a1+a3 */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0.lo = a0+a1+a2+a3 */

    /* scalar tail: len % 4 elements (or the whole row if len < 4);
     * accumulating into xmm0 lane 0 keeps lanes 1-3 irrelevant */
.Ltail_loop:
    testq   %rsi, %rsi
    je      .Lstore
    movq    (%rcx,%r10,8), %rax     /* c = col[j] */
    vmovsd  (%r8,%r10,8), %xmm4     /* v = val[j] */
    vmulsd  (%r9,%rax,8), %xmm4, %xmm4  /* v * x[c] */
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r10
    decq    %rsi
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%r15,%rbx,8)    /* y[i] = row dot product */
    movq    %r11, %r13              /* next row's start = this row's end */
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r13
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
