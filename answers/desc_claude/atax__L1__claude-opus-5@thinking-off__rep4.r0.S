/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n row-major; x,y have n elements; tmp has m elements.
 */

        .text
        .globl  atax
        .type   atax, @function

atax:
        /* ---- prologue ---- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* sanity: m >= 1, n >= 1 assumed, but be safe */
        testq   %rdi, %rdi
        jle     .Ldone_nozero
        testq   %rsi, %rsi
        jle     .Ldone_nozero

        /* ------------------------------------------------------------
         * Phase 0: zero y[0..n-1]
         * ------------------------------------------------------------ */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %rsi, %rax              /* count */
        xorq    %r10, %r10              /* index */

        movq    %rax, %r11
        andq    $-8, %r11               /* n rounded down to mult of 8 */
        je      .Lzero_tail_head
.Lzero_loop8:
        vmovupd %ymm1, (%r8,%r10,8)
        vmovupd %ymm1, 32(%r8,%r10,8)
        addq    $8, %r10
        cmpq    %r11, %r10
        jb      .Lzero_loop8

.Lzero_tail_head:
        cmpq    %rax, %r10
        jae     .Lzero_done
.Lzero_tail:
        vmovsd  %xmm0, (%r8,%r10,8)
        incq    %r10
        cmpq    %rax, %r10
        jb      .Lzero_tail
.Lzero_done:

        /* ------------------------------------------------------------
         * Register plan for main loops:
         *   rbx = row pointer into A (advances by n*8 each row)
         *   r12 = i (row counter)
         *   r13 = n*8  (row stride in bytes)
         *   r14 = n & -16 (bytes?) -- we keep element counts instead
         *   rsi = n (element count)
         *   rcx = x, r8 = y, r9 = tmp
         * ------------------------------------------------------------ */
        movq    %rdx, %rbx              /* row ptr = A */
        xorq    %r12, %r12              /* i = 0 */
        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = n*8 */

        movq    %rsi, %r14
        andq    $-16, %r14              /* n16 = n & ~15 */
        movq    %rsi, %r15
        andq    $-4, %r15               /* n4  = n & ~3  */

/* ================================================================
 * Row loop
 * ================================================================ */
.Lrow_loop:

        /* ---------------- Phase 1: tmp[i] = sum_j A[i][j]*x[j] ----- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorq    %rax, %rax              /* j = 0 */

        testq   %r14, %r14
        je      .Ldot_mid_head

.Ldot_loop16:
        vmovupd (%rbx,%rax,8), %ymm4
        vmovupd 32(%rbx,%rax,8), %ymm5
        vmovupd 64(%rbx,%rax,8), %ymm6
        vmovupd 96(%rbx,%rax,8), %ymm7

        vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
        vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
        vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
        vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        cmpq    %r14, %rax
        jb      .Ldot_loop16

.Ldot_mid_head:
        /* 4-at-a-time remainder */
        cmpq    %r15, %rax
        jae     .Ldot_reduce
.Ldot_loop4:
        vmovupd (%rbx,%rax,8), %ymm4
        vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Ldot_loop4

.Ldot_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0[0] = partial sum */

        /* scalar tail */
        cmpq    %rsi, %rax
        jae     .Ldot_store
.Ldot_tail:
        vmovsd  (%rbx,%rax,8), %xmm4
        vmulsd  (%rcx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Ldot_tail

.Ldot_store:
        vmovsd  %xmm0, (%r9,%r12,8)     /* tmp[i] = dot */

        /* ---------------- Phase 2: y += A[i][:] * tmp[i] ----------- */
        vbroadcastsd (%r9,%r12,8), %ymm15   /* t = tmp[i] broadcast */

        xorq    %rax, %rax              /* j = 0 */

        testq   %r14, %r14
        je      .Laxpy_mid_head

.Laxpy_loop16:
        vmovupd (%rbx,%rax,8), %ymm4
        vmovupd 32(%rbx,%rax,8), %ymm5
        vmovupd 64(%rbx,%rax,8), %ymm6
        vmovupd 96(%rbx,%rax,8), %ymm7

        vmulpd  %ymm15, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7

        vaddpd  (%r8,%rax,8), %ymm4, %ymm4
        vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
        vaddpd  64(%r8,%rax,8), %ymm6, %ymm6
        vaddpd  96(%r8,%rax,8), %ymm7, %ymm7

        vmovupd %ymm4, (%r8,%rax,8)
        vmovupd %ymm5, 32(%r8,%rax,8)
        vmovupd %ymm6, 64(%r8,%rax,8)
        vmovupd %ymm7, 96(%r8,%rax,8)

        addq    $16, %rax
        cmpq    %r14, %rax
        jb      .Laxpy_loop16

.Laxpy_mid_head:
        cmpq    %r15, %rax
        jae     .Laxpy_tail_head
.Laxpy_loop4:
        vmovupd (%rbx,%rax,8), %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  (%r8,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Laxpy_loop4

.Laxpy_tail_head:
        cmpq    %rsi, %rax
        jae     .Lrow_next
.Laxpy_tail:
        vmovsd  (%rbx,%rax,8), %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  (%r8,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Laxpy_tail

.Lrow_next:
        addq    %r13, %rbx              /* row ptr += n*8 */
        incq    %r12
        cmpq    %rdi, %r12
        jb      .Lrow_loop

        vzeroupper

.Ldone_nozero:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
