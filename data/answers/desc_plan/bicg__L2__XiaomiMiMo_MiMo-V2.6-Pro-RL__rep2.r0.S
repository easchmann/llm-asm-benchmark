/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r)
 *
 *   s = A^T r   (s length m)
 *   q = A  p    (q length n)
 *
 * A is n x m, row-major: A(i,j) = A[i*m + j].
 *
 * Strategy: single streaming pass over A in row-major order.  For every row i
 *   - the dot product <row_i, p> is computed and stored to q[i]
 *   - r[i] * row_i is accumulated into s  (s is zeroed first).
 * The row loop uses AVX (4 doubles/ymm) with two independent accumulators,
 * then an optional 4-wide step, then a scalar SSE2 tail of m & 3 elements.
 * All vector accesses are unaligned; no function is called.
 */

        .section .note.GNU-stack,"",@progbits

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- argument decode ---------------------------------------- */
        movq    %rdi, %rbx              /* rbx = m                      */
        movq    %rdx, %r12              /* r12 = A (current row base)   */
        movq    %rcx, %rdx              /* rdx = s base (fixed)         */
        movq    %r8,  %r14              /* r14 = q (current element)    */
        movq    %r9,  %r15              /* r15 = p base (fixed)         */
        movq    16(%rbp), %r13          /* r13 = r (current element)    */
        /* rsi = n = rows remaining (unchanged by everything below)      */

        /* ---- phase 0: zero-initialise s (contents were undefined) ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %rdi              /* rdi = scan pointer into s    */
        movq    %rbx, %rax
        shrq    $3, %rax                /* number of 8-double blocks    */
        jz      .Lz_rem8
.Lz8:
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, 32(%rdi)
        addq    $64, %rdi
        decq    %rax
        jnz     .Lz8
.Lz_rem8:
        testq   $4, %rbx                /* (m & 4) != 0 ?               */
        jz      .Lz_tail
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
.Lz_tail:
        movq    %rbx, %rax
        andq    $3, %rax                /* m & 3 scalars                */
        testq   %rax, %rax
        jz      .Lz_done
.Lz_lo:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lz_lo
.Lz_done:

        /* ---- phase 1: main row loop --------------------------------- */
.Lrow:
        vbroadcastsd (%r13), %ymm0      /* ymm0 = r[i] x 4              */
        vxorpd  %ymm1, %ymm1, %ymm1     /* q accumulators               */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm6, %ymm6, %ymm6     /* scalar tail accumulator      */

        movq    %r12, %rcx              /* rcx = A row scan pointer     */
        movq    %r15, %r8               /* r8  = p scan pointer         */
        movq    %rdx, %r10              /* r10 = s scan pointer         */

        /* inner loop 1: 8 doubles/iteration (2 independent accumulators) */
        movq    %rbx, %rax
        shrq    $3, %rax                /* floor(m/8)                   */
        jz      .Lmaybe4
.L8:
        vmovupd (%rcx),   %ymm3         /* A columns j..j+3             */
        vmovupd 32(%rcx), %ymm4         /* A columns j+4..j+7           */
        vmovupd (%r8),    %ymm5         /* p columns j..j+3             */
        vmovupd 32(%r8),  %ymm7         /* p columns j+4..j+7           */

        vmulpd  %ymm0, %ymm3, %ymm8     /* r[i]*A                       */
        vaddpd  (%r10), %ymm8, %ymm8
        vmovupd %ymm8, (%r10)           /* s update (in place)          */
        vmulpd  %ymm0, %ymm4, %ymm9
        vaddpd  32(%r10), %ymm9, %ymm9
        vmovupd %ymm9, 32(%r10)

        vmulpd  %ymm5, %ymm3, %ymm3     /* A*p                          */
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        addq    $64, %rcx
        addq    $64, %r8
        addq    $64, %r10
        decq    %rax
        jnz     .L8

        /* inner loop 2: exactly one 4-wide step if (m & 4) != 0        */
.Lmaybe4:
        testq   $4, %rbx
        jz      .Ltail
        vmovupd (%rcx), %ymm3
        vmovupd (%r8),  %ymm5
        vmulpd  %ymm0, %ymm3, %ymm8
        vaddpd  (%r10), %ymm8, %ymm8
        vmovupd %ymm8, (%r10)
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $32, %rcx
        addq    $32, %r8
        addq    $32, %r10

        /* inner loop 3: scalar tail, exactly (m & 3) iterations        */
.Ltail:
        movq    %rbx, %rax
        andq    $3, %rax
        testq   %rax, %rax
        jz      .Lreduce
.Lsloop:
        vmovsd  (%rcx), %xmm3
        vmovsd  (%r8),  %xmm5
        vmulsd  %xmm0, %xmm3, %xmm8     /* r[i]*A                       */
        vaddsd  (%r10), %xmm8, %xmm8
        vmovsd  %xmm8, (%r10)           /* s update                     */
        vmulsd  %xmm5, %xmm3, %xmm3     /* A*p                          */
        vaddsd  %xmm3, %xmm6, %xmm6
        addq    $8, %rcx
        addq    $8, %r8
        addq    $8, %r10
        decq    %rax
        jnz     .Lsloop

        /* reduce the dot product and store q[i]                        */
.Lreduce:
        vaddpd      %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd      %xmm2, %xmm1, %xmm1
        vunpckhpd   %xmm1, %xmm1, %xmm2
        vaddsd      %xmm2, %xmm1, %xmm1
        vaddsd      %xmm6, %xmm1, %xmm1
        vmovsd      %xmm1, (%r14)

        /* advance to next row ---------------------------------------- */
        leaq    (%r12, %rbx, 8), %r12   /* A row stride = 8*m bytes     */
        addq    $8, %r13
        addq    $8, %r14
        decq    %rsi
        jnz     .Lrow

        /* ---- epilogue ----------------------------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   bicg, .-bicg
