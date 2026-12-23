    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q (cell -1), xmm0 = tiny, rdx = shock
 * Q(i,v) = q[7*(i+1)+v]; cell i starts at byte 56*(i+1)
 * DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
 */
spark_shockdetect:
    xorq    %rcx, %rcx                      /* i = 0 */
    xorq    %rax, %rax                      /* byte offset of cell (i-1) */

    /* ---- prime sliding window ---- */
    /* cell -1 */
    vmovsd      32(%rsi), %xmm2             /* p(-1) */
    vmovsd        (%rsi), %xmm1
    vmaxsd      %xmm0, %xmm1, %xmm1         /* max(dens, tiny) */
    vmovsd      40(%rsi), %xmm3
    vmulsd      %xmm2, %xmm3, %xmm3
    vdivsd      %xmm1, %xmm3, %xmm3
    vsqrtsd     %xmm3, %xmm3, %xmm3         /* c(-1) */

    /* cell 0 */
    vmovsd      88(%rsi), %xmm4             /* p(0) */
    vmovsd      56(%rsi), %xmm1
    vmaxsd      %xmm0, %xmm1, %xmm1
    vmovsd      96(%rsi), %xmm5
    vmulsd      %xmm4, %xmm5, %xmm5
    vdivsd      %xmm1, %xmm5, %xmm5
    vsqrtsd     %xmm5, %xmm5, %xmm5         /* c(0) */

    vmovsd      .Lhalf(%rip),  %xmm8
    vmovsd      .Ltenth(%rip), %xmm9
    vmovsd      .Labs(%rip),   %xmm10
    vmovsd      .Lsign(%rip),  %xmm11

.Lloop:
    /* cell i+1 lives at byte offset rax + 112 */
    vmovsd      144(%rsi,%rax), %xmm6       /* 112+32: p(i+1) */
    vmovsd      112(%rsi,%rax), %xmm1       /* 112+0 : dens   */
    vmaxsd      %xmm0, %xmm1, %xmm1
    vmovsd      152(%rsi,%rax), %xmm7       /* 112+40: gamc   */
    vmulsd      %xmm6, %xmm7, %xmm7
    vdivsd      %xmm1, %xmm7, %xmm7
    vsqrtsd     %xmm7, %xmm7, %xmm7         /* c(i+1) */

    /* minp, minc over the 3-cell window */
    vminsd      %xmm4, %xmm2, %xmm12
    vminsd      %xmm6, %xmm12, %xmm12       /* minp */
    vminsd      %xmm5, %xmm3, %xmm13
    vminsd      %xmm7, %xmm13, %xmm13       /* minc */

    /* divv = 0.5*(VELX(i+1) - VELX(i-1)) */
    vmovsd      120(%rsi,%rax), %xmm14      /* 112+8 */
    vsubsd      8(%rsi,%rax), %xmm14, %xmm14
    vmulsd      %xmm8, %xmm14, %xmm14       /* divv */

    /* gradp = |0.5*(p(i+1) - p(i-1))| */
    vsubsd      %xmm2, %xmm6, %xmm15
    vmulsd      %xmm8, %xmm15, %xmm15
    vandpd      %xmm10, %xmm15, %xmm15      /* gradp */

    /* cond1 = gradp >= 0.5*minp */
    vmulsd      %xmm8, %xmm12, %xmm12
    vcmpsd      $29, %xmm12, %xmm15, %xmm15

    /* cond2 = -(0.1*minc) >= divv */
    vmulsd      %xmm9, %xmm13, %xmm13
    vxorpd      %xmm11, %xmm13, %xmm13
    vcmpsd      $29, %xmm14, %xmm13, %xmm13

    vandpd      %xmm13, %xmm15, %xmm15
    vmovmskpd   %xmm15, %r8d
    andl        $1, %r8d
    movq        %r8, (%rdx,%rcx,8)

    /* slide */
    vmovapd     %xmm4, %xmm2
    vmovapd     %xmm5, %xmm3
    vmovapd     %xmm6, %xmm4
    vmovapd     %xmm7, %xmm5

    addq        $56, %rax
    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:  .double 0.5
.Ltenth: .double 0.1
.Labs:   .quad 0x7fffffffffffffff
.Lsign:  .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
