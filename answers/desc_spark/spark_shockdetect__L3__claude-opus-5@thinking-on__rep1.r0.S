    .section .rodata
    .align 16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LChalf:
    .double 0.5
.LCmtenth:
    .double -0.1

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Lret                       /* n <= 0: nothing to do */

    vmovapd .LCabs(%rip),    %xmm8      /* |x| mask            */
    vmovsd  .LChalf(%rip),   %xmm9      /* 0.5                 */
    vmovsd  .LCmtenth(%rip), %xmm10     /* -0.1                */

    movq    %rsi, %r8                   /* -> base of cell i-1 */
    xorl    %ecx, %ecx                  /* i = 0               */

.Lloop:
    /* ---- pressures ---- */
    vmovsd  32(%r8),  %xmm1             /* p(i-1) */
    vmovsd  88(%r8),  %xmm2             /* p(i)   */
    vmovsd  144(%r8), %xmm3             /* p(i+1) */

    /* condition 1: 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p) */
    vsubsd  %xmm1, %xmm3, %xmm4         /* p(i+1) - p(i-1)   */
    vandpd  %xmm8, %xmm4, %xmm4         /* |dp|              */
    vmulsd  %xmm9, %xmm4, %xmm4         /* 0.5*|dp|          */

    vminsd  %xmm2, %xmm1, %xmm5         /* min(p(i-1),p(i))  */
    vminsd  %xmm3, %xmm5, %xmm5         /* min of all three  */
    vmulsd  %xmm9, %xmm5, %xmm5         /* 0.5*min(p)        */

    vucomisd %xmm5, %xmm4
    jb      .Lzero                      /* lhs < rhs -> no shock */

    /* ---- condition 2: c^2 = gamma*p/max(rho,tiny) per cell ---- */
    vmovsd  (%r8),    %xmm5             /* rho(i-1)          */
    vmaxsd  %xmm0, %xmm5, %xmm5         /* max(rho,tiny)     */
    vmulsd  40(%r8), %xmm1, %xmm1       /* gamma*p           */
    vdivsd  %xmm5, %xmm1, %xmm1         /* c^2(i-1)          */

    vmovsd  56(%r8),  %xmm5             /* rho(i)            */
    vmaxsd  %xmm0, %xmm5, %xmm5
    vmulsd  96(%r8), %xmm2, %xmm2
    vdivsd  %xmm5, %xmm2, %xmm2         /* c^2(i)            */
    vminsd  %xmm2, %xmm1, %xmm1

    vmovsd  112(%r8), %xmm5             /* rho(i+1)          */
    vmaxsd  %xmm0, %xmm5, %xmm5
    vmulsd  152(%r8), %xmm3, %xmm3
    vdivsd  %xmm5, %xmm3, %xmm3         /* c^2(i+1)          */
    vminsd  %xmm3, %xmm1, %xmm1         /* min c^2           */

    vsqrtsd %xmm1, %xmm1, %xmm1         /* min c (sqrt is monotonic) */
    vmulsd  %xmm10, %xmm1, %xmm1        /* -0.1 * min c      */

    vmovsd  120(%r8), %xmm2             /* u(i+1)            */
    vsubsd  8(%r8), %xmm2, %xmm2        /* u(i+1) - u(i-1)   */
    vmulsd  %xmm9, %xmm2, %xmm2         /* 0.5*du            */

    vucomisd %xmm1, %xmm2
    ja      .Lzero                      /* lhs > rhs -> no shock */

    movq    $1, (%rdx,%rcx,8)
    jmp     .Lnext
.Lzero:
    movq    $0, (%rdx,%rcx,8)
.Lnext:
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Lret:
    ret
    .size   spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
