/* mvt: fused row dot-product (x1) and column axpy (x2) over a single pass of A
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A)
 *
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * For every row i:
 *     x1[i] += sum_j A[i][j] * y_1[j]
 *     x2[j] += A[i][j] * y_2[i]      (for all j)
 *
 * which together implement the two requested loop nests.
 *
 * AVX only (no FMA, no AVX-512).
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    testq   %rdi, %rdi
    jle     .Lret                   /* n <= 0 : nothing to do */

    pushq   %rbx

    movq    %r9,  %r11              /* r11 = pointer to current row of A */
    xorq    %r10, %r10              /* r10 = i = 0                       */
    movq    %rdi, %r9
    andq    $-8,  %r9               /* r9  = n & ~7  (8-wide trip count)  */
    movq    %rdi, %rbx
    andq    $-4,  %rbx              /* rbx = n & ~3  (4-wide trip count)  */

/* ---------------------------------------------------------------- rows */
.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm3    /* ymm3 = y_2[i] broadcast       */
    vxorpd  %xmm0, %xmm0, %xmm0         /* dot accumulator 0 (zeros ymm) */
    vxorpd  %xmm1, %xmm1, %xmm1         /* dot accumulator 1             */
    xorq    %rax, %rax                  /* j = 0                         */

    cmpq    %r9, %rax
    jge     .L8done

/* ------------------------------------------------ 8 doubles per step */
.L8:
    vmovupd (%r11,%rax,8),   %ymm4      /* A[i][j..j+3]                  */
    vmovupd 32(%r11,%rax,8), %ymm5      /* A[i][j+4..j+7]                */

    vmulpd  (%rcx,%rax,8),   %ymm4, %ymm6
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0         /* accumulate x1 dot product     */
    vaddpd  %ymm7, %ymm1, %ymm1

    vmulpd  %ymm3, %ymm4, %ymm4         /* A[i][j] * y_2[i]              */
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  (%rdx,%rax,8),   %ymm4, %ymm4
    vaddpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm4, (%rdx,%rax,8)        /* x2[j] += ...                  */
    vmovupd %ymm5, 32(%rdx,%rax,8)

    addq    $8, %rax
    cmpq    %r9, %rax
    jl      .L8

.L8done:
    vaddpd  %ymm1, %ymm0, %ymm0

/* -------------------------------- at most one 4-wide iteration left */
    cmpq    %rbx, %rax
    jge     .L4done

    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)

    addq    $4, %rax

.L4done:
/* ------------------------------------- horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

/* ------------------------------------------------------ scalar tail */
    cmpq    %rdi, %rax
    jge     .Ltdone
.Lt:
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  (%rcx,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lt

.Ltdone:
/* ------------------------------------------------------ store x1[i] */
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    leaq    (%r11,%rdi,8), %r11     /* next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    popq    %rbx
    vzeroupper
.Lret:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
