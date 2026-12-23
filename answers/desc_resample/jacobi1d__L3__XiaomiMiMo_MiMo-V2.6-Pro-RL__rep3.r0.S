/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Computation (repeated tsteps times):
 *
 *     for (i = 1; i < n-1; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *
 * A[0], A[n-1], B[0] and B[n-1] are never written.
 *
 * Implementation: the two half sweeps are chained, so the whole function is a
 * loop of 2*tsteps "half sweeps" that alternately update B (from A) and A (from
 * B).  In each half sweep the interior indices 1 .. n-2 are split into a
 * vectorised part (4 interior elements per AVX iteration, m & ~3 elements) and
 * a scalar part (the remaining m & 3 elements, m = n-2).
 *
 * The vector iteration starts at i = 1 and computes four values at once:
 *   lane j (j = 0..3) = (src[i+j-1] + src[i+j] + src[i+j+1]) * (1/3)
 * i.e. it loads src[i-1 .. i+2], src[i .. i+3] and src[i+1 .. i+4].  For the
 * last vector (i+3 <= n-2) the highest element read is n-1, so no read outside
 * the array occurs, and the stores always land in 1 .. n-2.
 *
 * Uses only SSE2/AVX/AVX2 and does not call anything.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi              /* tsteps <= 0 : nothing to do    */
        jle     .Lexit
        cmpq    $3, %rsi                /* n < 3       : nothing to do    */
        jl      .Lexit

        movq    %rdx, %r13              /* r13 = A                         */
        movq    %rcx, %r14              /* r14 = B                         */

        leaq    -2(%rsi), %r12          /* r12 = m = n-2 interior elements */
        movq    %r12, %r15
        andq    $-4, %r15               /* r15 = m & ~3 (vector part)      */

        movq    %rdi, %rbx
        addq    %rbx, %rbx              /* rbx = 2*tsteps half sweeps      */

        vbroadcastsd .Lthird(%rip), %ymm15   /* ymm15 = (1/3, 1/3, 1/3, 1/3) */

        movq    %r13, %r8               /* r8 = source of this half sweep  */
        movq    %r14, %r9               /* r9 = destination                */

        .p2align 4
.Lhalf:
        /* ---------- vectorised part: interior indices 1 .. m&~3 ---------- */
        testq   %r15, %r15
        jle     .Ltail

        movq    %r8, %r10               /* r10 -> src[i-1] for current i   */
        leaq    8(%r9), %r11            /* r11 -> dst[i]                   */
        movq    %r15, %rsi

        .p2align 4
.Lvec:
        vmovupd (%r10), %ymm0           /* src[i-1 .. i+2]                 */
        vmovupd 8(%r10), %ymm1          /* src[i   .. i+3]                 */
        vmovupd 16(%r10), %ymm2         /* src[i+1 .. i+4]                 */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (src[i+j-1] + src[i+j])         */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + src[i+j+1]                    */
        vmulpd  %ymm15, %ymm0, %ymm0    /* / 3.0                           */
        vmovupd %ymm0, (%r11)           /* dst[i .. i+3]                   */
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rsi
        jg      .Lvec

.Ltail:
        /* --------- scalar remainder: last (m & 3) interior elements ------ */
        movq    %r12, %rsi
        subq    %r15, %rsi              /* rsi = m - (m & ~3)              */
        jle     .Lnext

        leaq    (,%r15,8), %rax         /* byte offset of the remainder    */
        leaq    (%r8,%rax), %r10        /* -> src[i-1] with i = (m&~3) + 1 */
        leaq    8(%r9,%rax), %r11       /* -> dst[i]                       */
.Lsca:
        vmovsd  (%r10), %xmm0
        vaddsd  8(%r10), %xmm0, %xmm0
        vaddsd  16(%r10), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rsi
        jne     .Lsca

.Lnext:
        xchgq   %r8, %r9                /* A <-> B roles swap each half    */
        decq    %rbx
        jne     .Lhalf

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lthird:
        .quad   0x3fd5555555555555      /* 1.0 / 3.0 as a double           */

        .section .note.GNU-stack,"",@progbits
