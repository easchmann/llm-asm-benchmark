/* mvt.S - x86-64 AVX2 implementation of MVT kernel
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Calling convention: System V AMD64 ABI
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 * Only caller-saved registers are used.
 */

    .text
    .globl  mvt
    .type   mvt,@function
    .align  16

mvt:
    /* ------------------------------------------------------------
     * Register assignment (all caller-saved):
     *   %rdi  - n (kept for outer loop limit)
     *   %rsi  - x1
     *   %rdx  - x2
     *   %rcx  - y_1
     *   %r8   - y_2
     *   %r9   - current row of A (advances by 8*n each row)
     *   %r10  - row index i
     *   %r11  - column index j (also reused for 8*i)
     *   %rax  - n & -4  (vector loop bound)
     *   %ymm2 - accumulator for dot product (x1)
     *   %ymm3 - broadcast of y_2[i]
     *   %ymm4 - A row segment
     *   %ymm5 - y_1 segment / x2 segment
     *   %xmm2 - reduced scalar sum for x1 (also used as scalar accumulator)
     *   %xmm6 - scalar y_2[i]
     * ------------------------------------------------------------ */

    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = n rounded down to multiple of 4 */
    xorq    %r10, %r10             /* i = 0 */
    testq   %rdi, %rdi
    jle     .Lend                  /* n >= 1 per spec, but be safe */

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2    /* clear dot-product accumulator */

    leaq    (,%r10,8), %r11        /* 8*i */
    vbroadcastsd (%r8, %r11), %ymm3   /* broadcast y_2[i] to all 4 lanes */
    vmovsd      (%r8, %r11), %xmm6    /* scalar copy of y_2[i] */

    xorq    %r11, %r11             /* j = 0 */

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done

    vmovupd (%r9, %r11, 8), %ymm4      /* A[i, j..j+3] */
    vmovupd (%rcx, %r11, 8), %ymm5     /* y_1[j..j+3] */
    vfmadd231pd %ymm4, %ymm5, %ymm2    /* ymm2 += A * y_1 */

    vmovupd (%rdx, %r11, 8), %ymm5     /* load x2[j..j+3] */
    vfmadd231pd %ymm3, %ymm4, %ymm5    /* x2 += A * y_2[i] */
    vmovupd %ymm5, (%rdx, %r11, 8)     /* store updated x2 */

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    /* Reduce ymm2 (4 partial sums) to a scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm2, %xmm4, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    /* xmm2 now holds the sum in its low 64 bits */

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    vmovsd  (%r9, %r11, 8), %xmm4      /* A[i,j] */
    vmovsd  (%rcx, %r11, 8), %xmm5     /* y_1[j] */
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2        /* scalar dot product */

    vmovsd  (%r9, %r11, 8), %xmm4      /* reload A[i,j] */
    vmovsd  (%rdx, %r11, 8), %xmm5     /* x2[j] */
    vmulsd  %xmm4, %xmm6, %xmm4        /* A[i,j] * y_2[i] */
    vaddsd  %xmm5, %xmm4, %xmm5
    vmovsd  %xmm5, (%rdx, %r11, 8)     /* store updated x2 */

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    /* Add accumulated sum to x1[i] */
    vmovsd  (%rsi, %r10, 8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %r10, 8)

    /* Advance to next row of A */
    leaq    (%r9, %rdi, 8), %r9        /* r9 += 8*n */

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

.Lend:
    vzeroupper
    ret

    .size   mvt, .-mvt
