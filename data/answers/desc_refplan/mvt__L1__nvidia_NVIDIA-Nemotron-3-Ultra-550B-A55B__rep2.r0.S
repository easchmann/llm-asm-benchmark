/*  mvt.S  –  x86-64 AVX2 implementation of the MVT kernel
 *
 *  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A)
 *
 *  Calling convention: System V AMD64 ABI
 *    rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *  Only caller-saved registers are used.
 */

    .text
    .globl  mvt
    .type   mvt,@function
    .align  16

mvt:
    /* ------------------------------------------------------------
     *  Register assignment (all caller-saved):
     *    rdi  – n (kept for outer loop limit)
     *    rsi  – x1
     *    rdx  – x2
     *    rcx  – y_1
     *    r8   – y_2
     *    r9   – current row of A (advances by 8*n each row)
     *    r10  – row index i
     *    r11  – column index j (also reused for 8*i)
     *    rax  – n & -4  (vector loop bound)
     *    ymm2 – accumulator for dot product (x1)
     *    ymm3 – broadcast of y_2[i]
     *    ymm4 – A row segment
     *    ymm5 – y_1 segment / x2 segment
     *    xmm3 – reduced scalar sum for x1
     *    xmm6 – scalar y_2[i]
     * ------------------------------------------------------------ */

    mov     rax, rdi
    and     rax, -4              /* rax = n rounded down to multiple of 4 */
    xor     r10, r10             /* i = 0 */
    test    rdi, rdi
    jle     .Lend                /* n >= 1 per spec, but be safe */

.Louter:
    vxorpd  ymm2, ymm2, ymm2     /* clear dot-product accumulator */

    lea     r11, [r10*8]         /* 8*i */
    vbroadcastsd ymm3, [r8 + r11]   /* broadcast y_2[i] to all 4 lanes */
    vmovsd      xmm6, [r8 + r11]    /* scalar copy of y_2[i] */

    xor     r11, r11             /* j = 0 */

.Lvec_loop:
    cmp     r11, rax
    jge     .Lvec_done

    vmovupd ymm4, [r9 + r11*8]      /* A[i, j..j+3] */
    vmovupd ymm5, [rcx + r11*8]     /* y_1[j..j+3] */
    vfmadd231pd ymm2, ymm4, ymm5    /* ymm2 += A * y_1 */

    vmovupd ymm5, [rdx + r11*8]     /* load x2[j..j+3] */
    vfmadd231pd ymm5, ymm3, ymm4    /* x2 += A * y_2[i] */
    vmovupd [rdx + r11*8], ymm5     /* store updated x2 */

    add     r11, 4
    jmp     .Lvec_loop

.Lvec_done:
    /* Reduce ymm2 (4 partial sums) to a scalar in xmm3 */
    vextractf128 xmm4, ymm2, 1
    vaddpd       xmm2, xmm2, xmm4
    vhaddpd      xmm2, xmm2, xmm2
    vmovsd       xmm3, xmm2

.Lscalar_loop:
    cmp     r11, rdi
    jge     .Lscalar_done

    vmovsd  xmm4, [r9 + r11*8]      /* A[i,j] */
    vmovsd  xmm5, [rcx + r11*8]     /* y_1[j] */
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm3, xmm3, xmm4        /* scalar dot product */

    vmovsd  xmm4, [r9 + r11*8]      /* reload A[i,j] */
    vmovsd  xmm5, [rdx + r11*8]     /* x2[j] */
    vmulsd  xmm4, xmm4, xmm6        /* A[i,j] * y_2[i] */
    vaddsd  xmm5, xmm5, xmm4
    vmovsd  [rdx + r11*8], xmm5     /* store updated x2 */

    inc     r11
    jmp     .Lscalar_loop

.Lscalar_done:
    /* Add accumulated sum to x1[i] */
    vmovsd  xmm4, [rsi + r10*8]
    vaddsd  xmm4, xmm4, xmm3
    vmovsd  [rsi + r10*8], xmm4

    /* Advance to next row of A */
    lea     r9, [r9 + rdi*8]        /* r9 += 8*n */

    inc     r10
    cmp     r10, rdi
    jl      .Louter

.Lend:
    vzeroupper
    ret

    .size   mvt, .-mvt
