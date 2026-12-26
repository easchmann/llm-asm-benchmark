    .text
    .globl mvt
    .type mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

   For each row i:
       acc = 0
       for j: acc      += A[i][j] * y_1[j]
              x2[j]    += A[i][j] * y_2[i]
       x1[i] += acc
*/

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10          /* n */
    mov     %r9,  %r11          /* A row pointer */
    xor     %rbx, %rbx          /* i = 0 */

    /* vectorized tail count: nv = n & ~3 */
    mov     %r10, %r14
    and     $-4,  %r14          /* number of elems handled by 4-wide loop */

.Lrow:
    /* broadcast y_2[i] */
    vbroadcastsd (%r8,%rbx,8), %ymm3

    vxorpd  %xmm4, %xmm4, %xmm4     /* acc0 (ymm4) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* acc1 (ymm5) */

    xor     %r12, %r12              /* j = 0 */

    /* ---- 8-wide main loop ---- */
    mov     %r10, %r13
    and     $-8,  %r13
    test    %r13, %r13
    je      .Lv4_pre

.Lv8:
    vmovupd (%r11,%r12,8),   %ymm0      /* A[i][j..j+3] */
    vmovupd 32(%r11,%r12,8), %ymm1      /* A[i][j+4..j+7] */

    vmovupd (%rcx,%r12,8),   %ymm6      /* y_1[j..] */
    vmovupd 32(%rcx,%r12,8), %ymm7
    vfmadd231pd %ymm0, %ymm6, %ymm4     /* acc0 += A*y1 */
    vfmadd231pd %ymm1, %ymm7, %ymm5

    vmovupd (%rdx,%r12,8),   %ymm8      /* x2[j..] */
    vmovupd 32(%rdx,%r12,8), %ymm9
    vfmadd231pd %ymm0, %ymm3, %ymm8     /* x2 += A*y2[i] */
    vfmadd231pd %ymm1, %ymm3, %ymm9
    vmovupd %ymm8, (%rdx,%r12,8)
    vmovupd %ymm9, 32(%rdx,%r12,8)

    add     $8, %r12
    cmp     %r13, %r12
    jb      .Lv8

.Lv4_pre:
    /* ---- 4-wide loop for remaining multiple-of-4 chunk ---- */
    cmp     %r14, %r12
    jae     .Lv4_end

.Lv4:
    vmovupd (%r11,%r12,8), %ymm0
    vmovupd (%rcx,%r12,8), %ymm6
    vfmadd231pd %ymm0, %ymm6, %ymm4

    vmovupd (%rdx,%r12,8), %ymm8
    vfmadd231pd %ymm0, %ymm3, %ymm8
    vmovupd %ymm8, (%rdx,%r12,8)

    add     $4, %r12
    cmp     %r14, %r12
    jb      .Lv4

.Lv4_end:
    /* horizontal reduce acc0+acc1 */
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0          /* xmm0 = acc scalar */

    /* ---- scalar remainder ---- */
    cmp     %r10, %r12
    jae     .Lrow_store

.Lscal:
    vmovsd  (%r11,%r12,8), %xmm1         /* a = A[i][j] */
    vmovsd  (%rcx,%r12,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0      /* acc += a*y_1[j] */

    vmovsd  (%rdx,%r12,8), %xmm2
    vfmadd231sd %xmm1, %xmm3, %xmm2      /* x2[j] += a*y_2[i] */
    vmovsd  %xmm2, (%rdx,%r12,8)

    inc     %r12
    cmp     %r10, %r12
    jb      .Lscal

.Lrow_store:
    vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rbx,8)

    /* advance to next row */
    lea     (%r11,%r10,8), %r11
    inc     %rbx
    cmp     %r10, %rbx
    jb      .Lrow

    vzeroupper

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
