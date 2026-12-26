/* atax(long m, long n, const double *A, const double *x,
        double *y, double *tmp)
 *
 *   y[:] = 0
 *   for i = 0 .. m-1:
 *       tmp[i] = sum_j A[i][j] * x[j]
 *       for j = 0 .. n-1:  y[j] += A[i][j] * tmp[i]
 *
 * A is row-major (A[i*n + j]).  AVX (and AVX2) code, System V ABI.
 * Inner loops are wide-vector (P = n/8 blocks of 8, one block of 4
 * when n & 4, scalar tail of n & 3 elements).
 * No FMA is used on the y-update so each element is computed with the
 * same rounding sequence as the reference (one multiply, one add).
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        /* rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* m   */
        movq    %rsi, %r13          /* n   */
        movq    %rdx, %r14          /* A   */
        movq    %rcx, %r15          /* x   */
        movq    %r8,  %rbx          /* y   */
        movq    %r9,  %rbp          /* tmp */

        /* ---------- y[0..n-1] = 0.0 ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbx, %rdi
        movq    %r13, %rax
        shrq    $3, %rax            /* n/8 */
        testq   %rax, %rax
        jz      .Lzero4
.Lzero8:
        vmovupd %ymm0,   (%rdi)
        vmovupd %ymm0, 32(%rdi)
        addq    $64, %rdi
        decq    %rax
        jnz     .Lzero8
.Lzero4:
        testq   $4, %r13            /* (n & 4) ? */
        jz      .Lzero1
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
.Lzero1:
        movq    %r13, %rcx
        andq    $3, %rcx            /* n & 3 scalar elements */
        testq   %rcx, %rcx
        jz      .Lzero_done
.Lzero1_loop:
        movsd   %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero1_loop
.Lzero_done:

        movq    %rbp, %r10          /* running tmp pointer */
        movq    %r12, %r11          /* rows remaining */
        testq   %r11, %r11
        jz      .Ldone

        .p2align 4
.Lrow:
        /* ----- tmp[i] = sum_j A[i][j] * x[j] ----- */
        vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator 0 */
        vxorpd  %ymm7, %ymm7, %ymm7   /* accumulator 1 */
        vxorpd  %xmm2, %xmm2, %xmm2   /* scalar accumulator */

        movq    %r14, %rdi             /* row of A */
        movq    %r15, %rdx             /* x        */
        movq    %r13, %rax
        shrq    $3, %rax
        testq   %rax, %rax
        jz      .Ldot4
.Ldot8:
        vmovupd (%rdi),   %ymm0
        vmovupd 32(%rdi), %ymm3
        vmovupd (%rdx),   %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm7, %ymm7
        addq    $64, %rdi
        addq    $64, %rdx
        decq    %rax
        jnz     .Ldot8
.Ldot4:
        testq   $4, %r13
        jz      .Ldot1
        vmovupd (%rdi), %ymm0
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        addq    $32, %rdi
        addq    $32, %rdx
.Ldot1:
        movq    %r13, %rcx
        andq    $3, %rcx
        testq   %rcx, %rcx
        jz      .Ldot_sum
.Ldot1_loop:
        movsd   (%rdi), %xmm0
        mulsd   (%rdx), %xmm0
        addsd   %xmm0, %xmm2
        addq    $8, %rdi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ldot1_loop

.Ldot_sum:
        /* horizontal reduction of ymm1 + ymm7 + scalar xmm2 */
        vaddpd      %ymm7, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm0
        vaddpd      %xmm0, %xmm1, %xmm0     /* [s0+s2, s1+s3]      */
        vaddsd      %xmm0, %xmm2, %xmm2
        vunpckhpd   %xmm0, %xmm0, %xmm0     /* second lane         */
        vaddsd      %xmm0, %xmm2, %xmm2     /* total sum           */
        movsd       %xmm2, (%r10)           /* tmp[i] = total      */
        vbroadcastsd %xmm2, %ymm6           /* broadcast tmp[i]    */

        /* ----- y[j] += A[i][j] * tmp[i] ----- */
        movq    %rbx, %rdx                  /* y        */
        movq    %r14, %rdi                  /* row of A */
        movq    %r13, %rax
        shrq    $3, %rax
        testq   %rax, %rax
        jz      .Laxp4
.Laxp8:
        vmovupd (%rdi),   %ymm0
        vmovupd 32(%rdi), %ymm3
        vmulpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm3, %ymm3
        vaddpd  (%rdx),   %ymm0, %ymm0
        vaddpd  32(%rdx), %ymm3, %ymm3
        vmovupd %ymm0,   (%rdx)
        vmovupd %ymm3, 32(%rdx)
        addq    $64, %rdi
        addq    $64, %rdx
        decq    %rax
        jnz     .Laxp8
.Laxp4:
        testq   $4, %r13
        jz      .Laxp1
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  (%rdx), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdi
        addq    $32, %rdx
.Laxp1:
        movq    %r13, %rcx
        andq    $3, %rcx
        testq   %rcx, %rcx
        jz      .Lnext_row
.Laxp1_loop:
        movsd   (%rdi), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rdx), %xmm0
        movsd   %xmm0, (%rdx)
        addq    $8, %rdi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Laxp1_loop

.Lnext_row:
        addq    $8, %r10
        leaq    (%r14, %r13, 8), %r14       /* A += n (next row) */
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

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
