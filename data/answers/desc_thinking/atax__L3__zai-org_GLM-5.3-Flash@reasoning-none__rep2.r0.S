/* ============================================================================
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes y = A^T * (A * x) for an m x n row-major matrix A:
 *   tmp[i] = sum_j A[i*n+j] * x[j]      (i = 0 .. m-1)      (tmp = A*x)
 *   y[j]   = sum_i A[i*n+j] * tmp[i]    (j = 0 .. n-1)      (y   = A^T*tmp)
 *
 * System V AMD64 (Linux), GNU assembler, AT&T syntax.  Leaf function:
 * makes no calls.  Uses AVX / AVX2 only (no FMA3, no AVX-512).
 *
 * Entry:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 * Callee-saved registers used: r12, r13 (saved and restored).
 * ========================================================================== */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4

atax:
        pushq   %r12
        pushq   %r13

        movq    %rcx, %r12              /* keep base of x across the rows */

/* ------------------------------------------------------------------ *
 * Phase 1:  tmp[i] = dot-product of row i of A with x                 *
 *   rdi = m, rsi = n, rdx = A, r9 = tmp, r10 = i                      *
 *   rax walks the row of A, rcx walks x; ymm0/ymm6 vector partial     *
 *   sums, xmm3 accumulates the scalar tail.                           *
 * ------------------------------------------------------------------ */
        xorl    %r10d, %r10d            /* i = 0                          */
.Lrow:
        movq    %r10, %rax
        imulq   %rsi, %rax              /* rax = i*n                      */
        leaq    (%rdx,%rax,8), %rax     /* rax = &A[i*n]                  */
        movq    %rsi, %r11
        andq    $-8, %r11               /* n rounded down to mult. of 8   */
        leaq    (%rax,%r11,8), %r11     /* end of vector part of the row  */
        movq    %r12, %rcx              /* rcx = x                        */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm6, %ymm6, %ymm6
.Ldot_vec:
        cmpq    %r11, %rax
        jae     .Ldot_scalar
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd 32(%rax), %ymm3
        vmovupd 32(%rcx), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm6, %ymm6
        addq    $64, %rax
        addq    $64, %rcx
        jmp     .Ldot_vec
.Ldot_scalar:
        vxorpd  %xmm3, %xmm3, %xmm3     /* scalar tail accumulator        */
        movq    %rsi, %r11
        andq    $7, %r11                /* n mod 8 elements left          */
        jz      .Ldot_hsum
.Ldot_scalar_loop:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r11
        jnz     .Ldot_scalar_loop
.Ldot_hsum:
        vaddpd  %ymm6, %ymm0, %ymm0     /* merge the two accumulators     */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%r10,8)     /* tmp[i] = result                */
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow                   /* while (i < m)                  */

/* ------------------------------------------------------------------ *
 * Phase 2:  y = A^T * tmp, computed as y += A[i][:]*tmp[i] per row    *
 *   (A traversed contiguously; y must be zeroed first since it is     *
 *   output-only).                                                     *
 *   rdi = m, r8 = y, r9 walks tmp, rax walks the A row, rcx walks y,  *
 *   r11 walks row bases, r12 = 8n, r13 = vector bytes per row,        *
 *   r10 = tail count (n mod 8), ymm4 = broadcast tmp[i].              *
 * ------------------------------------------------------------------ */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = 8*n (row stride, bytes)  */
        movq    %r12, %r13
        andq    $-64, %r13              /* r13 = vector-part bytes        */
        movq    %rsi, %r10
        andq    $7, %r10                /* r10 = scalar tail count        */
        movq    %rdx, %r11              /* r11 = walking row pointer      */

        /* zero y[0 .. n-1] */
        movq    %r8, %rcx
        leaq    (%r8,%r13), %rdx        /* end of the vector part         */
        vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
        cmpq    %rdx, %rcx
        jae     .Lzero_tail
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm0, 32(%rcx)
        addq    $64, %rcx
        jmp     .Lzero_vec
.Lzero_tail:
        movq    %r10, %rdx
        testq   %rdx, %rdx
        jz      .Lzero_end
.Lzero_loop:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lzero_loop
.Lzero_end:

.Ly_loop:                               /* for each row: y += A[i][:]*tmp[i] */
        movq    %r11, %rax              /* rax = &A[i*n]                  */
        addq    %r12, %r11              /* advance the row walker         */
        movq    %r8, %rcx               /* rcx = y                        */
        vbroadcastsd (%r9), %ymm4       /* all lanes = tmp[i]             */
        addq    $8, %r9                 /* next tmp element               */
        leaq    (%rax,%r13), %rdx       /* end of vector part of the row  */
.Ly_vec:
        cmpq    %rdx, %rax
        jae     .Ly_scalar
        vmovupd (%rcx), %ymm0
        vmovupd (%rax), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        vmovupd 32(%rcx), %ymm5
        vmovupd 32(%rax), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd %ymm5, 32(%rcx)
        addq    $64, %rax
        addq    $64, %rcx
        jmp     .Ly_vec
.Ly_scalar:
        testq   %r10, %r10
        jz      .Ly_next
        movq    %r10, %rdx
.Ly_scalar_loop:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  (%rcx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Ly_scalar_loop
.Ly_next:
        decq    %rdi
        jnz     .Ly_loop                /* while (--m)                    */

        popq    %r13
        popq    %r12
        ret

        .size   atax, .-atax
