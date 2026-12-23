/*
 *  void blend_product(double *P, const double *U, double s,
 *                     const double *V, long rows, double t,
 *                     long cols, long inner);
 *
 *  Computes   P = s * (U * V) + t * P
 *
 *  Column-major storage:
 *      U(i,k) = U[k*rows + i]
 *      V(k,j) = V[j*inner + k]
 *      P(i,j) = P[j*rows + i]
 *
 *  System V AMD64 argument registers:
 *      rdi = P   rsi = U   xmm0 = s   rdx = V
 *      rcx = rows   xmm1 = t   r8 = cols   r9 = inner
 *
 *  Register map:
 *      %rbx  = rows          %rbp  = U (base)
 *      %r12  = V column ptr  %r13  = inner
 *      %r14  = cols          %r15  = rows*8
 *      %ymm14 = s broadcast (low lane xmm14 = scalar s)
 *      %ymm15 = t broadcast (low lane xmm15 = scalar t)
 *      %ymm0..%ymm3 accumulators, %ymm4..%ymm8 temps
 *
 *  Algorithm:  for every column j of P
 *                  for rows in blocks of 16, then 4, then 1
 *                       acc = sum_k U[block,k] * V[k,j]
 *                       P[block,j] = s*acc + t*P[block,j]
 *
 *  Only SSE2/AVX/AVX2 (no FMA, no AVX-512).  No calls.
 *  FIX: s and t live in ymm14/ymm15 only; xmm0/xmm1 are never used
 *  after the broadcasts (they get clobbered by the accumulators).
 */

        .text
        .globl  blend_product
        .type   blend_product, @function
blend_product:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %rbx              /* rows                       */
        movq    %r9,  %r13              /* inner                      */
        movq    %r8,  %r14              /* cols                       */
        movq    %rsi, %rbp              /* U (base)                   */
        movq    %rdx, %r12              /* V (column pointer)         */

        movq    %rbx, %r15
        shlq    $3,   %r15              /* rows*8 : step to next k of U */

        vbroadcastsd %xmm0, %ymm14      /* s in all 4 lanes           */
        vbroadcastsd %xmm1, %ymm15      /* t in all 4 lanes           */

        .p2align 4
        /* ---------------- column loop of P and V ---------------- */
.Lcol:
        movq    %rbx, %rcx              /* rows still to do in this column */
        movq    %rdi, %r11              /* P row pointer                    */
        movq    %rbp, %r10              /* U row pointer (block base)       */

        .p2align 4
        /* ------------- 16 rows at a time (4 ymm accumulators) ------------- */
.Lrow16:
        cmpq    $16, %rcx
        jb      .Lrow4

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r12, %rdx              /* V[k,j] pointer */
        movq    %r13, %rsi              /* k counter      */
        movq    %r10, %rax              /* U[i,k] pointer */

        cmpq    $2, %rsi
        jb      .L16odd

        .p2align 4
.L16pair:
        /* ---- k ---- */
        vbroadcastsd    0(%rdx), %ymm8
        vmovupd 0(%rax),  %ymm4
        vmovupd 32(%rax), %ymm5
        vmovupd 64(%rax), %ymm6
        vmovupd 96(%rax), %ymm7
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm8, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    %r15, %rax
        addq    $8, %rdx

        /* ---- k+1 ---- */
        vbroadcastsd    0(%rdx), %ymm8
        vmovupd 0(%rax),  %ymm4
        vmovupd 32(%rax), %ymm5
        vmovupd 64(%rax), %ymm6
        vmovupd 96(%rax), %ymm7
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm8, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    %r15, %rax
        addq    $8, %rdx

        subq    $2, %rsi
        cmpq    $2, %rsi
        jae     .L16pair

        .p2align 4
        /* possible last k (at most one iteration) */
.L16odd:
        testq   %rsi, %rsi
        je      .L16out
.L16odd_loop:
        vbroadcastsd    0(%rdx), %ymm8
        vmovupd 0(%rax),  %ymm4
        vmovupd 32(%rax), %ymm5
        vmovupd 64(%rax), %ymm6
        vmovupd 96(%rax), %ymm7
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm8, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    %r15, %rax
        addq    $8, %rdx
        decq    %rsi
        jnz     .L16odd_loop

.L16out:
        /* P[i..i+15,j] = s*acc + t*P[i..i+15,j] */
        vmovupd 0(%r11),  %ymm4
        vmovupd 32(%r11), %ymm5
        vmovupd 64(%r11), %ymm6
        vmovupd 96(%r11), %ymm7
        vmulpd  %ymm15, %ymm4, %ymm4     /* t*P */
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7
        vmulpd  %ymm14, %ymm0, %ymm0     /* s*acc */
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm0, 0(%r11)
        vmovupd %ymm1, 32(%r11)
        vmovupd %ymm2, 64(%r11)
        vmovupd %ymm3, 96(%r11)

        addq    $128, %r11
        addq    $128, %r10
        subq    $16, %rcx
        jmp     .Lrow16

        .p2align 4
        /* ---------------- 4 rows at a time (1 ymm accumulator) ---------------- */
.Lrow4:
        cmpq    $4, %rcx
        jb      .Ltail

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r12, %rdx
        movq    %r13, %rsi
        movq    %r10, %rax

        cmpq    $2, %rsi
        jb      .L4odd

        .p2align 4
.L4pair:
        vbroadcastsd    0(%rdx), %ymm8
        vmovupd 0(%rax), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    %r15, %rax
        addq    $8, %rdx

        vbroadcastsd    0(%rdx), %ymm8
        vmovupd 0(%rax), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    %r15, %rax
        addq    $8, %rdx

        subq    $2, %rsi
        cmpq    $2, %rsi
        jae     .L4pair

        .p2align 4
.L4odd:
        testq   %rsi, %rsi
        je      .L4out
.L4odd_loop:
        vbroadcastsd    0(%rdx), %ymm8
        vmovupd 0(%rax), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    %r15, %rax
        addq    $8, %rdx
        decq    %rsi
        jnz     .L4odd_loop

.L4out:
        vmovupd (%r11), %ymm8
        vmulpd  %ymm15, %ymm8, %ymm8     /* t*P   */
        vmulpd  %ymm14, %ymm0, %ymm0     /* s*acc */
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)

        addq    $32, %r11
        addq    $32, %r10
        subq    $4, %rcx
        jmp     .Lrow4

        .p2align 4
        /* ------------- remaining 1..3 rows (scalar) ------------- */
        /* IMPORTANT: s and t live in xmm14 / xmm15 (not xmm0/xmm1,
           which the vector blocks above have already zeroed).       */
.Ltail:
        testq   %rcx, %rcx
        je      .Lnextcol

.Ltail_loop:                            /* one row */
        vxorpd  %ymm2, %ymm2, %ymm2     /* sum over k */
        movq    %r12, %rdx              /* V[k,j] pointer */
        movq    %r13, %rsi              /* k counter      */
        movq    %r10, %rax              /* U[i,k] pointer */

        .p2align 4
.Ltail_k:
        vmovsd  (%rax), %xmm3
        vmulsd  (%rdx), %xmm3, %xmm3     /* U(i,k) * V(k,j) */
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    %r15, %rax
        addq    $8, %rdx
        decq    %rsi
        jnz     .Ltail_k

        vmulsd  %xmm14, %xmm2, %xmm2     /* s*sum  (s in xmm14) */
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3     /* t*P    (t in xmm15) */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)

        addq    $8, %r11
        addq    $8, %r10
        decq    %rcx
        jnz     .Ltail_loop

        /* ---------------- next column ---------------- */
.Lnextcol:
        addq    %r15, %rdi               /* P[j+1]                     */
        leaq    (%r12,%r13,8), %r12      /* V column j+1  (+ inner*8)  */
        decq    %r14
        jnz     .Lcol

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   blend_product, .-blend_product

        .section .note.GNU-stack,"",@progbits
