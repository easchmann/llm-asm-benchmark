/* call-id: 477473
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
 * Uses AVX only (no FMA, no AVX-512).  No callee-saved registers touched.
 */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    testq   %rdi, %rdi
    jle     .Lret                   /* n <= 0 : nothing to do          */

    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = row stride in bytes = 8*n */
    xorq    %r8, %r8                /* r8  = i = 0                     */
    movq    %rsi, %r9               /* r9  = &L[i*n]                   */

/* ---------------------------------------------------------------- */
/*  one row: dot product of L[i][0..i] with x[0..i]  (len = i+1)      */
/* ---------------------------------------------------------------- */
.Lrow:
    leaq    1(%r8), %r11            /* r11 = len = i + 1              */

    vxorpd  %ymm0, %ymm0, %ymm0     /* four independent accumulators  */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax              /* rax = j = 0                    */

    movq    %r11, %rsi
    andq    $-16, %rsi              /* rsi = len rounded down to 16    */
    jz      .Lafter16               /* (also sets ZF)                  */

    .p2align 4
.Lv16:
    vmovupd   (%r9,%rax,8), %ymm4
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%r9,%rax,8), %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%r9,%rax,8), %ymm6
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd 96(%r9,%rax,8), %ymm7
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rsi, %rax
    jl      .Lv16

.Lafter16:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %r11, %rsi
    andq    $-4, %rsi               /* rsi = len rounded down to 4     */

    .p2align 4
.Lv4:
    cmpq    %rsi, %rax
    jge     .Lv4done
    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lv4

.Lv4done:
    /* horizontal sum of ymm0 into xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar remainder (len & 3 elements) */
.Ltail:
    cmpq    %r11, %rax
    jge     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = acc                      */

    addq    %r10, %r9               /* advance to next row             */
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper
.Lret:
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
