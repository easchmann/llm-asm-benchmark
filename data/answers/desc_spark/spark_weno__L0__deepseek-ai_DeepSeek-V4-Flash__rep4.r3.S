.globl spark_weno
.type spark_weno, @function

.text
spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=n, rsi=q, rdx=flat, rcx=qm, r8=qp, xmm0=smalldens, xmm1=smallpres */
    movq    %r8, %r9          /* qp */
    movq    %rcx, %r8         /* qm */
    /* keep qm in r8, qp in r9 */

    vmovsd  %xmm0, -8(%rsp)   /* save smalldens */
    vmovsd  %xmm1, -16(%rsp)  /* save smallpres */

    xorq    %r10, %r10         /* i = 0 */

.Lloop_i:
    cmpq    %rdi, %r10
    jge     .Lend

    vmovsd  (%rdx,%r10,8), %xmm13   /* f */

    xorl    %eax, %eax         /* v = 0 */

.Lloop_v:
    /* compute q cell offsets */
    movq    %r10, %r11
    imulq   $56, %r11, %r11    /* 56*i */
    leaq    (%rsi,%r11), %r12  /* q + 56*i */
    leaq    (%rax,%rax,2), %r13 /* 3*v */
    shlq    $3, %r13           /* 24*v */
    leaq    (%r12,%r13), %r14  /* q + 56*i + 24*v  = q[i][v] base */
    /* guard cells: 7 doubles each, so 56 bytes per cell */

    /* q[i-2] = base - 112 */
    leaq    -112(%r14), %r12
    /* q[i-1] = base - 56 */
    leaq    -56(%r14), %r13
    /* q[i]   = base */
    movq    %r14, %r15
    /* q[i+1] = base + 56 */
    leaq    56(%r14), %r11
    /* q[i+2] = base + 112 */
    leaq    112(%r14), %r14

    vmovsd  (%r12), %xmm0   /* s0 */
    vmovsd  (%r13), %xmm1   /* s1 */
    vmovsd  (%r15), %xmm2   /* s2 */
    vmovsd  (%r11), %xmm3   /* s3 */
    vmovsd  (%r14), %xmm4   /* s4 */

    /* t1 = s0 - 2*s1 + s2 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5

    /* u1 = s0 - 4*s1 + 3*s2 */
    vaddsd  %xmm1, %xmm1, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vaddsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    /* b1 = 13/12*t1^2 + 0.25*u1^2 */
    movsd   .LC13_12(%rip), %xmm8
    vmulsd  %xmm5, %xmm5, %xmm9
    vmulsd  %xmm9, %xmm8, %xmm9
    movsd   .LC25(%rip), %xmm10
    vmulsd  %xmm6, %xmm6, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm8   /* b1 */

    /* t2 = s1 - 2*s2 + s3 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5

    /* u2 = s1 - s3 */
    vsubsd  %xmm3, %xmm1, %xmm6

    /* b2 = 13/12*t2^2 + 0.25*u2^2 */
    movsd   .LC13_12(%rip), %xmm9
    vmulsd  %xmm5, %xmm5, %xmm10
    vmulsd  %xmm10, %xmm9, %xmm10
    movsd   .LC25(%rip), %xmm11
    vmulsd  %xmm6, %xmm6, %xmm12
    vmulsd  %xmm12, %xmm11, %xmm12
    vaddsd  %xmm12, %xmm10, %xmm9   /* b2 */

    /* t3 = s2 - 2*s3 + s4 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5

    /* u3 = 3*s2 - 4*s3 + s4 */
    vaddsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6

    /* b3 = 13/12*t3^2 + 0.25*u3^2 */
    movsd   .LC13_12(%rip), %xmm10
    vmulsd  %xmm5, %xmm5, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm11
    movsd   .LC25(%rip), %xmm12
    vmulsd  %xmm6, %xmm6, %xmm13
    vmulsd  %xmm13, %xmm12, %xmm13
    vaddsd  %xmm13, %xmm11, %xmm10  /* b3 */

    /* tau = |b1 - b3| */
    vmovapd %xmm8, %xmm0
    vsubsd  %xmm10, %xmm8, %xmm0
    vandpd  .Labs_mask(%rip), %xmm0, %xmm0

    /* adjust b1,b2,b3 with tau */
    movsd   .LC1e36(%rip), %xmm11
    vaddsd  %xmm11, %xmm8, %xmm12
    vdivsd  %xmm12, %xmm0, %xmm12
    movsd   .LC1(%rip), %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovapd %xmm12, %xmm8

    vaddsd  %xmm11, %xmm9, %xmm12
    vdivsd  %xmm12, %xmm0, %xmm12
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovapd %xmm12, %xmm9

    vaddsd  %xmm11, %xmm10, %xmm12
    vdivsd  %xmm12, %xmm0, %xmm12
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovapd %xmm12, %xmm10

    /* a1=0.1*b1, a2=0.6*b2, a3=0.3*b3  (for up) */
    movsd   .LC01(%rip), %xmm11
    vmulsd  %xmm8, %xmm11, %xmm12
    movsd   .LC06(%rip), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm13
    movsd   .LC03(%rip), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm14

    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    movsd   .LC1(%rip), %xmm11
    vdivsd  %xmm15, %xmm11, %xmm15   /* inv */

    /* compute up = inv*a1*(2/6*s0 -7/6*s1 +11/6*s2) + inv*a2*(-1/6*s1+5/6*s2+2/6*s3) + inv*a3*(2/6*s2+5/6*s3-1/6*s4) */
    /* s0..s4 still in xmm0..xmm4 */
    movsd   .LC2_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    movsd   .LCm7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   .LC11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5

    movsd   .LCm1_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    movsd   .LC5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    movsd   .LC2_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6

    movsd   .LC2_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    movsd   .LC5_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    movsd   .LCm1_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7

    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5   /* up without blending */

    /* up = f*up + (1-f)*s2 */
    movsd   .LC1(%rip), %xmm6
    vsubsd  %xmm13, %xmm6, %xmm6   /* 1-f (since xmm13 holds f) */
    /* Actually need f in xmm13, but we overwrote it. Reload f */
    vmovsd  (%rdx,%r10,8), %xmm13
    movsd   .LC1(%rip), %xmm6
    vsubsd  %xmm13, %xmm6, %xmm6   /* 1-f */
    vmulsd  %xmm13, %xmm5, %xmm5   /* f*up */
    vmulsd  %xmm2, %xmm6, %xmm6    /* (1-f)*s2 */
    vaddsd  %xmm6, %xmm5, %xmm5   /* final up */

    /* save up in xmm12 */
    vmovapd %xmm5, %xmm12

    /* Now compute um with a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    movsd   .LC03(%rip), %xmm11
    vmulsd  %xmm8, %xmm11, %xmm11  /* but xmm8 was overwritten; reload b1..b3 */
    /* Reload b1,b2,b3 from earlier? Easier: recompute from stored or just recompute from scratch. */
    /* For simplicity, recompute b1,b2,b3 remains in xmm8,xmm9,xmm10 if not overwritten? They were overwritten by xmm12 etc. */
    /* So recompute with new a's:  but we still have b1,b2,b3 in xmm8,xmm9,xmm10? Let's check: we used xmm12 for up, xmm13 for f, xmm14 for a3, but b1,b2,b3 might be overwritten. We saved b1,b2,b3 in xmm8,xmm9,xmm10, then we used them to compute a's, but we did not overwrite them further? Actually after computing a's we used xmm12..xmm15, but not xmm8..xmm10. So they still hold b1,b2,b3. Good. */
    /* Now compute um coefficients */
    movsd   .LC03(%rip), %xmm11
    vmulsd  %xmm8, %xmm11, %xmm12   /* a1 = 0.3*b1 */
    movsd   .LC06(%rip), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm13   /* a2 = 0.6*b2 */
    movsd   .LC01(%rip), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm14  /* a3 = 0.1*b3 */

    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    movsd   .LC1(%rip), %xmm11
    vdivsd  %xmm15, %xmm11, %xmm15  /* inv */

    /* compute um = inv*a1*(-1/6*s0+5/6*s1+2/6*s2) + inv*a2*(2/6*s1+5/6*s2-1/6*s3) + inv*a3*(11/6*s2-7/6*s3+2/6*s4) */
    /* s0..s4 still in xmm0..xmm4 */
    movsd   .LCm1_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    movsd   .LC5_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   .LC2_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5

    movsd   .LC2_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    movsd   .LC5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    movsd   .LCm1_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6

    movsd   .LC11_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    movsd   .LCm7_6(%rip), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    movsd   .LC2_6(%rip), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7

    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5   /* um without blending */

    /* um = f*um + (1-f)*s2 */
    vmovsd  (%rdx,%r10,8), %xmm13   /* f again */
    movsd   .LC1(%rip), %xmm6
    vsubsd  %xmm13, %xmm6, %xmm6   /* 1-f */
    vmulsd  %xmm13, %xmm5, %xmm5   /* f*um */
    vmulsd  %xmm2, %xmm6, %xmm6    /* (1-f)*s2 */
    vaddsd  %xmm6, %xmm5, %xmm5   /* final um */

    /* now xmm12 = up, xmm5 = um */
    /* condition (up-s2)*(s2-um) <= 0 */
    movsd   %xmm12, %xmm6
    vsubsd  %xmm2, %xmm6, %xmm6    /* up-s2 */
    vmovsd  %xmm5, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7    /* s2-um */
    vmulsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vcmplesd %xmm7, %xmm6, %xmm7
    vmovq   %xmm7, %rax
    testq   %rax, %rax
    jz      .Lstore

    /* replace with s2 */
    vmovsd  %xmm2, %xmm12
    vmovsd  %xmm2, %xmm5

.Lstore:
    /* compute output offsets */
    movq    %r10, %r11
    imulq   $56, %r11, %r11    /* 56*i */
    leaq    (%rax,%rax,2), %r12 /* 3*v */
    shlq    $3, %r12           /* 24*v */
    leaq    (%r11,%r12), %r13  /* 56*i + 24*v */

    /* qm[7*i+v] = um */
    leaq    (%r8,%r13), %rbx
    vmovsd  %xmm5, (%rbx)
    /* qp[7*i+v] = up */
    leaq    (%r9,%r13), %rcx
    vmovsd  %xmm12, (%rcx)

    incl    %eax
    cmpl    $7, %eax
    jl      .Lloop_v

    /* after v loop: apply clamps for density (v=0) and pressure (v=4) */
    movq    %r10, %r11
    imulq   $56, %r11, %r11    /* 56*i */
    leaq    (%r8,%r11), %rbx   /* qm + 56*i */
    leaq    (%r9,%r11), %rcx   /* qp + 56*i */

    /* density for qp */
    movsd   -8(%rsp), %xmm14   /* smalldens */
    vmovsd  (%rcx), %xmm0
    vcomisd %xmm14, %xmm0
    jae     .Ldens_ok_p
    vmovsd  %xmm14, (%rcx)
.Ldens_ok_p:
    /* density for qm */
    vmovsd  (%rbx), %xmm0
    vcomisd %xmm14, %xmm0
    jae     .Ldens_ok_m
    vmovsd  %xmm14, (%rbx)
.Ldens_ok_m:

    /* pressure for qp (offset 4*8=32) */
    movsd   -16(%rsp), %xmm15  /* smallpres */
    vmovsd  32(%rcx), %xmm0
    vcomisd %xmm15, %xmm0
    jae     .Lpres_ok_p
    vmovsd  %xmm15, 32(%rcx)
.Lpres_ok_p:
    /* pressure for qm */
    vmovsd  32(%rbx), %xmm0
    vcomisd %xmm15, %xmm0
    jae     .Lpres_ok_m
    vmovsd  %xmm15, 32(%rbx)
.Lpres_ok_m:

    incq    %r10
    jmp     .Lloop_i

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.LC13_12: .double 1.0833333333333333
.LC25:    .double 0.25
.LC1e36:  .double 1e-36
.LC1:     .double 1.0
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LC2_6:   .double 0.3333333333333333
.LC5_6:   .double 0.8333333333333334
.LC11_6:  .double 1.8333333333333333
.LCm1_6:  .double -0.16666666666666666
.LCm7_6:  .double -1.1666666666666667
.Labs_mask: .quad 0x7fffffffffffffff
.size spark_weno, .-spark_weno
