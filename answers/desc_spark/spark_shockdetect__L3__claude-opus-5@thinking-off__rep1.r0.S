    .text
    .globl spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 * cell i base = q + 56*(i+1); fields: 0 rho, 8 u, 32 p, 40 gamma
 */
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .Lhalf(%rip), %xmm6         /* 0.5  */
    vmovsd  .Lmtenth(%rip), %xmm7       /* -0.1 */
    vmovapd .Labsmask(%rip), %xmm9      /* |x| mask */
    xorq    %rcx, %rcx                  /* i = 0 */
    /* rsi points at cell -1, i.e. the base for i = 0 */

.Lloop:
    /* ---- pressures ---- */
    vmovsd  32(%rsi), %xmm1             /* p(i-1) */
    vmovsd  88(%rsi), %xmm2             /* p(i)   */
    vmovsd  144(%rsi), %xmm3            /* p(i+1) */

    vminsd  %xmm2, %xmm1, %xmm4
    vminsd  %xmm3, %xmm4, %xmm4         /* pmin */

    vsubsd  %xmm1, %xmm3, %xmm5         /* p(i+1) - p(i-1) */
    vandpd  %xmm9, %xmm5, %xmm5         /* |.| */
    vmulsd  %xmm6, %xmm5, %xmm5         /* 0.5*|dp|   */
    vmulsd  %xmm6, %xmm4, %xmm4         /* 0.5*pmin   */

    vcmpnltsd %xmm4, %xmm5, %xmm5       /* 0.5|dp| >= 0.5*pmin ? */
    vmovmskpd %xmm5, %eax
    testl   $1, %eax
    je      .Lnoshock

    /* ---- sound speeds: c = sqrt(gamma*p/max(rho,tiny)) ---- */
    vmovsd  0(%rsi), %xmm8
    vmaxsd  %xmm0, %xmm8, %xmm8
    vmulsd  40(%rsi), %xmm1, %xmm1
    vdivsd  %xmm8, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1         /* c(i-1) */

    vmovsd  56(%rsi), %xmm8
    vmaxsd  %xmm0, %xmm8, %xmm8
    vmulsd  96(%rsi), %xmm2, %xmm2
    vdivsd  %xmm8, %xmm2, %xmm2
    vsqrtsd %xmm2, %xmm2, %xmm2         /* c(i)   */

    vmovsd  112(%rsi), %xmm8
    vmaxsd  %xmm0, %xmm8, %xmm8
    vmulsd  152(%rsi), %xmm3, %xmm3
    vdivsd  %xmm8, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3         /* c(i+1) */

    vminsd  %xmm2, %xmm1, %xmm4
    vminsd  %xmm3, %xmm4, %xmm4         /* cmin */
    vmulsd  %xmm7, %xmm4, %xmm4         /* -0.1*cmin */

    vmovsd  120(%rsi), %xmm5            /* u(i+1) */
    vsubsd  8(%rsi), %xmm5, %xmm5       /* u(i+1) - u(i-1) */
    vmulsd  %xmm6, %xmm5, %xmm5         /* 0.5*du */

    vcmplesd %xmm4, %xmm5, %xmm5        /* 0.5*du <= -0.1*cmin ? */
    vmovmskpd %xmm5, %eax
    testl   $1, %eax
    je      .Lnoshock

    movq    $1, (%rdx,%rcx,8)
    jmp     .Lnext

.Lnoshock:
    movq    $0, (%rdx,%rcx,8)

.Lnext:
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
