/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 args:
 *   rdi = n,  xmm0 = alpha, xmm1 = beta,
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * A,B are n x n, row major:  A[i][j] == A[i*n + j].
 *
 *   for each row i:
 *       tmp[i] = sum_j A[i][j]*x[j]
 *       y[i]   = sum_j B[i][j]*x[j]
 *       y[i]   = alpha*tmp[i] + beta*y[i]
 *
 * The inner j loop is vectorised with 256-bit packed doubles, unrolled by 2,
 * with separate accumulators for the A part and the B part.  Remainder
 * columns (0..3 of them) are handled with scalar SSE arithmetic.
 */ 

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r13                         /* rsp now 16-byte aligned */

        vmovapd %xmm0, %xmm8                 /* xmm8 = alpha (kept) */
        vmovapd %xmm1, %xmm9                 /* xmm9 = beta  (kept) */

        movq    %rdi, %rbp                   /* rbp = n */
        movq    %rdi, %rbx
        shlq    $3, %rbx                     /* rbx = row stride, 8*n bytes */
        movq    %rbp, %r13                   /* r13 = rows remaining */

        .p2align 4
.Lrow:
        /* ---- zero the accumulators of this row ------------------- */
        vpxor   %ymm0, %ymm0, %ymm0          /* accA0 (j, j+1)         */
        vpxor   %ymm1, %ymm1, %ymm1          /* accA1 (j+2, j+3)       */
        vpxor   %ymm2, %ymm2, %ymm2          /* accB0                  */
        vpxor   %ymm3, %ymm3, %ymm3          /* accB1                  */
        vpxor   %xmm12, %xmm12, %xmm12       /* scalar tail sum for A  */
        vpxor   %xmm13, %xmm13, %xmm13       /* scalar tail sum for B  */

        movq    %rbp, %rdi
        shrq    $2, %rdi                     /* rdi = n/4 = # of 4-wide groups */
        xorl    %r11d, %r11d                 /* r11 = j = 0 */
        testq   %rdi, %rdi
        jz      .Ltail

        .p2align 4
.Lvec8:
        /* ---- process 8 columns at a time (two groups) ------------ */
        cmpq    $2, %rdi
        jb      .Lvec4
        vmovupd (%rsi,%r11,8), %ymm4         /* A[i][j..j+3]   */
        vmovupd 32(%rsi,%r11,8), %ymm5       /* A[i][j+4..j+7] */
        vmovupd (%rdx,%r11,8), %ymm6         /* B[i][j..j+3]   */
        vmovupd 32(%rdx,%r11,8), %ymm7       /* B[i][j+4..j+7] */
        vmovupd (%r8,%r11,8), %ymm10         /* x[j..j+3]      */
        vmovupd 32(%r8,%r11,8), %ymm11       /* x[j+4..j+7]    */
        vmulpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm11, %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $8, %r11
        subq    $2, %rdi
        jmp     .Lvec8

        .p2align 4
.Lvec4:
        /* ---- one leftover 4-wide group, if any ------------------- */
        testq   %rdi, %rdi
        jz      .Ltail
        vmovupd (%rsi,%r11,8), %ymm4
        vmovupd (%rdx,%r11,8), %ymm6
        vmovupd (%r8,%r11,8), %ymm10
        vmulpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm10, %ymm6, %ymm6
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $4, %r11

        .p2align 4
.Ltail:
        /* ---- 0..3 remaining columns, scalar ---------------------- */
        cmpq    %rbp, %r11
        jge     .Lreduce
        .p2align 4
.Ltloop:
        vmovsd  (%rsi,%r11,8), %xmm4
        vmovsd  (%rdx,%r11,8), %xmm5
        vmovsd  (%r8,%r11,8), %xmm6
        vmulsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm12, %xmm12        /* sumA += A[i][j]*x[j] */
        vaddsd  %xmm5, %xmm13, %xmm13        /* sumB += B[i][j]*x[j] */
        incq    %r11
        cmpq    %rbp, %r11
        jl      .Ltloop

        .p2align 4
.Lreduce:
        /* ---- horizontal reduction of the A accumulator ----------- */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4          /* [a0+a2, a1+a3]       */
        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm1, %xmm5, %xmm5          /* [b0+b2, b1+b3]       */
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4          /* sum of all 8 terms   */
        vaddsd  %xmm12, %xmm4, %xmm4         /* + scalar tail        */

        /* ---- horizontal reduction of the B accumulator ----------- */
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm2, %xmm6, %xmm6
        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm3, %xmm7, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm13, %xmm6, %xmm6         /* sumB + scalar tail   */

        /* ---- tmp[i] = sumA ;  y[i] = alpha*tmp[i] + beta*sumB ---- */
        vmovsd  %xmm4, (%rcx)                /* tmp[i] = sumA        */
        vmulsd  %xmm4, %xmm8, %xmm12         /* alpha * tmp[i]       */
        vmulsd  %xmm6, %xmm9, %xmm13         /* beta  * sumB         */
        vaddsd  %xmm13, %xmm12, %xmm12
        vmovsd  %xmm12, (%r9)                /* y[i]                 */

        /* ---- next row ------------------------------------------- */
        addq    %rbx, %rsi                   /* A row pointer        */
        addq    %rbx, %rdx                   /* B row pointer        */
        addq    $8, %rcx                     /* tmp++                */
        addq    $8, %r9                      /* y++                  */
        decq    %r13
        jnz     .Lrow

        vzeroupper
        popq    %r13
        popq    %rbx
        popq    %rbp
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
