/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *     x1[i] += sum_j  A[i*n + j] * y_1[j]        (A * y_1)
 *     x2[j] += sum_i  A[i*n + j] * y_2[i]        (A' * y_2)
 *
 * A is stored row major, so one sweep over the rows of A serves both
 * products at the same time:
 *   - the row is dotted with y_1 and the sum is added to x1[i]
 *   - the very same row is used as an axpy column of the transposed
 *     product, i.e. x2[j] += A[i*n+j] * y_2[i]
 *
 * The row is processed 8 / 4 elements at a time with AVX2 256-bit
 * packed doubles, the remaining 0..3 elements are handled with scalar
 * SSE2-style double operations.  Only caller saved registers are used
 * (rbx is saved/restored).
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx

        /* args: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
        movq    %rdi, %rbx              /* rbx = n                        */
        movq    %rdx, %r11              /* r11 = x2 base pointer          */
        movq    %rbx, %rdi              /* rdi = number of rows left      */

        .p2align 4
.Lrow:
        vbroadcastsd (%r8), %ymm3       /* ymm3 = y_2[i] in all 4 lanes   */
        vxorpd  %ymm4, %ymm4, %ymm4     /* dot accumulator 0              */
        vxorpd  %ymm5, %ymm5, %ymm5     /* dot accumulator 1              */
        vxorpd  %ymm7, %ymm7, %ymm7     /* scalar tail accumulator        */

        movq    %rcx, %rdx              /* rdx = y_1 cursor               */
        movq    %r11, %r10              /* r10 = x2   cursor              */
        movq    %rbx, %rax              /* rax = columns left in row      */

        cmpq    $8, %rax
        jb      .Lless8

        .p2align 4
.Lloop8:
        /* load 8 matrix elements of the current row */
        vmovupd (%r9), %ymm0
        vmovupd 32(%r9), %ymm1

        /* x1 partial sum: acc += A[j] * y_1[j] */
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5

        /* x2 update: x2[j] += A[j] * y_2[i] */
        vmovupd (%r10), %ymm2
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        vmovupd 32(%r10), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 32(%r10)

        addq    $64, %r9
        addq    $64, %rdx
        addq    $64, %r10
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lloop8

.Lless8:
        cmpq    $4, %rax
        jb      .Lrest

        /* one 4-wide block */
        vmovupd (%r9), %ymm0
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

        vmovupd (%r10), %ymm2
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)

        addq    $32, %r9
        addq    $32, %rdx
        addq    $32, %r10
        subq    $4, %rax

.Lrest:
        testq   %rax, %rax
        jz      .Lrowdone

.Lrestloop:
        vmovsd  (%r9), %xmm0            /* A[i*n + j]      */
        vmovsd  (%rdx), %xmm1           /* y_1[j]          */
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7     /* tail dot product */

        vmulsd  %xmm3, %xmm0, %xmm0     /* A * y_2[i]      */
        vaddsd  (%r10), %xmm0, %xmm0    /* x2[j] += ...    */
        vmovsd  %xmm0, (%r10)

        addq    $8, %r9
        addq    $8, %rdx
        addq    $8, %r10
        decq    %rax
        jnz     .Lrestloop

.Lrowdone:
        /* horizontal reduction of the vector accumulators */
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4      /* low lane = full sum      */
        vaddsd  %xmm7, %xmm4, %xmm4      /* plus the scalar tail sum */

        vmovsd  (%rsi), %xmm6            /* x1[i]                    */
        vaddsd  %xmm4, %xmm6, %xmm6
        vmovsd  %xmm6, (%rsi)

        addq    $8, %rsi                 /* next x1 element          */
        addq    $8, %r8                  /* next y_2 element         */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
