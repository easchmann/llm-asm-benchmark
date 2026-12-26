/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * n     -> %rdi
 * alpha -> %xmm0
 * beta  -> %xmm1
 * A     -> %rsi
 * B     -> %rdx
 * tmp   -> %rcx   (unused; scratch, free to clobber)
 * x     -> %r8
 * y     -> %r9
 *
 * Both dot products (row of A with x, row of B with x) are accumulated in a
 * single pass over the row so that x is read only once per row.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    test    %rdi, %rdi
    jle     .Lret                   /* n <= 0 : nothing to do */

    vmovapd %xmm0, %xmm6            /* alpha */
    vmovapd %xmm1, %xmm7            /* beta  */

    mov     %rdi, %rax
    and     $-8, %rax               /* limit8 = n & ~7 */
    mov     %rdi, %r11
    and     $-4, %r11               /* limit4 = n & ~3 */

    xor     %r10, %r10              /* i = 0 */

/* ---------------- row loop ---------------- */
.Louter:
    vxorpd  %xmm2, %xmm2, %xmm2     /* accA0 (zeroes full ymm2) */
    vxorpd  %xmm3, %xmm3, %xmm3     /* accB0 */
    vxorpd  %xmm8, %xmm8, %xmm8     /* accA1 */
    vxorpd  %xmm9, %xmm9, %xmm9     /* accB1 */

    xor     %rcx, %rcx              /* j = 0 */
    cmp     $0, %rax
    je      .L4check

/* -------- main loop: 8 doubles per iteration -------- */
.L8loop:
    vmovupd (%r8,%rcx,8),  %ymm4            /* x[j..j+3]   */
    vmovupd 32(%r8,%rcx,8), %ymm10          /* x[j+4..j+7] */

    vmovupd (%rsi,%rcx,8),  %ymm5           /* A row */
    vmovupd 32(%rsi,%rcx,8), %ymm11
    vmulpd  %ymm4,  %ymm5,  %ymm5
    vmulpd  %ymm10, %ymm11, %ymm11
    vaddpd  %ymm5,  %ymm2,  %ymm2
    vaddpd  %ymm11, %ymm8,  %ymm8

    vmovupd (%rdx,%rcx,8),  %ymm5           /* B row */
    vmovupd 32(%rdx,%rcx,8), %ymm11
    vmulpd  %ymm4,  %ymm5,  %ymm5
    vmulpd  %ymm10, %ymm11, %ymm11
    vaddpd  %ymm5,  %ymm3,  %ymm3
    vaddpd  %ymm11, %ymm9,  %ymm9

    add     $8, %rcx
    cmp     %rax, %rcx
    jb      .L8loop

/* -------- at most one 4-wide block remains -------- */
.L4check:
    cmp     %r11, %rcx
    jae     .Lhsum

    vmovupd (%r8,%rcx,8),  %ymm4
    vmovupd (%rsi,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $4, %rcx

/* -------- horizontal reduction -------- */
.Lhsum:
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3

    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2             /* sA (scalar) */

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3             /* sB (scalar) */

/* -------- scalar tail (0..3 elements) -------- */
.Ltail:
    cmp     %rdi, %rcx
    jae     .Lstore
    vmovsd  (%r8,%rcx,8),  %xmm4
    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    inc     %rcx
    jmp     .Ltail

/* -------- y[i] = alpha*sA + beta*sB -------- */
.Lstore:
    vmulsd  %xmm6, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    lea     (%rsi,%rdi,8), %rsi             /* advance to next row of A */
    lea     (%rdx,%rdi,8), %rdx             /* advance to next row of B */
    inc     %r10
    cmp     %rdi, %r10
    jb      .Louter

    vzeroupper
.Lret:
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
