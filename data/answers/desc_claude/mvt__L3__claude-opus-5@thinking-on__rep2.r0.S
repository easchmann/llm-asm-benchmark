/* mvt: x1 += A * y_1 ;  x2 += A^T * y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Single pass over A: for every row i we
 *   - accumulate  dot(A[i][*], y_1[*])  -> x1[i]
 *   - do an axpy   x2[*] += A[i][*] * y_2[i]
 * which produces exactly the transpose-product in x2.
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13

    test    %rdi, %rdi
    jle     .Lret

    lea     0(,%rdi,8), %rbx        /* row stride in bytes = n*8        */
    mov     %r9,  %r10              /* r10 = pointer to current row     */
    xor     %rax, %rax              /* i = 0                            */

    mov     %rdi, %r12
    and     $-8,  %r12              /* limit for 8-wide body            */
    mov     %rdi, %r13
    and     $-4,  %r13              /* limit for 4-wide body            */

    .p2align 4
.Lrow:
    vbroadcastsd (%r8,%rax,8), %ymm3        /* ymm3 = y_2[i] broadcast  */
    vxorpd  %ymm0, %ymm0, %ymm0             /* accumulators for x1[i]   */
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %r11, %r11                      /* j = 0                    */

    cmp     %r12, %r11
    jae     .Lj4chk

    .p2align 4
.Lj8:
    vmovupd (%r10,%r11,8),   %ymm4
    vmovupd 32(%r10,%r11,8), %ymm5

    /* dot product part */
    vmulpd  (%rcx,%r11,8),   %ymm4, %ymm6
    vmulpd  32(%rcx,%r11,8), %ymm5, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1

    /* axpy part: x2[j..] += A[i][j..] * y_2[i] */
    vmulpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  (%rdx,%r11,8),   %ymm4, %ymm4
    vaddpd  32(%rdx,%r11,8), %ymm5, %ymm5
    vmovupd %ymm4, (%rdx,%r11,8)
    vmovupd %ymm5, 32(%rdx,%r11,8)

    add     $8, %r11
    cmp     %r12, %r11
    jb      .Lj8

.Lj4chk:
    cmp     %r13, %r11
    jae     .Lreduce

    .p2align 4
.Lj4:
    vmovupd (%r10,%r11,8), %ymm4
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)
    add     $4, %r11
    cmp     %r13, %r11
    jb      .Lj4

.Lreduce:
    /* horizontal sum of ymm0 + ymm1 into xmm0 (scalar) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     %rdi, %r11
    jae     .Lrowend

    .p2align 4
.Lj1:
    vmovsd  (%r10,%r11,8), %xmm4
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)
    inc     %r11
    cmp     %rdi, %r11
    jb      .Lj1

.Lrowend:
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)

    add     %rbx, %r10
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lrow

    vzeroupper
.Lret:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
