.code64
.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Arguments:
     *   %rdi = n
     *   %xmm0 = alpha
     *   %xmm1 = beta
     *   %rsi = A
     *   %rdx = B
     *   %rcx = tmp
     *   %r8  = x
     *   %r9  = y
     */

    movq    %rdi, %rax            /* %rax = n */
    andq    $-4, %rax             /* %rax = n & -4 (largest multiple of 4 <= n) */
    xorq    %r10, %r10            /* %r10 = row index i = 0 */

.Louter:
    cmpq    %r10, %rdi
    jge     .Lend                 /* if i >= n, done */

    vxorpd  %ymm2, %ymm2, %ymm2   /* accA = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* accB = 0 */
    xorq    %r11, %r11            /* %r11 = column index j = 0 */

.Lvec:
    cmpq    %r11, %rax
    jge     .Lscalar              /* if j >= n&~3, goto scalar cleanup */

    /* Load 4 elements of x */
    vmovupd (%r8, %r11, 8), %ymm4          /* %ymm4 = x[j:j+3] */

    /* A * x */
    vmovupd (%rsi, %r11, 8), %ymm5         /* %ymm5 = A[i][j:j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5            /* %ymm5 *= x */
    vaddpd  %ymm5, %ymm2, %ymm2            /* accA += */

    /* B * x */
    vmovupd (%rdx, %r11, 8), %ymm5         /* %ymm5 = B[i][j:j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5            /* %ymm5 *= x */
    vaddpd  %ymm5, %ymm3, %ymm3            /* accB += */

    addq    $4, %r11
    jmp     .Lvec

.Lscalar:
    cmpq    %r11, %rdi
    jge     .Lreduce

    /* Scalar multiply-add for remaining 1-3 columns */
    vmovsd  (%r8, %r11, 8), %xmm4          /* x[j] */
    vmovsd  (%rsi, %r11, 8), %xmm5         /* A[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2            /* accA low lane += */

    vmovsd  (%rdx, %r11, 8), %xmm5         /* B[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3            /* accB low lane += */

    incq    %r11
    jmp     .Lscalar

.Lreduce:
    /* Reduce accA (ymm2) to scalar in xmm5 */
    vextractf128 $1, %ymm2, %xmm5          /* high 128 bits */
    vaddpd       %xmm2, %xmm5, %xmm5       /* add low 128 bits (xmm2) */
    vhaddpd      %xmm5, %xmm5, %xmm5       /* horizontal add -> both lanes = sum */
    vmovsd       %xmm5, (%rcx, %r10, 8)    /* tmp[i] = sum(A_i * x) */

    /* Reduce accB (ymm3) to scalar in xmm4 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm3, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm4       /* xmm4 = sum(B_i * x) */

    /* y[i] = alpha * tmp[i] + beta * sum(B_i * x) */
    vmulsd  %xmm0, %xmm5, %xmm5            /* alpha * A_sum */
    vmulsd  %xmm1, %xmm4, %xmm4            /* beta  * B_sum */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9, %r10, 8)          /* y[i] = result */

    /* Advance row pointers by n * sizeof(double) = n * 8 */
    leaq    (%rsi, %rdi, 8), %rsi
    leaq    (%rdx, %rdi, 8), %rdx

    incq    %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size gesummv, .-gesummv
