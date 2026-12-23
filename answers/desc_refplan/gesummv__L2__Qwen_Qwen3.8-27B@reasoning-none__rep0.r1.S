/*
 * gesummv - compute y = alpha * A * x + beta * B * x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V ABI:
 *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *   xmm0 = alpha, xmm1 = beta
 *
 * A and B are n x n row-major double matrices.
 * Uses AVX 256-bit instructions.
 */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /* Input registers:
       rdi = n
       rsi = A
       rdx = B
       rcx = tmp
       r8  = x
       r9  = y
       xmm0 = alpha
       xmm1 = beta
    */

    /* Save n in r10 */
    mov     r10, rdi          /* r10 = n */

    /* rsi = A, rdx = B (we'll advance these per row) */
    /* Actually, let's use rsi and rdx as the current row pointers for A and B */
    /* and advance them by 8*n each row. */

    /* Compute the vector loop bound: n & -4 */
    mov     rax, rdi
    and     rax, -4           /* rax = n & ~3 */
    mov     r11, rax          /* r11 = vector bound (j_max for vector part) */

    /* Outer loop: i = 0 to n-1 */
    xor     r12d, r12d        /* r12 = i = 0 */

row_loop:
    cmp     r12, r10
    jge     end_row_loop

    /* Current row offset in bytes: i * n * 8 */
    /* But we'll just use rsi and rdx as running pointers, advanced each row. */

    /* Initialize accumulators for A*x and B*x dot products */
    vzeroaps ymm2             /* ymm2 = 0 (A dot product accumulator) */
    vzeroaps ymm3             /* ymm3 = 0 (B dot product accumulator) */

    /* Vector part: j = 0 to (n & -4) - 1, step 4 */
    xor     r13d, r13d        /* r13 = j = 0 */

vec_loop:
    cmp     r13, r11
    jge     vec_loop_end

    /* byte offset for j doubles: j * 8 */
    mov     r14, r13
    shl     r14, 3            /* r14 = j * 8 */

    /* Load x[j..j+3] */
    vmovupd ymm4, [r8 + r14]

    /* A_row[j..j+3] * x[j..j+3] */
    vmulupd ymm5, [rsi + r14], ymm4
    vaddpd  ymm2, ymm2, ymm5

    /* B_row[j..j+3] * x[j..j+3] */
    vmulupd ymm5, [rdx + r14], ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r13d, 4           /* j += 4 */
    jmp     vec_loop

vec_loop_end:

    /* Reduce ymm2 (4 doubles) to a scalar in xmm4[0] */
    vextractf128 xmm4, ymm2, 0   /* xmm4 = [d0, d1] */
    vextractf128 xmm5, ymm2, 1   /* xmm5 = [d2, d3] */
    vaddpd     xmm4, xmm4, xmm5  /* xmm4 = [d0+d2, d1+d3] */
    vshufpd    xmm5, xmm4, xmm4, 1  /* xmm5 = [d1+d3, d1+d3] */
    vaddpd     xmm4, xmm4, xmm5  /* xmm4[0] = d0+d1+d2+d3 */

    /* Reduce ymm3 (4 doubles) to a scalar in xmm5[0] */
    vextractf128 xmm5, ymm3, 0   /* xmm5 = [p0, p1] */
    vextractf128 xmm6, ymm3, 1   /* xmm6 = [p2, p3] */
    vaddpd     xmm5, xmm5, xmm6  /* xmm5 = [p0+p2, p1+p3] */
    vshufpd    xmm6, xmm5, xmm5, 1  /* xmm6 = [p1+p3, p1+p3] */
    vaddpd     xmm5, xmm5, xmm6  /* xmm5[0] = p0+p1+p2+p3 */

    /* Scalar part: j from (n & -4) to n-1 */
    mov     r13, r11          /* r13 = starting j for scalar part */

scalar_loop:
    cmp     r13, r10
    jge     scalar_loop_end

    mov     r14, r13
    shl     r14, 3            /* r14 = j * 8 */

    /* Load A[i][j], B[i][j], x[j] */
    vmovsd    xmm7, [rsi + r14]   /* A[i][j] */
    vmovsd    xmm8, [rdx + r14]   /* B[i][j] */
    vmovsd    xmm9, [r8 + r14]    /* x[j] */

    /* Accumulate A dot product */
    vmulsd    xmm9, xmm7, xmm9    /* xmm9 = A[i][j] * x[j] */
    vaddsd    xmm4, xmm4, xmm9

    /* Accumulate B dot product */
    vmulsd    xmm9, xmm8, xmm9    /* xmm9 = B[i][j] * x[j] */
    vaddsd    xmm5, xmm5, xmm9

    inc     r13
    jmp     scalar_loop

scalar_loop_end:

    /* y[i] = alpha * (A*x)[i] + beta * (B*x)[i] */
    vmulsd    xmm6, xmm4, xmm0    /* xmm6 = alpha * A_sum */
    vmulsd    xmm7, xmm5, xmm1    /* xmm7 = beta * B_sum */
    vaddsd    xmm6, xmm6, xmm7    /* xmm6 = alpha*A_sum + beta*B_sum */

    /* Store y[i] */
    mov     r14, r12
    shl     r14, 3
    vmovsd    [r9 + r14], xmm6

    /* Store tmp[i] = A_sum */
    vmovsd    [rcx + r14], xmm4

    /* Advance to next row: i++ */
    inc     r12

    /* Advance row pointers: rsi += n*8, rdx += n*8 */
    /* Compute n*8 once and add to both */
    mov     r14, r10
    shl     r14, 3            /* r14 = n * 8 */
    add     rsi, r14
    add     rdx, r14

    jmp     row_loop

end_row_loop:
    vzeroupper
    ret

    .size gesummv, .-gesummv
