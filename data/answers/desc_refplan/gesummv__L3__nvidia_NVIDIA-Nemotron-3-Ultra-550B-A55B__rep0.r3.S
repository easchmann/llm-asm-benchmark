/* gesummv.S - AVX2 implementation of gesummv */

.section .text
.balign 16
.globl gesummv
.type gesummv,@function
gesummv:
    /* Arguments (System V AMD64):
     * %rdi = n, %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y
     * %xmm0 = alpha, %xmm1 = beta
     */

    movq    %rdi, %rax                /* %rax = n */
    andq    $ -4, %rax                /* %rax = n & -4 (vector loop limit) */
    xorq    %r10, %r10                /* %r10 = row index i = 0 */

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2       /* clear A accumulator */
    vxorpd  %ymm3, %ymm3, %ymm3       /* clear B accumulator */
    xorq    %r11, %r11                /* %r11 = column index j = 0 */

    /* Vector loop: process 4 columns at a time */
.Lvec:
    cmpq    %r11, %rax
    jge     .Lreduce                  /* if j >= n & -4, exit vector loop */

    vmovupd (%r8, %r11, 8), %ymm4     /* load x[j..j+3] */
    vmovupd (%rsi, %r11, 8), %ymm5    /* load A[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5       /* A * x */
    vaddpd  %ymm5, %ymm2, %ymm2       /* accumulate A */

    vmovupd (%rdx, %r11, 8), %ymm5    /* load B[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5       /* B * x (reuse x in %ymm4) */
    vaddpd  %ymm5, %ymm3, %ymm3       /* accumulate B */

    addq    $4, %r11                  /* j += 4 */
    jmp     .Lvec

    /* Reduce vector accumulators to scalars in %xmm2/%xmm3 */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4     /* upper half of A sum */
    vaddpd  %xmm4, %xmm2, %xmm2       /* add lower + upper */
    vhaddpd %xmm2, %xmm2, %xmm2       /* horizontal add: %xmm2[0] = total A sum */

    vextractf128 $1, %ymm3, %xmm4     /* upper half of B sum */
    vaddpd  %xmm4, %xmm3, %xmm3       /* add lower + upper */
    vhaddpd %xmm3, %xmm3, %xmm3       /* horizontal add: %xmm3[0] = total B sum */

    /* Scalar loop: process remaining columns (if any) */
.Lscalar:
    cmpq    %r11, %rdi                /* compare j with n */
    jge     .Lstore                   /* if j >= n, exit scalar loop */

    vmovsd  (%r8, %r11, 8), %xmm4     /* load x[j] */
    vmovsd  (%rsi, %r11, 8), %xmm5    /* load A[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5       /* A * x */
    vaddsd  %xmm5, %xmm2, %xmm2       /* accumulate A */

    vmovsd  (%rdx, %r11, 8), %xmm5    /* load B[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5       /* B * x */
    vaddsd  %xmm5, %xmm3, %xmm3       /* accumulate B */

    incq    %r11                      /* j++ */
    jmp     .Lscalar

    /* Store results for row i */
.Lstore:
    vmovsd  %xmm2, (%rcx, %r10, 8)    /* tmp[i] = A-sum */
    vmulsd  %xmm0, %xmm2, %xmm4       /* alpha * A-sum */
    vmulsd  %xmm1, %xmm3, %xmm5       /* beta * B-sum */
    vaddsd  %xmm5, %xmm4, %xmm4       /* alpha*A + beta*B */
    vmovsd  %xmm4, (%r9, %r10, 8)     /* y[i] = result */

    /* Advance to next row */
    incq    %r10                      /* i++ */
    cmpq    %r10, %rdi                /* compare i with n */
    jge     .Lend                     /* if i >= n, done */

    /* %rsi += n*8, %rdx += n*8 (row stride) */
    leaq    (%rsi, %rdi, 8), %rsi
    leaq    (%rdx, %rdi, 8), %rdx
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size gesummv, .-gesummv
