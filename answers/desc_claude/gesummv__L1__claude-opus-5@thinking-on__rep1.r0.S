/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = B
 *   rcx = tmp   (scratch, final contents unchecked -> register reused)
 *   r8  = x
 *   r9  = y
 *
 * AVX (no FMA, no AVX-512).
 */

    .text
    .globl  gesummv
    .type   gesummv,@function
gesummv:
    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, %rax
    shl     $3, %rax                # row stride in bytes = n*8
    mov     %rdi, %r10              # rows remaining

.Lrow:
    /* accumulators: ymm2/ymm3 -> A.x , ymm4/ymm5 -> B.x */
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5

    xor     %r11, %r11              # j (element index)
    mov     %rdi, %rcx              # elements remaining in this row

    cmp     $8, %rcx
    jb      .Lskip8

.Lloop8:
    vmovupd (%r8,%r11,8), %ymm6
    vmovupd 32(%r8,%r11,8), %ymm7

    vmulpd  (%rsi,%r11,8), %ymm6, %ymm8
    vmulpd  32(%rsi,%r11,8), %ymm7, %ymm9
    vmulpd  (%rdx,%r11,8), %ymm6, %ymm10
    vmulpd  32(%rdx,%r11,8), %ymm7, %ymm11

    vaddpd  %ymm8,  %ymm2, %ymm2
    vaddpd  %ymm9,  %ymm3, %ymm3
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm5, %ymm5

    add     $8, %r11
    sub     $8, %rcx
    cmp     $8, %rcx
    jae     .Lloop8

.Lskip8:
    cmp     $4, %rcx
    jb      .Lskip4

    vmovupd (%r8,%r11,8), %ymm6
    vmulpd  (%rsi,%r11,8), %ymm6, %ymm8
    vmulpd  (%rdx,%r11,8), %ymm6, %ymm10
    vaddpd  %ymm8,  %ymm2, %ymm2
    vaddpd  %ymm10, %ymm4, %ymm4

    add     $4, %r11
    sub     $4, %rcx

.Lskip4:
    /* horizontal reduction of the two pairs of accumulators */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4

    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2 = sum A[i][.]*x[.]
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4     # xmm4 = sum B[i][.]*x[.]

    test    %rcx, %rcx
    jz      .Lnotail

.Ltail:
    vmovsd  (%r8,%r11,8), %xmm6
    vmulsd  (%rsi,%r11,8), %xmm6, %xmm8
    vmulsd  (%rdx,%r11,8), %xmm6, %xmm10
    vaddsd  %xmm8,  %xmm2, %xmm2
    vaddsd  %xmm10, %xmm4, %xmm4
    add     $1, %r11
    sub     $1, %rcx
    jnz     .Ltail

.Lnotail:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta  * (B.x)
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    add     $8, %r9
    add     %rax, %rsi
    add     %rax, %rdx
    dec     %r10
    jnz     .Lrow

    vzeroupper
.Lret:
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
