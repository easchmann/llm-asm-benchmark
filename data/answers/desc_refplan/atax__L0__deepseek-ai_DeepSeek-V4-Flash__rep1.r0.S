/* atax.S — x86-64 AT&T syntax, System V calling convention */

    .text
    .globl atax

/* void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
   rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
   Uses only caller-saved registers. */

atax:
    /* ---- Step 1: Clear y[0..n-1] ---- */
    movq    %rsi, %r10          /* j = n */
    movq    %rsi, %r11
    andq    $-4, %r11           /* r11 = n & ~3 = vector end */

    xorl    %eax, %eax          /* zero for scalar store */
    vxorpd  %ymm0, %ymm0, %ymm0 /* zero for 4-double store */

    /* Vector part: j in [0, r11) step 4 */
    xorl    %r10d, %r10d        /* j = 0 */
.Lclear_vec:
    cmpq    %r11, %r10
    jge     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec

.Lclear_scalar:
    cmpq    %rsi, %r10
    jge     .Lclear_done
    movsd   %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar
.Lclear_done:

    /* ---- Main row loop: i = m down to 0 ---- */
    movq    %rdi, %rdi          /* i is just rdi */
    /* rdx already points to A[0] */
    /* r9 already points to tmp[0] */

.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone              /* if m <= 0, finish (shouldn't happen but safe) */

    /* ---- Step 2a: dot product tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm1, %ymm1, %ymm1 /* accumulator for vector part */
    xorl    %r10d, %r10d        /* j = 0 */

.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_vec_end
    vmovupd (%rdx,%r10,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm3   /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec

.Ldot_vec_end:
    /* reduce ymm1 to scalar sum (4 lanes) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1    /* low 128 holds sum of 4 */
    vpermilpd $1, %xmm1, %xmm2     /* swap high/low */
    vaddsd  %xmm2, %xmm1, %xmm0    /* scalar result in xmm0 */

    /* scalar remainder */
    cmpq    %rsi, %r10
    jge     .Ldot_done
.Ldot_scalar:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmovsd  (%rcx,%r10,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Ldot_scalar
.Ldot_done:

    /* ---- Step 2b: store tmp[i] ---- */
    vmovsd  %xmm0, (%r9)        /* store scalar result */
    /* also broadcast for the update loop: keep in ymm0 */

    vbroadcastsd (%r9), %ymm4   /* s = tmp[i] in all 4 lanes */

    /* ---- Step 2c: y[j] += A[i][j] * s ---- */
    xorl    %r10d, %r10d        /* j = 0 */

.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_vec_end
    vmovupd (%rdx,%r10,8), %ymm5     /* A[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5      /* A[i][j..j+3] * s */
    vmovupd (%r8,%r10,8), %ymm2      /* y[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec

.Lupd_vec_end:
    cmpq    %rsi, %r10
    jge     .Lupd_done
.Lupd_scalar:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2      /* A[i][j] * s (scalar) */
    vmovsd  (%r8,%r10,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lupd_scalar
.Lupd_done:

    /* ---- Step 2d: advance pointers and loop ---- */
    leaq    (%rdx,%rsi,8), %rdx   /* rdx += 8*n */
    addq    $8, %r9               /* r9 += 8 */
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
