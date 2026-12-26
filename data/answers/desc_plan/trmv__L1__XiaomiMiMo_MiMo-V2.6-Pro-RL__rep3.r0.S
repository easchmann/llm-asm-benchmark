/* trmv(long n, const double *L, const double *x, double *y)
 *   y[i] = sum_{j=0..i} L[i][j] * x[j],   L row-major n x n, lower triangle only.
 *
 * x86-64 System V, GNU assembler, AT&T syntax.  AVX / SSE2 only (no FMA, no AVX-512).
 * Registers:
 *   rdi = n (constant),  rsi = pL_row (L + 8*i*n),  rdx = x (constant),  rcx = yp = &y[i]
 *   r8  = 8*n (row stride),  rax = m = i+1 (row length / loop driver)
 *   r9  = L scan pointer,  r10 = x scan pointer,  r11 = 8-element block counter
 *   ymm0 = acc0, ymm1 = acc1 (4-lane), ymm4 = accT (2-lane tail), xmm8 = scalar tail acc
 *   ymm2/ymm3 = L scratch, ymm6/ymm7 = x scratch, xmm2/xmm3/xmm5 scratch at reduction
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        testq   %rdi, %rdi
        jle     .Ldone                 /* n <= 0: no-op (spec says n >= 1) */

        movq    %rdi, %r8
        shlq    $3, %r8                /* r8 = 8*n = byte stride between rows of L */

        movq    $1, %rax               /* m = i+1, starts at 1 */

        .p2align 4
.Lrows:                                /* executes exactly n times: m = 1 .. n */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm8, %ymm8, %ymm8

        movq    %rsi, %r9              /* scan L[i][0..] */
        movq    %rdx, %r10             /* scan x[0..] */

        movq    %rax, %r11
        shrq    $3, %r11               /* blocks = m >> 3 */
        testq   %r11, %r11
        jz      .LlayerB

        .p2align 4
.Lblock8:                              /* 8 elements per iteration */
        vmovupd (%r9),    %ymm2        /* L[i][j..j+3] */
        vmovupd 32(%r9),  %ymm3        /* L[i][j+4..j+7] */
        vmovupd (%r10),   %ymm6        /* x[j..j+3] */
        vmovupd 32(%r10), %ymm7        /* x[j+4..j+7] */
        vmulpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0    /* two independent accumulation chains */
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r9
        addq    $64, %r10
        decq    %r11
        jnz     .Lblock8

.LlayerB:                              /* one 4-wide step iff (m & 7) >= 4 */
        testq   $4, %rax
        jz      .Ltail2
        vmovupd (%r9),  %ymm2
        vmovupd (%r10), %ymm6
        vmulpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r9
        addq    $32, %r10

.Ltail2:                               /* 2-wide tail: m & 2 */
        testq   $2, %rax
        jz      .Ltail1
        vmovupd (%r9),  %xmm5
        vmovupd (%r10), %xmm6
        vmulpd  %xmm6, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4    /* two-lane accumulate into accT */
        addq    $16, %r9
        addq    $16, %r10

.Ltail1:                               /* scalar tail: m & 1 (last element of the row) */
        testq   $1, %rax
        jz      .Lreduce
        vmovsd  (%r9),  %xmm5
        vmovsd  (%r10), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm8, %xmm8    /* separate acc: vaddsd would clobber accT lane 1 */

.Lreduce:
        vaddpd      %ymm1, %ymm0, %ymm0        /* acc0 = acc0 + acc1 */
        vextractf128 $1, %ymm0, %xmm2          /* high 128 bits */
        vaddpd      %xmm2, %xmm0, %xmm0        /* [a+c, b+d] */
        vpermilpd   $1, %xmm0, %xmm3           /* swap lanes */
        vaddsd      %xmm3, %xmm0, %xmm0        /* lane0 = a+b+c+d */
        vpermilpd   $1, %xmm4, %xmm5
        vaddsd      %xmm5, %xmm4, %xmm4        /* lane0 = t0+t1 */
        vaddsd      %xmm4, %xmm0, %xmm0
        vaddsd      %xmm8, %xmm0, %xmm0        /* plus the scalar tail product */
        vmovsd      %xmm0, (%rcx)              /* store y[i] */

        addq    $8, %rcx                       /* yp += 8 */
        addq    %r8, %rsi                      /* pL_row += 8*n */
        incq    %rax                           /* m += 1  ->  i+1 */
        cmpq    %rdi, %rax
        jle     .Lrows

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
