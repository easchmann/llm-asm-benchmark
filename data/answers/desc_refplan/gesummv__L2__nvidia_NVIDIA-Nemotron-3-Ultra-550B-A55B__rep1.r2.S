.code64
.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n
     *   xmm0 = alpha
     *   xmm1 = beta
     *   rsi = A (n x n row-major)
     *   rdx = B (n x n row-major)
     *   rcx = tmp (scratch, length n)
     *   r8  = x (input vector, length n)
     *   r9  = y (output vector, length n)
     */

    movq    %rdi, %rax            /* rax = n */
    andq    $-4, %rax             /* rax = largest multiple of 4 <= n */
    xorq    %r10, %r10            /* r10 = row index i = 0 */

.Louter:
    cmpq    %r10, %rdi
    jge     .Lend                 /* if i >= n, done */

    vxorpd  %ymm2, %ymm2, %ymm2   /* accA = 0 (4 doubles) */
    vxorpd  %ymm3, %ymm3, %ymm3   /* accB = 0 */
    xorq    %r11, %r11            /* r11 = column index j = 0 */

.Lvec_loop:
    cmpq    %r11, %rax
    jge     .Lreduce              /* if j >= n&~3, go to reduction */

    /* Load 4 elements of x */
    vmovupd (%r8, %r11, 8), %ymm4          /* ymm4 = x[j:j+3] */

    /* A * x */
    vmovupd (%rsi, %r11, 8), %ymm5         /* ymm5 = A[i][j:j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5            /* ymm5 *= x */
    vaddpd  %ymm5, %ymm2, %ymm2            /* accA += */

    /* B * x */
    vmovupd (%rdx, %r11, 8), %ymm5         /* ymm5 = B[i][j:j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5            /* ymm5 *= x */
    vaddpd  %ymm5, %ymm3, %ymm3            /* accB += */

    addq    $4, %r11
    jmp     .Lvec_loop

.Lreduce:
    /* Reduce accA (ymm2) to scalar in xmm5 */
    vextractf128 $1, %ymm2, %xmm5          /* high 128 bits (lanes 2,3) */
    vaddpd       %xmm2, %xmm5, %xmm5       /* add low 128 bits (lanes 0,1) */
    vhaddpd      %xmm5, %xmm5, %xmm5       /* horizontal add -> both lanes = sum */

    /* Reduce accB (ymm3) to scalar in xmm4 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm3, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm4       /* xmm4 = sum(B_i * x) */

.Lscalar_loop:
    cmpq    %r11, %rdi
    jge     .Lstore               /* if j >= n, done with row */

    /* Scalar multiply-add for remaining 1-3 columns */
    vmovsd  (%r8, %r11, 8), %xmm6          /* x[j] */
    vmovsd  (%rsi, %r11, 8), %xmm7         /* A[i][j] */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5            /* accA += */

    vmovsd  (%rdx, %r11, 8), %xmm7         /* B[i][j] */
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4            /* accB += */

    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    /* tmp[i] = A_sum (intermediate A*x) */
    vmovsd  %xmm5, (%rcx, %r10, 8)

    /* y[i] = alpha * A_sum + beta * B_sum */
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
