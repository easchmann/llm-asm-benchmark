/* gesummv: y = alpha*A*x + beta*B*x   (call-id: 095492)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = B
 *   rcx = tmp
 *   r8  = x
 *   r9  = y
 *
 * Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  gesummv
    .type   gesummv,@function
gesummv:
    pushq   %rbx

    testq   %rdi, %rdi
    jle     .Lend                   /* n <= 0 : nothing to do */

    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = row stride in bytes = n*8 */
    xorq    %r11, %r11              /* r11 = i = 0 */

    /* ---------------- row loop ---------------- */
.Lrow:
    vxorpd  %xmm4, %xmm4, %xmm4     /* accA0 */
    vxorpd  %xmm5, %xmm5, %xmm5     /* accA1 */
    vxorpd  %xmm6, %xmm6, %xmm6     /* accB0 */
    vxorpd  %xmm7, %xmm7, %xmm7     /* accB1 */

    xorq    %rax, %rax              /* j = 0 */

    /* ---- 8 doubles per iteration ---- */
    movq    %rdi, %rbx
    subq    $8, %rbx                /* limit = n - 8 */
    cmpq    %rbx, %rax
    jg      .Lchk4

.L8:
    vmovupd (%r8,%rax,8), %ymm8             /* x[j   .. j+3] */
    vmovupd 32(%r8,%rax,8), %ymm9           /* x[j+4 .. j+7] */

    vmulpd  (%rsi,%rax,8), %ymm8, %ymm10    /* A row * x */
    vmulpd  32(%rsi,%rax,8), %ymm9, %ymm11
    vmulpd  (%rdx,%rax,8), %ymm8, %ymm12    /* B row * x */
    vmulpd  32(%rdx,%rax,8), %ymm9, %ymm13

    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm5, %ymm5
    vaddpd  %ymm12, %ymm6, %ymm6
    vaddpd  %ymm13, %ymm7, %ymm7

    addq    $8, %rax
    cmpq    %rbx, %rax
    jle     .L8

.Lchk4:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6

    /* ---- one more block of 4 doubles, if available ---- */
    movq    %rdi, %rbx
    subq    $4, %rbx                /* limit = n - 4 */
    cmpq    %rbx, %rax
    jg      .Lhoriz

    vmovupd (%r8,%rax,8), %ymm8
    vmulpd  (%rsi,%rax,8), %ymm8, %ymm10
    vmulpd  (%rdx,%rax,8), %ymm8, %ymm12
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm12, %ymm6, %ymm6
    addq    $4, %rax

.Lhoriz:
    /* horizontal sum of ymm4 -> xmm4 */
    vextractf128 $1, %ymm4, %xmm10
    vaddpd  %xmm10, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4

    /* horizontal sum of ymm6 -> xmm6 */
    vextractf128 $1, %ymm6, %xmm12
    vaddpd  %xmm12, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm12
    vaddsd  %xmm12, %xmm6, %xmm6

    /* ---- scalar remainder ---- */
.Lsc:
    cmpq    %rdi, %rax
    jge     .Lfinish
    vmovsd  (%r8,%rax,8), %xmm8
    vmulsd  (%rsi,%rax,8), %xmm8, %xmm10
    vmulsd  (%rdx,%rax,8), %xmm8, %xmm12
    vaddsd  %xmm10, %xmm4, %xmm4
    vaddsd  %xmm12, %xmm6, %xmm6
    incq    %rax
    jmp     .Lsc

.Lfinish:
    vmovsd  %xmm4, (%rcx,%r11,8)    /* tmp[i] = A[i]*x        */
    vmulsd  %xmm0, %xmm4, %xmm4     /* alpha * tmp[i]         */
    vmulsd  %xmm1, %xmm6, %xmm6     /* beta  * (B[i]*x)       */
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r11,8)     /* y[i]                   */

    addq    %r10, %rsi              /* next A row */
    addq    %r10, %rdx              /* next B row */
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Lend:
    vzeroupper
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
