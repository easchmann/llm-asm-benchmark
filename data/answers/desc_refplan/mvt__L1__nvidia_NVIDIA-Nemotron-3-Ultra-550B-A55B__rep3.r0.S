/* mvt.S - x86-64 implementation of mvt kernel */
/* GNU assembler, AT&T syntax, System V ABI */

.section .text
.balign 16
.globl mvt
.type mvt, @function

mvt:
    /* Arguments:
     *   rdi = n
     *   rsi = x1
     *   rdx = x2
     *   rcx = y_1
     *   r8  = y_2
     *   r9  = A (row-major n x n)
     * All registers caller-saved.
     */

    movq    %rdi, %rax            /* rax = n */
    andq    $-4, %rax             /* rax = n_vec_limit (largest multiple of 4 <= n) */
    xorq    %r10, %r10            /* r10 = row index i = 0 */
    /* r9 holds current row pointer, initially A */

.Louter:
    cmpq    %rdi, %r10            /* if i >= n, done */
    jge     .Lend

    /* Broadcast y_2[i] into ymm3 */
    vmovsd  (%r8, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* Zero accumulator for x1[i] dot product */
    vxorpd  %ymm2, %ymm2, %ymm2

    xorq    %r11, %r11            /* r11 = column index j = 0 */

/* Vectorized inner loop: process 4 columns per iteration */
.Lvec:
    cmpq    %rax, %r11
    jge     .Lscalar

    /* Load A[i][j..j+3] */
    vmovupd (%r9, %r11, 8), %ymm4
    /* Load y_1[j..j+3] */
    vmovupd (%rcx, %r11, 8), %ymm5

    /* ymm5 = A * y_1 */
    vmulpd  %ymm4, %ymm5, %ymm5
    /* Accumulate into ymm2 (x1[i] partial sums) */
    vaddpd  %ymm5, %ymm2, %ymm2

    /* Load x2[j..j+3] */
    vmovupd (%rdx, %r11, 8), %ymm5
    /* ymm4 = A * y_2[i] (broadcast in ymm3) */
    vmulpd  %ymm3, %ymm4, %ymm4
    /* x2 += A * y_2[i] */
    vaddpd  %ymm4, %ymm5, %ymm5
    /* Store updated x2[j..j+3] */
    vmovupd %ymm5, (%rdx, %r11, 8)

    addq    $4, %r11
    jmp     .Lvec

/* Scalar cleanup for tail columns and reduction of ymm2 */
.Lscalar:
    /* Horizontal reduction of ymm2 (4 doubles -> 1 double in xmm2[0]) */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   /* xmm2[0] = sum of 4 lanes */

    /* Scalar loop for remaining columns j = rax .. n-1 */
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lrow_done

    /* Load A[i][j] and y_1[j] */
    vmovsd  (%r9, %r11, 8), %xmm4
    vmovsd  (%rcx, %r11, 8), %xmm5

    /* x1 accumulation: sum += A * y_1 */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    /* x2[j] += A[i][j] * y_2[i] (y_2[i] in xmm3 low) */
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rdx, %r11, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx, %r11, 8)

    incq    %r11
    jmp     .Lscalar_loop

/* Finish row i: add accumulated sum to x1[i] */
.Lrow_done:
    vmovsd  (%rsi, %r10, 8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %r10, 8)

    /* Advance to next row: r9 += 8 * n */
    leaq    (%r9, %rdi, 8), %r9
    incq    %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
