    .text
    .globl spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
     rdi = n
     rsi = q      (points at cell -1, i.e. Q(i,v) = q[7*(i+1)+v])
     xmm0 = tiny
     rdx = shock

   Cell stride = 7 doubles = 56 bytes.
   Field byte offsets inside a cell:
     DENS 0, VELX 8, VELY 16, VELZ 24, PRES 32, GAMC 40, RHOE 48

   With r8 = 56*i, relative to rsi:
     cell i-1 base =   0 + r8
     cell i   base =  56 + r8
     cell i+1 base = 112 + r8
*/

spark_shockdetect:
    .cfi_startproc

    vmovapd     %xmm0, %xmm7                 /* xmm7 = tiny */

    /* ---- c(-1) -> xmm1 ---- */
    vmovsd      0(%rsi), %xmm0               /* dens(-1) */
    vmaxsd      %xmm7, %xmm0, %xmm0          /* r > tiny ? r : tiny */
    vmovsd      40(%rsi), %xmm1              /* gamc(-1) */
    vmulsd      32(%rsi), %xmm1, %xmm1       /* gamc*pres */
    vdivsd      %xmm0, %xmm1, %xmm1
    vsqrtsd     %xmm1, %xmm1, %xmm1          /* c[-1] */

    /* ---- c(0) -> xmm2 ---- */
    vmovsd      56(%rsi), %xmm0              /* dens(0) */
    vmaxsd      %xmm7, %xmm0, %xmm0
    vmovsd      96(%rsi), %xmm2              /* gamc(0) */
    vmulsd      88(%rsi), %xmm2, %xmm2       /* gamc*pres */
    vdivsd      %xmm0, %xmm2, %xmm2
    vsqrtsd     %xmm2, %xmm2, %xmm2          /* c[0] */

    vmovsd      .Lhalf(%rip), %xmm8          /* 0.5  */
    vmovsd      .Lmtenth(%rip), %xmm9        /* -0.1 */
    vmovapd     .Labsmask(%rip), %xmm13      /* |x| mask */

    xorl        %eax, %eax                   /* i = 0       */
    xorl        %r8d, %r8d                   /* off = 56*i  */

    .p2align 4
.Lloop:
    /* ---- c(i+1) -> xmm3 ---- */
    vmovsd      112(%rsi,%r8), %xmm0         /* dens(i+1) */
    vmaxsd      %xmm7, %xmm0, %xmm0
    vmovsd      152(%rsi,%r8), %xmm3         /* gamc(i+1) */
    vmulsd      144(%rsi,%r8), %xmm3, %xmm3  /* gamc*pres */
    vdivsd      %xmm0, %xmm3, %xmm3
    vsqrtsd     %xmm3, %xmm3, %xmm3          /* c[i+1] */

    /* minc = min(c[i-1], c[i], c[i+1]) */
    vminsd      %xmm2, %xmm1, %xmm4
    vminsd      %xmm3, %xmm4, %xmm4

    /* pressures */
    vmovsd      32(%rsi,%r8), %xmm5          /* p[i-1] */
    vmovsd      144(%rsi,%r8), %xmm6         /* p[i+1] */
    vminsd      88(%rsi,%r8), %xmm5, %xmm10  /* min(p[i-1], p[i]) */
    vminsd      %xmm6, %xmm10, %xmm10        /* minp */

    /* gradp = |0.5*(p[i+1] - p[i-1])| */
    vsubsd      %xmm5, %xmm6, %xmm11
    vmulsd      %xmm8, %xmm11, %xmm11
    vandpd      %xmm13, %xmm11, %xmm11

    /* divv = 0.5*(vx[i+1] - vx[i-1]) */
    vmovsd      120(%rsi,%r8), %xmm12        /* vx(i+1) = 112+8 */
    vsubsd      8(%rsi,%r8), %xmm12, %xmm12  /* vx(i-1) =   0+8 */
    vmulsd      %xmm8, %xmm12, %xmm12

    /* thresholds */
    vmulsd      %xmm8, %xmm10, %xmm10        /* 0.5*minp     */
    vmulsd      %xmm9, %xmm4, %xmm4          /* -(0.1*minc)  */

    xorl        %r9d, %r9d
    vcomisd     %xmm10, %xmm11               /* gradp  ?  0.5*minp */
    jb          .Lstore
    vcomisd     %xmm12, %xmm4                /* -(0.1*minc)  ?  divv */
    jb          .Lstore
    movl        $1, %r9d

.Lstore:
    movq        %r9, (%rdx,%rax,8)

    /* slide the sound-speed window */
    vmovapd     %xmm2, %xmm1
    vmovapd     %xmm3, %xmm2

    addq        $56, %r8
    addq        $1, %rax
    cmpq        %rdi, %rax
    jl          .Lloop

    ret
    .cfi_endproc
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata.cst16,"aM",@progbits,16
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
