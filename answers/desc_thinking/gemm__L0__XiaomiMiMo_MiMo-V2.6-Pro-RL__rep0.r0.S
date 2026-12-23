/*
 * gemm(long ni, long nj, long nk, double alpha, double beta,
 *      double *C, const double *A, const double *B)
 *
 *   A : ni x nk , B : nk x nj , C : ni x nj   (all stored row-major)
 *   C <- alpha * A * B + beta * C    (C is read on input and written on output)
 *
 * System V AMD64 ABI:
 *   rdi = ni    rsi = nj    rdx = nk
 *   xmm0 = alpha   xmm1 = beta
 *   rcx  = C    r8 = A    r9 = B
 *
 * Register map while running:
 *   r12 = nj, r13 = nk, r14 = nj*8 (row stride of B and C),
 *   r15 = nk*8 (row stride of A), rdi = row counter,
 *   rcx = pointer to the current row of C, r8 = pointer to the current row of A,
 *   r9  = base of B, r11 = byte offset of the current column block inside the row,
 *   rsi = number of columns still to do in the current row,
 *   ymm15 = beta broadcast, xmm0 = alpha,
 *   ymm4/ymm5 (and ymm7/ymm8) = accumulators, ymm6 = scratch, ymm13 = alpha*A[i,k] broadcast
 *
 * Only SSE2 / AVX / AVX2 instructions are used; no function is called.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- set-up (no stack memory is touched) ---------- */
        movq    %rsi, %r12              /* r12 = nj                     */
        movq    %rdx, %r13              /* r13 = nk                     */
        movq    %rsi, %r14
        shlq    $3, %r14                /* r14 = nj*8, B/C row stride   */
        movq    %rdx, %r15
        shlq    $3, %r15                /* r15 = nk*8, A row stride     */

        vbroadcastsd %xmm1, %ymm15      /* ymm15 = beta * (1,1,1,1)    */
        /* xmm0 keeps alpha for the whole run */

/* ------------------------------------------------------------------ */
/*  i-loop : one row of C (and one row of A) at a time                 */
/* ------------------------------------------------------------------ */
.Lrow:
        movq    %r12, %rsi              /* columns remaining in this row */
        xorq    %r11, %r11              /* byte offset of current block  */

        cmpq    $8, %rsi
        jl      .Lcol4

/* ---- 8 columns at a time : 2 ymm accumulators --------------------- */
.Lcol8:
        /* acc = beta * C[i, jj .. jj+7]  (C is loaded and stored only once) */
        vmovupd (%rcx,%r11), %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vmovupd 32(%rcx,%r11), %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        /* second accumulator pair (breaks the two add dependency chains) */
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8

        movq    %r8, %rax               /* A[i,k]  pointer               */
        leaq    (%r9,%r11), %rbx        /* B[k,jj] pointer               */
        movq    %r13, %rdx              /* k = nk (counted down)         */

.Lk8:                                   /* k-loop, unrolled by 2          */
        vmulsd  (%rax), %xmm0, %xmm13   /* a = alpha * A[i,k]            */
        vbroadcastsd %xmm13, %ymm13
        vmulpd  (%rbx), %ymm13, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmulpd  32(%rbx), %ymm13, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        addq    $8, %rax
        addq    %r14, %rbx
        decq    %rdx
        je      .Lk8done                /* odd nk: this was the last k   */

        vmulsd  (%rax), %xmm0, %xmm13   /* second k of the unrolled pair */
        vbroadcastsd %xmm13, %ymm13
        vmulpd  (%rbx), %ymm13, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
        vmulpd  32(%rbx), %ymm13, %ymm6
        vaddpd  %ymm6, %ymm8, %ymm8
        addq    $8, %rax
        addq    %r14, %rbx
        decq    %rdx
        jnz     .Lk8

.Lk8done:
        vaddpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm8, %ymm5, %ymm5
        vmovupd %ymm4, (%rcx,%r11)
        vmovupd %ymm5, 32(%rcx,%r11)

        addq    $64, %r11
        subq    $8, %rsi
        cmpq    $8, %rsi
        jge     .Lcol8

/* ---- 4 columns at a time ----------------------------------------- */
.Lcol4:
        cmpq    $4, %rsi
        jl      .Lcol1

        vmovupd (%rcx,%r11), %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4    /* acc = beta * C[i, jj..jj+3]   */

        movq    %r8, %rax
        leaq    (%r9,%r11), %rbx
        movq    %r13, %rdx
.Lk4:
        vmulsd  (%rax), %xmm0, %xmm13
        vbroadcastsd %xmm13, %ymm13
        vmulpd  (%rbx), %ymm13, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        addq    $8, %rax
        addq    %r14, %rbx
        decq    %rdx
        jnz     .Lk4

        vmovupd %ymm4, (%rcx,%r11)
        addq    $32, %r11
        subq    $4, %rsi

/* ---- remaining 1..7 columns, one column at a time ---------------- */
.Lcol1:
        testq   %rsi, %rsi
        jz      .Lnextrow

.Lonecol:
        vmulsd  (%rcx,%r11), %xmm1, %xmm7   /* acc = beta * C[i,j]       */
        movq    %r8, %rax
        leaq    (%r9,%r11), %rbx
        movq    %r13, %rdx
.Lk1:
        vmulsd  (%rax), %xmm0, %xmm8        /* a = alpha * A[i,k]        */
        vmulsd  (%rbx), %xmm8, %xmm8        /* a * B[k,j]                */
        vaddsd  %xmm8, %xmm7, %xmm7
        addq    $8, %rax
        addq    %r14, %rbx
        decq    %rdx
        jnz     .Lk1

        vmovsd  %xmm7, (%rcx,%r11)
        addq    $8, %r11
        decq    %rsi
        jnz     .Lonecol

/* ---- next row --------------------------------------------------- */
.Lnextrow:
        addq    %r14, %rcx              /* C row += nj*8                 */
        addq    %r15, %r8               /* A row += nk*8                 */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm
