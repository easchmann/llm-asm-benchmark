/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x86-64 System V AMD64 ABI, GNU assembler (AT&T syntax), Linux.
 * AVX / SSE2 only (no AVX-512), no calls to other functions.
 *
 *   for (i = 0; i < n; i++) { sum = 0; for (j = 0; j < n; j++) sum += A[i*n+j]*y_1[j]; x1[i] += sum }
 *   for (i = 0; i < n; i++) for (j = 0; j < n; j++) x2[i] += A[j*n+i]*y_2[j];
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = n    (constant)           */
        movq    %rdx, %r13              /* r13 = x2                         */
        movq    %r8,  %r14              /* r14 = y_2                        */
        movq    %r9,  %r15              /* r15 = A                          */

        testq   %r12, %r12
        jle     .Lrestore               /* n < 1 : nothing to do            */

/* ---------------------------------------------------------------------- *
 * Phase A:  x1[i] += sum_j A[i,j] * y_1[j]
 *   rax : walking pointer into the current row of A (runs over all rows)
 *   rsi : walking pointer into x1
 *   rcx : base of y_1  (never changed)
 *   rdx : walking pointer into y_1, reset to rcx at the start of each row
 * ---------------------------------------------------------------------- */
        movq    %r15, %rax
        movq    %r12, %rdi              /* i counter                        */
        .p2align 4
.LrowA:
        movq    %rcx, %rdx              /* restart y_1                      */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator               */
        vxorpd  %xmm1, %xmm1, %xmm1     /* scalar tail accumulator          */

        movq    %r12, %r10
        shrq    $2, %r10                /* k4 = n >> 2                      */
        testq   %r10, %r10
        je      .LtailA
        .p2align 4
.LvecA:
        vmovupd (%rax), %ymm2           /* 4 A[i,j..]                       */
        vmovupd (%rdx), %ymm3           /* 4 y_1[j..]                       */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jnz     .LvecA

.LtailA:
        movq    %r12, %r10
        andq    $3, %r10                /* rem = n & 3                      */
        jz      .LredA
.LscaA:
        vmovsd  (%rax), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r10
        jnz     .LscaA

.LredA:
        vextractf128 $1, %ymm0, %xmm2   /* lanes 2,3                        */
        vaddpd  %xmm2, %xmm0, %xmm0     /* l0+l2 , l1+l3                    */
        vunpckhpd %xmm0, %xmm0, %xmm2   /* high half into low half          */
        vaddsd  %xmm2, %xmm0, %xmm0     /* lane0 + lane1                    */
        vaddsd  %xmm1, %xmm0, %xmm0     /* plus scalar tail                 */
        vaddsd  (%rsi), %xmm0, %xmm0    /* x1[i] = x1[i] + sum              */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jnz     .LrowA

/* ---------------------------------------------------------------------- *
 * Phase B:  x2[i] += sum_j A[j,i] * y_2[j]
 *   done as "for each j: x2 += A[j,*] * y_2[j]" (rank-1 update), so every
 *   x2[i] receives its summands in strictly increasing j order, while both
 *   A[j,*] and x2[*] are traversed contiguously.
 *   rax : row pointer into A (rows j, runs over all rows)
 *   rcx : walking pointer into y_2
 *   rdx : walking pointer into x2, restarted from r13 for every j
 *   ymm3: y_2[j] broadcast to all four lanes (xmm3 also usable as scalar)
 * ---------------------------------------------------------------------- */
        movq    %r15, %rax
        movq    %r14, %rcx
        movq    %r12, %rdi              /* j counter                        */
        .p2align 4
.LcolB:
        vbroadcastsd (%rcx), %ymm3      /* scalar y_2[j] -> 4 lanes         */
        movq    %r13, %rdx              /* restart x2                       */

        movq    %r12, %r10
        shrq    $2, %r10
        testq   %r10, %r10
        je      .LtailB
        .p2align 4
.LvecB:
        vmovupd (%rax), %ymm2           /* 4 A[j,i..]                       */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  (%rdx), %ymm2, %ymm2    /* x2[i..] += product               */
        vmovupd %ymm2, (%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jnz     .LvecB

.LtailB:
        movq    %r12, %r10
        andq    $3, %r10
        jz      .LnextB
.LscaB:
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  (%rdx), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r10
        jnz     .LscaB

.LnextB:
        addq    $8, %rcx                /* next y_2[j]                      */
        decq    %rdi
        jnz     .LcolB

        vzeroupper

.Lrestore:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
