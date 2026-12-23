    .text
    .globl bicg
    .type   bicg, @function

/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
   A is n x m row-major, s/p have m elements, q/r have n elements. */

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15          /* r15 = r */

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    /* ---- zero s[0..m-1] ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rdi, %r10
    andq    $-4, %r10               /* m rounded down to multiple of 4 */
    jmp     .Lzchk4
.Lzloop4:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
.Lzchk4:
    cmpq    %r10, %rax
    jb      .Lzloop4
    jmp     .Lzchk1
.Lzloop1:
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
.Lzchk1:
    cmpq    %rdi, %rax
    jb      .Lzloop1

    /* ---- main loop over rows ---- */
    xorq    %r11, %r11              /* i = 0 */
    movq    %rdx, %r12              /* Arow = A */
    leaq    (,%rdi,8), %r13         /* row stride in bytes = m*8 */
    movq    %rdi, %r14
    andq    $-4, %r14               /* m4 = m & ~3 */

.Lrow:
    /* broadcast r[i] */
    vbroadcastsd (%r15,%r11,8), %ymm3

    vxorpd  %ymm1, %ymm1, %ymm1     /* q accumulator (4 lanes) */
    vxorpd  %xmm2, %xmm2, %xmm2     /* q scalar tail accumulator */

    xorq    %rbx, %rbx              /* j = 0 */
    jmp     .Lcol4chk
.Lcol4:
    vmovupd (%r12,%rbx,8), %ymm4        /* A[i][j..j+3] */
    vmovupd (%r9,%rbx,8), %ymm5         /* p[j..j+3] */
    vfmadd231pd %ymm5, %ymm4, %ymm1     /* q_acc += A*p */
    vmovupd (%rcx,%rbx,8), %ymm6        /* s[j..j+3] */
    vfmadd231pd %ymm3, %ymm4, %ymm6     /* s += r[i]*A */
    vmovupd %ymm6, (%rcx,%rbx,8)
    addq    $4, %rbx
.Lcol4chk:
    cmpq    %r14, %rbx
    jb      .Lcol4

    jmp     .Lcol1chk
.Lcol1:
    vmovsd  (%r12,%rbx,8), %xmm4
    vmovsd  (%r9,%rbx,8), %xmm5
    vfmadd231sd %xmm5, %xmm4, %xmm2
    vmovsd  (%rcx,%rbx,8), %xmm6
    vfmadd231sd %xmm3, %xmm4, %xmm6
    vmovsd  %xmm6, (%rcx,%rbx,8)
    addq    $1, %rbx
.Lcol1chk:
    cmpq    %rdi, %rbx
    jb      .Lcol1

    /* horizontal sum of ymm1 plus xmm2 -> q[i] */
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm0         /* [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r11,8)

    addq    %r13, %r12                  /* next row */
    addq    $1, %r11
    cmpq    %rsi, %r11
    jb      .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
