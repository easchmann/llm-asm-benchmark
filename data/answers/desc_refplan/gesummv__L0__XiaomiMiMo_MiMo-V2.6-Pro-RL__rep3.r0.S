/*
 * gesummv(n, alpha, beta, A, B, tmp, x, y)
 *
 * Layout (all row-major, 8-byte doubles):
 *   A, B : n x n matrices, element (i,j) at index i*n + j
 *   tmp, x, y : n-element vectors
 */

        .text
        .globl  gesummv
        .type   gesummv, @function

/*
 * System V argument registers:
 *   %rdi = n                 %xmm0 = alpha
 *   %rsi = A (row pointer)   %xmm1 = beta
 *   %rdx = B (row pointer)
 *   %rcx = tmp
 *   %r8  = x
 *   %r9  = y
 *
 * Scratch:
 *   %rax = vector limit (n & ~3)
 *   %r10 = row index i
 *   %r11 = column index j
 *   %ymm2 / %ymm3 = lane-wise partial sums for A and B
 *   %ymm4 / %ymm5 = temporaries
 */

        .p2align 4
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 = vector-loop limit */
        xorl    %r10d, %r10d            /* i = 0 */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* tmp_acc = 0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* y_acc   = 0 */
        xorl    %r11d, %r11d            /* j = 0 */

        .p2align 4
.Lvec:
        cmpq    %rax, %r11
        jae     .Lvec_end

        vmovupd (%r8,%r11,8), %ymm4                 /* x[j..j+3] */
        vmovupd (%rsi,%r11,8), %ymm5                /* A[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2                 /* accA += A row * x */
        vmovupd (%rdx,%r11,8), %ymm5                /* B[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3                 /* accB += B row * x */

        addq    $4, %r11
        jmp     .Lvec

.Lvec_end:
        /* reduce ymm2 lanes to a scalar in xmm2 */
        vextractf128 $1, %ymm2, %xmm4               /* hi 128 -> xmm4 */
        vaddpd  %xmm2, %xmm4, %xmm4                 /* 2-lane partials */
        vpermilpd $1, %xmm4, %xmm2                  /* lane1 -> lane0 */
        vaddsd  %xmm4, %xmm2, %xmm2                 /* full sum in xmm2 */

        /* reduce ymm3 lanes to a scalar in xmm3 */
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm3, %xmm5, %xmm5
        vpermilpd $1, %xmm5, %xmm3
        vaddsd  %xmm5, %xmm3, %xmm3

        /* scalar remainder: j = (n & ~3) .. n-1 */
        .p2align 4
.Lsca:
        cmpq    %rdi, %r11
        jge     .Lsca_end

        vmovsd  (%rsi,%r11,8), %xmm4                 /* A[i][j] */
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4           /* * x[j]  */
        vaddsd  %xmm4, %xmm2, %xmm2                  /* accA    */
        vmovsd  (%rdx,%r11,8), %xmm4                 /* B[i][j] */
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4           /* * x[j]  */
        vaddsd  %xmm4, %xmm3, %xmm3                  /* accB    */

        addq    $1, %r11
        jmp     .Lsca

.Lsca_end:
        vmovsd  %xmm2, (%rcx,%r10,8)                 /* tmp[i] = accA */
        vmulsd  %xmm2, %xmm0, %xmm4                  /* alpha * tmp[i] */
        vmulsd  %xmm3, %xmm1, %xmm5                  /* beta  * accB   */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)                  /* y[i] = ... */

        leaq    (%rsi,%rdi,8), %rsi                  /* next row of A */
        leaq    (%rdx,%rdi,8), %rdx                  /* next row of B */
        addq    $1, %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv
