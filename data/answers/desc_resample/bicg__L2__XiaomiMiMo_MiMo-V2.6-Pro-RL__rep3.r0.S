        .text
        .globl  bicg
        .type   bicg, @function

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * System V AMD64:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * A is n x m row-major: A[i*m + j].
 *   s[j] = sum_i A[i][j] * r[i]          (s = A^T r)
 *   q[i] = sum_j A[i][j] * p[j]          (q = A p)
 *
 * Implementation: s is zeroed first, then each matrix row is streamed
 * once computing both the dot product for q[i] and the rank-1 update
 * s += r[i] * Arow.  The inner loop uses 256-bit AVX2 vector
 * operations (16 doubles per pass) with 4-wide and scalar clean-up.
 */

bicg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* m  (columns)          */
        movq    %rsi, %r11              /* n  (rows)             */
        movq    %rdx, %r14              /* A                     */
        movq    %rcx, %r13              /* s                     */
        movq    %r8,  %r15              /* q                     */
        movq    %r9,  %rbp              /* p                     */
        movq    56(%rsp), %r12          /* r  (7th argument)     */
        leaq    (,%rbx,8), %rcx         /* bytes per row of A    */

        /* -------------------------------------------------------- */
        /* s := 0                                                   */
        /* -------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r13, %rdx
        movq    %rbx, %rax
        cmpq    $4, %rax
        jb      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_scalar:
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lzero_scalar
.Lzero_done:

        testq   %r11, %r11
        jz      .Ldone

        /* -------------------------------------------------------- */
        /* row loop                                                 */
        /* -------------------------------------------------------- */
.Lrow:
        vbroadcastsd (%r12), %ymm15     /* r[i] in all 4 lanes   */

        vpxor   %ymm0, %ymm0, %ymm0     /* q accumulators        */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm12, %ymm12, %ymm12  /* q: scalar clean-up    */
        vpxor   %ymm13, %ymm13, %ymm13  /* q: 4-wide clean-up    */

        xorq    %rdx, %rdx              /* byte offset in row    */
        movq    %rbx, %rax              /* elements remaining    */

        /* ---- 16 doubles per iteration -------------------------- */
.Lloop16:
        cmpq    $16, %rax
        jb      .Lloop4

        vmovupd (%r14,%rdx), %ymm4      /* Arow[j..j+15]         */
        vmovupd 32(%r14,%rdx), %ymm5
        vmovupd 64(%r14,%rdx), %ymm6
        vmovupd 96(%r14,%rdx), %ymm7

        vmulpd  (%rbp,%rdx), %ymm4, %ymm8       /* A * p         */
        vmulpd  32(%rbp,%rdx), %ymm5, %ymm9
        vmulpd  64(%rbp,%rdx), %ymm6, %ymm10
        vmulpd  96(%rbp,%rdx), %ymm7, %ymm11

        vaddpd  %ymm8, %ymm0, %ymm0             /* q += A * p    */
        vaddpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        vmulpd  %ymm15, %ymm4, %ymm4            /* A * r[i]      */
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7

        vaddpd  (%r13,%rdx), %ymm4, %ymm4       /* s += A * r[i] */
        vaddpd  32(%r13,%rdx), %ymm5, %ymm5
        vaddpd  64(%r13,%rdx), %ymm6, %ymm6
        vaddpd  96(%r13,%rdx), %ymm7, %ymm7

        vmovupd %ymm4, (%r13,%rdx)
        vmovupd %ymm5, 32(%r13,%rdx)
        vmovupd %ymm6, 64(%r13,%rdx)
        vmovupd %ymm7, 96(%r13,%rdx)

        addq    $128, %rdx
        subq    $16, %rax
        jmp     .Lloop16

        /* ---- 4 doubles per iteration --------------------------- */
.Lloop4:
        cmpq    $4, %rax
        jb      .Lloop1

        vmovupd (%r14,%rdx), %ymm4
        vmulpd  (%rbp,%rdx), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm13, %ymm13
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  (%r13,%rdx), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rdx)

        addq    $32, %rdx
        subq    $4, %rax
        jmp     .Lloop4

        /* ---- scalar clean-up ---------------------------------- */
.Lloop1:
        testq   %rax, %rax
        jz      .Lreduce

        vmovsd  (%r14,%rdx), %xmm4
        vmulsd  (%rbp,%rdx), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm12, %xmm12           /* q += A * p    */
        vmulsd  (%r12), %xmm4, %xmm4
        vaddsd  (%r13,%rdx), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rdx)              /* s += A * r[i] */

        addq    $8, %rdx
        decq    %rax
        jmp     .Lloop1

        /* ---- finish q[i] and store ---------------------------- */
.Lreduce:
        vaddpd  %ymm13, %ymm0, %ymm0
        vaddpd  %ymm12, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0             /* 4 lanes ready */

        vextractf128 $1, %ymm0, %xmm1           /* horizontal    */
        vaddpd  %xmm1, %xmm0, %xmm0             /* sum of 4      */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0             /* doubles       */
        vmovsd  %xmm0, (%r15)

        addq    $8, %r15                        /* q++           */
        addq    $8, %r12                        /* r++           */
        addq    %rcx, %r14                      /* A += m        */
        decq    %r11
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
