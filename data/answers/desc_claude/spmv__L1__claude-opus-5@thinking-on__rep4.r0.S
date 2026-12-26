/* CSR sparse matrix-vector multiply
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * SysV AMD64:
 *   rdi = nrows
 *   rsi = ncols        (unused)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   8(%rsp) = y        (at function entry)
 *
 * Uses only AVX (VEX.128) instructions, no FMA, no AVX-512.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        movq    40(%rsp), %r10          /* y : 8 + 4*8 */

        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %r11d, %r11d            /* i = 0 */

        .p2align 4
.Lrow:
        movq    (%rdx,%r11,8), %rax     /* k   = rowptr[i]     */
        movq    8(%rdx,%r11,8), %r12    /* end = rowptr[i+1]   */

        vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 (packed) */
        vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 (packed) */

        leaq    -3(%r12), %r13          /* end - 3 */
        cmpq    %r13, %rax
        jge     .Lreduce                /* fewer than 4 nonzeros left */

        .p2align 4
.Lvec:
        movq    (%rcx,%rax,8), %rbx     /* col[k+0] */
        movq    8(%rcx,%rax,8), %rbp    /* col[k+1] */
        vmovsd  (%r9,%rbx,8), %xmm2
        vmovhpd (%r9,%rbp,8), %xmm2, %xmm2

        movq    16(%rcx,%rax,8), %rbx   /* col[k+2] */
        movq    24(%rcx,%rax,8), %rbp   /* col[k+3] */
        vmovsd  (%r9,%rbx,8), %xmm3
        vmovhpd (%r9,%rbp,8), %xmm3, %xmm3

        vmulpd  (%r8,%rax,8), %xmm2, %xmm2
        vmulpd  16(%r8,%rax,8), %xmm3, %xmm3

        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm1, %xmm1

        addq    $4, %rax
        cmpq    %r13, %rax
        jl      .Lvec

.Lreduce:
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* scalar accumulator in xmm0 */

        cmpq    %r12, %rax
        jge     .Lstore

        .p2align 4
.Ltail:
        movq    (%rcx,%rax,8), %rbx
        vmovsd  (%r9,%rbx,8), %xmm2
        vmulsd  (%r8,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %r12, %rax
        jl      .Ltail

.Lstore:
        vmovsd  %xmm0, (%r10,%r11,8)

        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lrow

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
