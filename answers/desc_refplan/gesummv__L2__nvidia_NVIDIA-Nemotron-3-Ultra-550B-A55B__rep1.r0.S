.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Arguments:
     *   rdi = n
     *   xmm0 = alpha
     *   xmm1 = beta
     *   rsi = A
     *   rdx = B
     *   rcx = tmp
     *   r8  = x
     *   r9  = y
     */

    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n & -4 (largest multiple of 4 <= n) */
    xor     r10, r10            /* r10 = row index i = 0 */

.Louter:
    cmp     r10, rdi
    jge     .Lend               /* if i >= n, done */

    vxorpd  ymm2, ymm2, ymm2    /* accA = 0 */
    vxorpd  ymm3, ymm3, ymm3    /* accB = 0 */
    xor     r11, r11            /* r11 = column index j = 0 */

.Lvec:
    cmp     r11, rax
    jge     .Lscalar            /* if j >= n&~3, goto scalar cleanup */

    /* Load 4 elements of x */
    vmovupd ymm4, [r8 + r11*8]          /* ymm4 = x[j:j+3] */

    /* A * x */
    vmovupd ymm5, [rsi + r11*8]         /* ymm5 = A[i][j:j+3] */
    vmulpd  ymm5, ymm5, ymm4            /* ymm5 *= x */
    vaddpd  ymm2, ymm2, ymm5            /* accA += */

    /* B * x */
    vmovupd ymm5, [rdx + r11*8]         /* ymm5 = B[i][j:j+3] */
    vmulpd  ymm5, ymm5, ymm4            /* ymm5 *= x */
    vaddpd  ymm3, ymm3, ymm5            /* accB += */

    add     r11, 4
    jmp     .Lvec

.Lscalar:
    cmp     r11, rdi
    jge     .Lreduce

    /* Scalar multiply-add for remaining 1-3 columns */
    vmovsd  xmm4, [r8 + r11*8]          /* x[j] */
    vmovsd  xmm5, [rsi + r11*8]         /* A[i][j] */
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5            /* accA low lane += */

    vmovsd  xmm5, [rdx + r11*8]         /* B[i][j] */
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5            /* accB low lane += */

    inc     r11
    jmp     .Lscalar

.Lreduce:
    /* Reduce accA (ymm2) to scalar in xmm5 */
    vextractf128 xmm5, ymm2, 1          /* high 128 bits */
    vaddpd       xmm5, xmm5, xmm2       /* add low 128 bits (xmm2) */
    vhaddpd      xmm5, xmm5, xmm5       /* horizontal add -> both lanes = sum */
    vmovsd       [rcx + r10*8], xmm5    /* tmp[i] = sum(A_i * x) */

    /* Reduce accB (ymm3) to scalar in xmm4 */
    vextractf128 xmm4, ymm3, 1
    vaddpd       xmm4, xmm4, xmm3
    vhaddpd      xmm4, xmm4, xmm4       /* xmm4 = sum(B_i * x) */

    /* y[i] = alpha * tmp[i] + beta * sum(B_i * x) */
    vmulsd  xmm5, xmm5, xmm0            /* alpha * A_sum */
    vmulsd  xmm4, xmm4, xmm1            /* beta  * B_sum */
    vaddsd  xmm5, xmm5, xmm4
    vmovsd  [r9 + r10*8], xmm5          /* y[i] = result */

    /* Advance row pointers by n * sizeof(double) = n * 8 */
    lea     rsi, [rsi + rdi*8]
    lea     rdx, [rdx + rdi*8]

    inc     r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size gesummv, .-gesummv
