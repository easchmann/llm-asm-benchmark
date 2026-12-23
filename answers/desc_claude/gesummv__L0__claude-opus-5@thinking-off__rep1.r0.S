    .text
    .globl gesummv
    .type gesummv, @function

/* void gesummv(long n, double alpha, double beta,
                const double *A, const double *B,
                double *tmp, const double *x, double *y)
   rdi = n
   xmm0 = alpha
   xmm1 = beta
   rsi = A
   rdx = B
   rcx = tmp
   r8  = x
   r9  = y
*/

gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    /* broadcast alpha / beta */
    vbroadcastsd %xmm0, %ymm14      /* not strictly needed, keep scalars */
    vmovapd %xmm0, %xmm12           /* alpha scalar */
    vmovapd %xmm1, %xmm13           /* beta  scalar */

    movq    %rdi, %r10              /* n */
    movq    %rsi, %r11              /* A row pointer */
    movq    %rdx, %rbx              /* B row pointer */
    xorq    %r12, %r12              /* i = 0 */

    /* row byte stride = n*8 */
    movq    %r10, %r13
    shlq    $3, %r13                /* stride */

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc A 0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc A 1 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* acc B 0 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* acc B 1 */

    xorq    %r14, %r14              /* j = 0 */

    movq    %r10, %r15
    andq    $-8, %r15               /* n rounded down to multiple of 8 */
    je      .Ltail4_check

.Lj_loop8:
    vmovupd (%r8,%r14,8), %ymm4
    vmovupd 32(%r8,%r14,8), %ymm5

    vmovupd (%r11,%r14,8), %ymm6
    vmovupd 32(%r11,%r14,8), %ymm7
    vmovupd (%rbx,%r14,8), %ymm8
    vmovupd 32(%rbx,%r14,8), %ymm9

    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8
    vmulpd  %ymm5, %ymm9, %ymm9

    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3

    addq    $8, %r14
    cmpq    %r15, %r14
    jb      .Lj_loop8

.Ltail4_check:
    /* process remaining 4-element chunk if available */
    movq    %r10, %r15
    andq    $-4, %r15
    cmpq    %r15, %r14
    jae     .Ltail1_check

.Lj_loop4:
    vmovupd (%r8,%r14,8), %ymm4
    vmovupd (%r11,%r14,8), %ymm6
    vmovupd (%rbx,%r14,8), %ymm8
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm8, %ymm2, %ymm2
    addq    $4, %r14
    cmpq    %r15, %r14
    jb      .Lj_loop4

.Ltail1_check:
    /* horizontal reduce */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2

    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     /* sumA */

    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     /* sumB */

    cmpq    %r10, %r14
    jae     .Lrow_finish

.Lj_loop1:
    vmovsd  (%r8,%r14,8), %xmm4
    vmovsd  (%r11,%r14,8), %xmm6
    vmovsd  (%rbx,%r14,8), %xmm8
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm2, %xmm2
    incq    %r14
    cmpq    %r10, %r14
    jb      .Lj_loop1

.Lrow_finish:
    /* tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB */
    vmovsd  %xmm0, (%rcx,%r12,8)
    vmulsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r12,8)

    addq    %r13, %r11
    addq    %r13, %rbx
    incq    %r12
    cmpq    %r10, %r12
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
