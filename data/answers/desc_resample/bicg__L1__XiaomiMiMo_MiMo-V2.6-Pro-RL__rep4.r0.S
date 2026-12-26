/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A : n x m matrix in row-major order,  A[i][j] == A[i*m + j]
 *   p, s : m elements     (indexed by column j)
 *   q, r : n elements     (indexed by row i)
 *
 *     for (j = 0; j < m; j++) s[j] = 0;
 *     for (i = 0; i < n; i++) {
 *         double t = 0;
 *         for (j = 0; j < m; j++) t += A[i][j] * p[j];
 *         q[i] = t;
 *         for (j = 0; j < m; j++) s[j] += r[i] * A[i][j];
 *     }
 *
 * Register usage
 *   %rbx = m, %r12 = n (row counter)
 *   %r13 = A (current row start), %r14 = s (base), %r15 = q (current row)
 *   %r9  = p (base), %rax = r (current row element)
 *   %ymm15 = r[i] broadcast to all four lanes
 *   The two dot-product contributions of every row are fused with the
 *   s[] update so that A[] is read only once.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        .cfi_startproc
        pushq   %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset %rbx, -16
        pushq   %r12
        .cfi_def_cfa_offset 24
        .cfi_offset %r12, -24
        pushq   %r13
        .cfi_def_cfa_offset 32
        .cfi_offset %r13, -32
        pushq   %r14
        .cfi_def_cfa_offset 40
        .cfi_offset %r14, -40
        pushq   %r15
        .cfi_def_cfa_offset 48
        .cfi_offset %r15, -48

        movq    %rdi, %rbx              /* %rbx = m                     */
        movq    %rsi, %r12              /* %r12 = n                     */
        movq    %rdx, %r13              /* %r13 = A                     */
        movq    %rcx, %r14              /* %r14 = s                     */
        movq    %r8,  %r15              /* %r15 = q                     */
        movq    48(%rsp), %rax          /* %rax = r  (7th argument)     */
                                        /* p stays in %r9               */

        /* ----------------- s[j] = 0,  0 <= j < m ------------------ */
        movq    %r14, %rdi
        movq    %rbx, %rcx
        movq    %rcx, %rsi
        shrq    $2, %rsi                /* %rsi = m / 4                 */
        jz      .Lzero_tail
        vxorpd  %ymm0, %ymm0, %ymm0
        .p2align 4
.Lzero_loop:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rsi
        jnz     .Lzero_loop
.Lzero_tail:
        andq    $3, %rcx                /* remaining = m % 4            */
        jz      .Lzero_done
.Lzero_scalar:
        movq    $0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero_scalar
.Lzero_done:

        /* ------------------- loop over the rows ------------------- */
        .p2align 4
.Lrow:
        vbroadcastsd (%rax), %ymm15     /* ymm15 = r[i] (all 4 lanes)   */
        movq    %r13, %rdx              /* %rdx = A row pointer         */
        movq    %r9,  %rsi              /* %rsi = p pointer             */
        movq    %r14, %rdi              /* %rdi = s pointer             */
        vxorpd  %ymm0, %ymm0, %ymm0     /* dot-product accumulators     */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rbx, %rcx              /* %rcx = elements left         */
        cmpq    $16, %rcx
        jb      .Lrow_tail

        /* main kernel: 16 doubles (2 rows of 4 accumulators)        */
        .p2align 4
.Lrow_loop16:
        vmovupd (%rdx),   %ymm4
        vmovupd 32(%rdx), %ymm5
        vmovupd 64(%rdx), %ymm6
        vmovupd 96(%rdx), %ymm7
        vmovupd (%rsi),   %ymm8
        vmovupd 32(%rsi), %ymm9
        vmovupd 64(%rsi), %ymm10
        vmovupd 96(%rsi), %ymm11

        vmulpd  %ymm8,  %ymm4, %ymm8    /* A * p                        */
        vmulpd  %ymm9,  %ymm5, %ymm9
        vmulpd  %ymm10, %ymm6, %ymm10
        vmulpd  %ymm11, %ymm7, %ymm11
        vaddpd  %ymm8,  %ymm0, %ymm0    /* accumulate the dot product   */
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        vmulpd  %ymm15, %ymm4, %ymm4    /* r[i] * A                     */
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7
        vaddpd  (%rdi),   %ymm4, %ymm4  /* s += r[i] * A                */
        vaddpd  32(%rdi), %ymm5, %ymm5
        vaddpd  64(%rdi), %ymm6, %ymm6
        vaddpd  96(%rdi), %ymm7, %ymm7
        vmovupd %ymm4, (%rdi)
        vmovupd %ymm5, 32(%rdi)
        vmovupd %ymm6, 64(%rdi)
        vmovupd %ymm7, 96(%rdi)

        addq    $128, %rdx
        addq    $128, %rsi
        addq    $128, %rdi
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lrow_loop16

        /* %rcx holds the 0..15 elements left of this row            */
.Lrow_tail:
        .p2align 4
.Lrow_loop4:
        cmpq    $4, %rcx
        jb      .Lrow_tail2
        vmovupd (%rdx), %ymm4
        vmovupd (%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5      /* A * p                       */
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm4, %ymm4     /* r[i] * A                    */
        vaddpd  (%rdi), %ymm4, %ymm4     /* s += ...                    */
        vmovupd %ymm4, (%rdi)
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .Lrow_loop4

.Lrow_tail2:
        cmpq    $2, %rcx
        jb      .Lrow_tail1
        vmovupd (%rdx), %xmm4
        vmovupd (%rsi), %xmm5
        vmulpd  %xmm5, %xmm4, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vmulpd  %xmm15, %xmm4, %xmm4
        vaddpd  (%rdi), %xmm4, %xmm4
        vmovupd %xmm4, (%rdi)
        addq    $16, %rdx
        addq    $16, %rsi
        addq    $16, %rdi
        subq    $2, %rcx

.Lrow_tail1:
        testq   %rcx, %rcx
        jz      .Lrow_reduce
        vmovsd  (%rdx), %xmm4
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm4, %xmm4
        vmovsd  (%rdi), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi)

        /* horizontal sum of the four accumulators -> q[i]            */
.Lrow_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)

        leaq    (%r13, %rbx, 8), %r13   /* A += m  (next row)           */
        addq    $8, %r15                /* q++                          */
        addq    $8, %rax                /* r++                          */
        decq    %r12
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .cfi_endproc
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
