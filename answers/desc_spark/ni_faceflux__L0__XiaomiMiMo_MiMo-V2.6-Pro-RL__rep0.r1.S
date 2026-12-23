/* ni_faceflux — x86-64 Linux, System V ABI, GNU as (AT&T), AVX, no calls */

        .section        .rodata
        .align 16
.LC0:        .quad 0x0000000000000000      /* 0.0 */
.LChalf:     .quad 0x3FE0000000000000      /* 0.5 , 0.50 */
.LC1:        .quad 0x3FF0000000000000      /* 1.0 */
.LC2:        .quad 0x4000000000000000      /* 2.0 */
.LC3:        .quad 0x4008000000000000      /* 3.0 */
.LC4:        .quad 0x4010000000000000      /* 4.0 */
.LC5:        .quad 0x4014000000000000      /* 5.0 */
.LC6:        .quad 0x4018000000000000      /* 6.0 */
.LC7:        .quad 0x401C000000000000      /* 7.0 */
.LC11:       .quad 0x4026000000000000      /* 11.0 */
.LC1312:     .quad 0x3FF1555555555555      /* 13.0/12 */
.LCq25:      .quad 0x3FD0000000000000      /* 0.25 */
.LCtenth:    .quad 0x3FB999999999999A      /* 0.1 , 0.10 */
.LC03:       .quad 0x3FD3333333333333      /* 0.3 */
.LC06:       .quad 0x3FE3333333333333      /* 0.6 */
.LC085:      .quad 0x3FEB333333333333      /* 0.85 */
.LC075:      .quad 0x3FE8000000000000      /* 0.75 */
.LCe36:      .double 1e-36
.LCe99:      .double 1e-99
        .align 16
.LCabs:      .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF   /* 128-bit abs mask */

        .text
        .p2align 4
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        push    %rbp
        mov     %rsp, %rbp
        sub     $640, %rsp

        vmovsd  %xmm0, -544(%rbp)              /* tiny      */
        vmovsd  %xmm1, -552(%rbp)              /* smalldens */
        vmovsd  %xmm2, -560(%rbp)              /* smallpres */
        vmovsd  %xmm3, -568(%rbp)              /* cvisc     */
        mov     %rdi, -512(%rbp)               /* n         */
        mov     %rsi, -520(%rbp)               /* q         */
        mov     %rdx, -528(%rbp)               /* shock     */
        mov     %rcx, -536(%rbp)               /* hybrid    */
        mov     %r8,  -576(%rbp)               /* flux      */
        mov     %rdi, %r11                     /* n         */
        movq    $-1, %rdi                      /* c = -1    */

/* ------------------------------------------------------------------ */
.Lc_loop:
        imul    $56, %rdi, %rax                /* 56*c              */
        add     -520(%rbp), %rax               /* + q               */
        add     $168, %rax                     /* rax = &Q(c,0)     */

/* ---------------------- flattening(q, c) -------------------------- */
        vmovsd  88(%rax), %xmm0                /* Q(i+1,PRES)       */
        vsubsd  -24(%rax), %xmm0, %xmm0        /* - Q(i-1,PRES)=dp  */
        vmovsd  144(%rax), %xmm1               /* Q(i+2,PRES)       */
        vsubsd  -80(%rax), %xmm1, %xmm1        /* - Q(i-2,PRES)=dp2 */
        vandpd  .LCabs(%rip), %xmm0, %xmm0     /* |dp|              */
        vandpd  .LCabs(%rip), %xmm1, %xmm1     /* |dp2|             */
        vmaxsd  .LCe99(%rip), %xmm1, %xmm1     /* max(dp2,1e-99)    */
        vdivsd  %xmm1, %xmm0, %xmm1            /* b                 */
        vmovsd  40(%rax), %xmm2                /* Q(i,GAMC)         */
        vmulsd  32(%rax), %xmm2, %xmm2         /* * Q(i,PRES)       */
        vdivsd  %xmm2, %xmm0, %xmm2            /* z                 */
        vmovsd  .LC085(%rip), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3            /* 0.85 - b          */
        vdivsd  .LCtenth(%rip), %xmm3, %xmm3   /* / 0.10  -> a      */
        vminsd  .LC1(%rip), %xmm3, %xmm3       /* a = min(a,1.0)    */
        vmaxsd  .LC0(%rip), %xmm3, %xmm3       /* a = max(a,0.0)    */
        vmovsd  .LC1(%rip), %xmm4              /* f = 1.0           */
        vmovsd  64(%rax), %xmm5                /* Q(i+1,VELX)       */
        ucomisd 8(%rax), %xmm5                 /* vs  Q(i,VELX)     */
        jp      .Lfkeep
        jae     .Lfkeep
        vmovsd  .LC075(%rip), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5            /* 0.75 - z          */
        vdivsd  .LChalf(%rip), %xmm5, %xmm5    /* / 0.50 -> fz      */
        vminsd  .LC1(%rip), %xmm5, %xmm5       /* fz = min(fz,1)    */
        vmaxsd  %xmm5, %xmm3, %xmm4            /* f  = max(a, fz)   */
.Lfkeep:
        vminsd  .LC1(%rip), %xmm4, %xmm4       /* f = min(f, 1.0)   */
        vmovsd  %xmm4, -584(%rbp)              /* f                 */
        vmovsd  .LC1(%rip), %xmm0
        vsubsd  %xmm4, %xmm0, %xmm0            /* 1 - f             */
        vmovsd  %xmm0, -592(%rbp)              /* 1 - f             */

/* ------------------- reconstruct(q, c, f, ...) -------------------- */
        mov     %rax, %rcx                     /* src = &Q(c,0)     */
        lea     -112(%rbp), %r10               /* &qm[0]            */
        mov     $7, %eax

.Lv_loop:
        vmovsd  -112(%rcx), %xmm0              /* s0 */
        vmovsd  -56(%rcx),  %xmm1              /* s1 */
        vmovsd  0(%rcx),    %xmm2              /* s2 */
        vmovsd  56(%rcx),   %xmm3              /* s3 */
        vmovsd  112(%rcx),  %xmm4              /* s4 */

/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
        vmulsd  .LC2(%rip),  %xmm0, %xmm5
        vmulsd  .LC7(%rip),  %xmm1, %xmm11
        vsubsd  %xmm11, %xmm5, %xmm5
        vmulsd  .LC11(%rip), %xmm2, %xmm11
        vaddsd  %xmm11, %xmm5, %xmm5
        vdivsd  .LC6(%rip), %xmm5, %xmm5        /* cp1 */
/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
        vmulsd  .LC5(%rip), %xmm2, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vmulsd  .LC2(%rip), %xmm3, %xmm11
        vaddsd  %xmm11, %xmm6, %xmm6
        vdivsd  .LC6(%rip), %xmm6, %xmm6        /* cp2 */
/* cp3 = (2*s2 + 5*s3 - s4)/6 */
        vmulsd  .LC2(%rip), %xmm2, %xmm7
        vmulsd  .LC5(%rip), %xmm3, %xmm11
        vaddsd  %xmm11, %xmm7, %xmm7
        vsubsd  %xmm4, %xmm7, %xmm7
        vdivsd  .LC6(%rip), %xmm7, %xmm7        /* cp3 */
/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
        vmulsd  .LC5(%rip), %xmm1, %xmm8
        vsubsd  %xmm0, %xmm8, %xmm8
        vmulsd  .LC2(%rip), %xmm2, %xmm11
        vaddsd  %xmm11, %xmm8, %xmm8
        vdivsd  .LC6(%rip), %xmm8, %xmm8        /* cm1 */
/* cm2 = (2*s1 + 5*s2 - s3)/6 */
        vmulsd  .LC2(%rip), %xmm1, %xmm9
        vmulsd  .LC5(%rip), %xmm2, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        vsubsd  %xmm3, %xmm9, %xmm9
        vdivsd  .LC6(%rip), %xmm9, %xmm9        /* cm2 */
/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
        vmulsd  .LC11(%rip), %xmm2, %xmm10
        vmulsd  .LC7(%rip),  %xmm3, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vmulsd  .LC2(%rip),  %xmm4, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vdivsd  .LC6(%rip),  %xmm10, %xmm10     /* cm3 */

/* b1 */
        vmulsd  .LC2(%rip), %xmm1, %xmm11
        vsubsd  %xmm11, %xmm0, %xmm11
        vaddsd  %xmm2, %xmm11, %xmm11           /* t = s0-2s1+s2  */
        vmulsd  .LC4(%rip), %xmm1, %xmm12
        vsubsd  %xmm12, %xmm0, %xmm12
        vmulsd  .LC3(%rip), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12          /* u = s0-4s1+3s2 */
        vmulsd  %xmm11, %xmm11, %xmm11
        vmulsd  .LC1312(%rip), %xmm11, %xmm11
        vmulsd  %xmm12, %xmm12, %xmm12
        vmulsd  .LCq25(%rip), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm13          /* b1 */
/* b2 */
        vmulsd  .LC2(%rip), %xmm2, %xmm11
        vsubsd  %xmm11, %xmm1, %xmm11
        vaddsd  %xmm3, %xmm11, %xmm11           /* t = s1-2s2+s3  */
        vsubsd  %xmm3, %xmm1, %xmm12            /* u = s1-s3      */
        vmulsd  %xmm11, %xmm11, %xmm11
        vmulsd  .LC1312(%rip), %xmm11, %xmm11
        vmulsd  %xmm12, %xmm12, %xmm12
        vmulsd  .LCq25(%rip), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm14          /* b2 */
/* b3 */
        vmulsd  .LC2(%rip), %xmm3, %xmm11
        vsubsd  %xmm11, %xmm2, %xmm11
        vaddsd  %xmm4, %xmm11, %xmm11           /* t = s2-2s3+s4  */
        vmulsd  .LC3(%rip), %xmm2, %xmm12
        vmulsd  .LC4(%rip), %xmm3, %xmm15
        vsubsd  %xmm15, %xmm12, %xmm12
        vaddsd  %xmm4, %xmm12, %xmm12           /* u = 3s2-4s3+s4 */
        vmulsd  %xmm11, %xmm11, %xmm11
        vmulsd  .LC1312(%rip), %xmm11, %xmm11
        vmulsd  %xmm12, %xmm12, %xmm12
        vmulsd  .LCq25(%rip), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm15          /* b3 */

/* tau and updated b1,b2,b3 */
        vsubsd  %xmm15, %xmm13, %xmm11
        vandpd  .LCabs(%rip), %xmm11, %xmm11    /* tau = |b1-b3|  */
        vaddsd  .LCe36(%rip), %xmm13, %xmm13
        vdivsd  %xmm13, %xmm11, %xmm13
        vaddsd  .LC1(%rip), %xmm13, %xmm13      /* b1 = 1+tau/(b1+e) */
        vaddsd  .LCe36(%rip), %xmm14, %xmm14
        vdivsd  %xmm14, %xmm11, %xmm14
        vaddsd  .LC1(%rip), %xmm14, %xmm14      /* b2 */
        vaddsd  .LCe36(%rip), %xmm15, %xmm15
        vdivsd  %xmm15, %xmm11, %xmm15
        vaddsd  .LC1(%rip), %xmm15, %xmm15      /* b3 */

/* up */
        vmulsd  .LCtenth(%rip), %xmm13, %xmm0   /* w1 = 0.1*b1 */
        vmulsd  .LC06(%rip),   %xmm14, %xmm1    /* w2 = 0.6*b2 */
        vmulsd  .LC03(%rip),   %xmm15, %xmm3    /* w3 = 0.3*b3 */
        vaddsd  %xmm1, %xmm0, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4             /* sum */
        vdivsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm4, %xmm1, %xmm1
        vdivsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm5, %xmm0, %xmm0
        vmulsd  %xmm6, %xmm1, %xmm1
        vmulsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm1, %xmm0, %xmm11
        vaddsd  %xmm3, %xmm11, %xmm11           /* up in xmm11 */
/* um */
        vmulsd  .LC03(%rip),   %xmm13, %xmm0    /* w1 = 0.3*b1 */
        vmulsd  .LC06(%rip),   %xmm14, %xmm1    /* w2 = 0.6*b2 */
        vmulsd  .LCtenth(%rip),%xmm15, %xmm3    /* w3 = 0.1*b3 */
        vaddsd  %xmm1, %xmm0, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vdivsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm4, %xmm1, %xmm1
        vdivsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm8,  %xmm0, %xmm0
        vmulsd  %xmm9,  %xmm1, %xmm1
        vmulsd  %xmm10, %xmm3, %xmm3
        vaddsd  %xmm1, %xmm0, %xmm12
        vaddsd  %xmm3, %xmm12, %xmm12           /* um in xmm12 */

/* blend with f */
        vmovsd  -584(%rbp), %xmm0               /* f    */
        vmovsd  -592(%rbp), %xmm3               /* 1-f  */
        vmulsd  %xmm2, %xmm3, %xmm3             /* (1-f)*s2 */
        vmulsd  %xmm0, %xmm12, %xmm12
        vaddsd  %xmm3, %xmm12, %xmm12           /* um */
        vmulsd  %xmm0, %xmm11, %xmm11
        vaddsd  %xmm3, %xmm11, %xmm11           /* up */

/* if ((up-s2)*(s2-um) <= 0) -> both equal s2 */
        vsubsd  %xmm2, %xmm11, %xmm0            /* up - s2 */
        vsubsd  %xmm12, %xmm2, %xmm3            /* s2 - um */
        vmulsd  %xmm3, %xmm0, %xmm0
        ucomisd .LC0(%rip), %xmm0
        ja      .Lnoclamp
        jp      .Lnoclamp
        vmovapd %xmm2, %xmm12
        vmovapd %xmm2, %xmm11
.Lnoclamp:
        vmovsd  %xmm12, (%r10)                  /* qm[v] = um */
        vmovsd  %xmm11, -56(%r10)               /* qp[v] = up */
        add     $8, %rcx
        add     $8, %r10
        dec     %eax
        jnz     .Lv_loop

/* floors on qm / qp */
        vmovsd  -552(%rbp), %xmm0               /* smalldens */
        vmovsd  -560(%rbp), %xmm1               /* smallpres */
        vmovsd  -112(%rbp), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, -112(%rbp)               /* qm[DENS] */
        vmovsd  -80(%rbp), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, -80(%rbp)                /* qm[PRES] */
        vmovsd  -168(%rbp), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, -168(%rbp)               /* qp[DENS] */
        vmovsd  -136(%rbp), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, -136(%rbp)               /* qp[PRES] */

        test    %rdi, %rdi
        js      .Lfdone                          /* c < 0 : no face */

/* ------------------- riemann(prevp, qm, hll, tiny, F) ------------- */
        imul    $40, %rdi, %r10
        add     -576(%rbp), %r10                 /* F = flux + 5*c */

        xor     %eax, %eax
        mov     -536(%rbp), %rdx                 /* hybrid */
        test    %rdx, %rdx
        jz      .Lflag_done
        mov     -528(%rbp), %rdx                 /* shock        */
        mov     (%rdx,%rdi,8), %rcx              /* shock[c]     */
        or      8(%rdx,%rdi,8), %rcx             /* | shock[c+1] */
        setne   %al                              /* hll flag     */

.Lflag_done:
        vmovsd  -56(%rbp), %xmm0                 /* L[DENS] */
        vminsd  -112(%rbp), %xmm0, %xmm0         /* min R[DENS]  */
        vminsd  -24(%rbp),  %xmm0, %xmm0         /* min L[PRES]  */
        vminsd  -80(%rbp),  %xmm0, %xmm0         /* min R[PRES]  */
        ucomisd -544(%rbp), %xmm0                /* vs tiny      */
        jp      .Lfull
        jb      .Lzero

.Lfull:
        vmovsd  -24(%rbp), %xmm1                 /* L[PRES]  */
        vmulsd  -16(%rbp), %xmm1, %xmm1          /* L[GAMC]  */
        vdivsd  -56(%rbp), %xmm1, %xmm1          /* / L[DENS] */
        vsqrtsd %xmm1, %xmm1, %xmm1              /* al        */
        vmovsd  -80(%rbp), %xmm2                 /* R[PRES]   */
        vmulsd  -72(%rbp), %xmm2, %xmm2          /* R[GAMC]   */
        vdivsd  -112(%rbp), %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2              /* ar        */

        vmovsd  -48(%rbp), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3              /* L.ux - al */
        vmovsd  -104(%rbp), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4              /* R.ux - ar */
        vminsd  %xmm4, %xmm3, %xmm5              /* sl        */

        vmovsd  -48(%rbp), %xmm6
        vaddsd  %xmm1, %xmm6, %xmm6
        vmovsd  -104(%rbp), %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vmaxsd  %xmm7, %xmm6, %xmm6              /* sr        */

/* ---- cons(L, ul) and phys(L, ul, fl) ---- */
        vmovsd  -56(%rbp), %xmm0                 /* L.D */
        vmovsd  %xmm0, -216(%rbp)                /* ul[0] */
        vmulsd  -48(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -208(%rbp)                /* ul[1] */
        vmulsd  -40(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -200(%rbp)                /* ul[2] */
        vmulsd  -32(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -192(%rbp)                /* ul[3] */
        vmovsd  -48(%rbp), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vmovsd  -40(%rbp), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  -32(%rbp), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2              /* S = vx^2+vy^2+vz^2 */
        vmulsd  .LChalf(%rip), %xmm0, %xmm1      /* 0.5*D */
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  -8(%rbp), %xmm1, %xmm1
        vmovsd  %xmm1, -184(%rbp)                /* ul[4] */

        vmovsd  -48(%rbp), %xmm3                 /* un */
        vmovsd  -216(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -312(%rbp)                /* fl[0] */
        vmovsd  -208(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  -24(%rbp), %xmm4, %xmm4
        vmovsd  %xmm4, -304(%rbp)                /* fl[1] */
        vmovsd  -200(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -296(%rbp)                /* fl[2] */
        vmovsd  -192(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -288(%rbp)                /* fl[3] */
        vmovsd  -184(%rbp), %xmm4
        vaddsd  -24(%rbp), %xmm4, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -280(%rbp)                /* fl[4] */

/* ---- cons(R, ur) and phys(R, ur, fr) ---- */
        vmovsd  -112(%rbp), %xmm0                /* R.D */
        vmovsd  %xmm0, -264(%rbp)                /* ur[0] */
        vmulsd  -104(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -256(%rbp)                /* ur[1] */
        vmulsd  -96(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -248(%rbp)                /* ur[2] */
        vmulsd  -88(%rbp), %xmm0, %xmm1
        vmovsd  %xmm1, -240(%rbp)                /* ur[3] */
        vmovsd  -104(%rbp), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vmovsd  -96(%rbp), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  -88(%rbp), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2              /* S */
        vmulsd  .LChalf(%rip), %xmm0, %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  -64(%rbp), %xmm1, %xmm1
        vmovsd  %xmm1, -232(%rbp)                /* ur[4] */

        vmovsd  -104(%rbp), %xmm3                /* un */
        vmovsd  -264(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -360(%rbp)                /* fr[0] */
        vmovsd  -256(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  -80(%rbp), %xmm4, %xmm4
        vmovsd  %xmm4, -352(%rbp)                /* fr[1] */
        vmovsd  -248(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -344(%rbp)                /* fr[2] */
        vmovsd  -240(%rbp), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -336(%rbp)                /* fr[3] */
        vmovsd  -232(%rbp), %xmm4
        vaddsd  -80(%rbp), %xmm4, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, -328(%rbp)                /* fr[4] */

        test    %al, %al
        jnz     .Lhll_path

/* ------------------- non-HLL (two-shock) ------------------------- */
        ucomisd .LC0(%rip), %xmm5                /* sl ? 0 */
        jae     .Lcopy_fl                        /* sl >= 0 -> fl */
        ucomisd .LC0(%rip), %xmm6                /* sr ? 0 */
        jp      .Lstar_path                      /* NaN -> star */
        jb      .Lcopy_fr                        /* sr < 0 -> fr */

.Lstar_path:
        vmovapd %xmm5, %xmm0
        vsubsd  -48(%rbp), %xmm0, %xmm0          /* sl - L.ux */
        vmulsd  -56(%rbp), %xmm0, %xmm0          /* lm        */
        vmovapd %xmm6, %xmm1
        vsubsd  -104(%rbp), %xmm1, %xmm1         /* sr - R.ux */
        vmulsd  -112(%rbp), %xmm1, %xmm1         /* rm        */
        vmulsd  -104(%rbp), %xmm1, %xmm2         /* rm*R.ux   */
        vmulsd  -48(%rbp), %xmm0, %xmm3          /* lm*L.ux   */
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  -24(%rbp), %xmm2, %xmm2          /* + L[PRES] */
        vsubsd  -80(%rbp), %xmm2, %xmm2          /* - R[PRES] */
        vsubsd  %xmm0, %xmm1, %xmm3              /* rm - lm   */
        vdivsd  %xmm3, %xmm2, %xmm2              /* contact   */
        vmovapd %xmm2, %xmm3
        vsubsd  -48(%rbp), %xmm3, %xmm3          /* contact - L.ux */
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  -24(%rbp), %xmm3, %xmm3          /* pstar     */

        ucomisd .LC0(%rip), %xmm2                /* contact ? 0 */
        jp      .LstarR
        jb      .LstarR

/* ---- star(L, ul, sl, contact, pstar, us) ---- */
.LstarL:
        vmovapd %xmm5, %xmm4
        vsubsd  -48(%rbp), %xmm4, %xmm4          /* numer */
        vmovapd %xmm5, %xmm1
        vsubsd  %xmm2, %xmm1, %xmm1              /* denom */
        vmovsd  -56(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -408(%rbp)                /* us[0] */
        vmovsd  -200(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -392(%rbp)                /* us[2] */
        vmovsd  -192(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -384(%rbp)                /* us[3] */
        vmovsd  -408(%rbp), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, -400(%rbp)                /* us[1] */
        vmovsd  -184(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0              /* u4*numer      */
        vmulsd  %xmm3, %xmm2, %xmm7              /* pstar*contact */
        vaddsd  %xmm7, %xmm0, %xmm0
        vmovsd  -24(%rbp), %xmm7
        vmulsd  -48(%rbp), %xmm7, %xmm7          /* P*un */
        vsubsd  %xmm7, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -376(%rbp)                /* us[4] */

        xor     %ecx, %ecx
        mov     $5, %edx
.LstarL_loop:
        vmovsd  -408(%rbp,%rcx,1), %xmm0
        vsubsd  -216(%rbp,%rcx,1), %xmm0, %xmm0  /* us - ul */
        vmulsd  %xmm5, %xmm0, %xmm0              /* sl * (...) */
        vaddsd  -312(%rbp,%rcx,1), %xmm0, %xmm0  /* + fl */
        vmovsd  %xmm0, (%r10,%rcx,1)
        add     $8, %rcx
        dec     %edx
        jnz     .LstarL_loop
        jmp     .Lafter_r

/* ---- star(R, ur, sr, contact, pstar, us) ---- */
.LstarR:
        vmovapd %xmm6, %xmm4
        vsubsd  -104(%rbp), %xmm4, %xmm4         /* numer */
        vmovapd %xmm6, %xmm1
        vsubsd  %xmm2, %xmm1, %xmm1              /* denom */
        vmovsd  -112(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -408(%rbp)                /* us[0] */
        vmovsd  -248(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -392(%rbp)                /* us[2] */
        vmovsd  -240(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -384(%rbp)                /* us[3] */
        vmovsd  -408(%rbp), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, -400(%rbp)                /* us[1] */
        vmovsd  -232(%rbp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm3, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm0, %xmm0
        vmovsd  -80(%rbp), %xmm7
        vmulsd  -104(%rbp), %xmm7, %xmm7
        vsubsd  %xmm7, %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -376(%rbp)                /* us[4] */

        xor     %ecx, %ecx
        mov     $5, %edx
.LstarR_loop:
        vmovsd  -408(%rbp,%rcx,1), %xmm0
        vsubsd  -264(%rbp,%rcx,1), %xmm0, %xmm0  /* us - ur */
        vmulsd  %xmm6, %xmm0, %xmm0              /* sr * (...) */
        vaddsd  -360(%rbp,%rcx,1), %xmm0, %xmm0  /* + fr */
        vmovsd  %xmm0, (%r10,%rcx,1)
        add     $8, %rcx
        dec     %edx
        jnz     .LstarR_loop
        jmp     .Lafter_r

/* ------------------- HLL path ------------------------------------ */
.Lhll_path:
        ucomisd .LC0(%rip), %xmm5                /* sl ? 0 */
        ja      .Lcopy_fl                        /* sl > 0 -> fl */
        ucomisd .LC0(%rip), %xmm6                /* sr ? 0 */
        jp      .Lhll_formula
        jb      .Lcopy_fr                        /* sr < 0 -> fr */

.Lhll_formula:
        vsubsd  %xmm5, %xmm6, %xmm4              /* sr - sl */
        vmulsd  %xmm5, %xmm6, %xmm7              /* sr * sl */
        xor     %ecx, %ecx
        mov     $5, %edx
.Lhll_loop:
        vmulsd  -312(%rbp,%rcx,1), %xmm6, %xmm0  /* sr*fl        */
        vmulsd  -360(%rbp,%rcx,1), %xmm5, %xmm1  /* sl*fr        */
        vsubsd  %xmm1, %xmm0, %xmm0              /* sr*fl - sl*fr */
        vmovsd  -264(%rbp,%rcx,1), %xmm1
        vsubsd  -216(%rbp,%rcx,1), %xmm1, %xmm1  /* ur - ul      */
        vmulsd  %xmm7, %xmm1, %xmm1              /* sr*sl*(ur-ul) */
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0              /* / (sr-sl)     */
        vmovsd  %xmm0, (%r10,%rcx,1)
        add     $8, %rcx
        dec     %edx
        jnz     .Lhll_loop
        jmp     .Lafter_r

/* ------------------- copy fl / fr to F --------------------------- */
.Lcopy_fl:
        lea     -312(%rbp), %rsi
        jmp     .LcopyF
.Lcopy_fr:
        lea     -360(%rbp), %rsi
.LcopyF:
        xor     %ecx, %ecx
        mov     $5, %edx
.LcopyF_loop:
        vmovsd  (%rsi,%rcx,1), %xmm0
        vmovsd  %xmm0, (%r10,%rcx,1)
        add     $8, %rcx
        dec     %edx
        jnz     .LcopyF_loop
        jmp     .Lafter_r

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r10)
        vmovsd  %xmm0, 8(%r10)
        vmovsd  %xmm0, 16(%r10)
        vmovsd  %xmm0, 24(%r10)
        vmovsd  %xmm0, 32(%r10)

/* ------------------- viscous correction -------------------------- */
.Lafter_r:
        vmovsd  -568(%rbp), %xmm0                /* cvisc */
        ucomisd .LC0(%rip), %xmm0
        jp      .Lcvisc
        je      .Lfdone
.Lcvisc:
        imul    $56, %rdi, %rax
        add     -520(%rbp), %rax
        add     $168, %rax                       /* rax = &Q(c,0) */
        vmovsd  -48(%rax), %xmm1
        vsubsd  8(%rax), %xmm1, %xmm1            /* d = a[VELX]-b[VELX] */
        vmaxsd  .LC0(%rip), %xmm1, %xmm1         /* max(d,0) */
        vmulsd  %xmm0, %xmm1, %xmm1              /* nu */

        /* cons(a = &Q(c-1,0), ua) */
        vmovsd  -56(%rax), %xmm2
        vmovsd  %xmm2, -456(%rbp)
        vmulsd  -48(%rax), %xmm2, %xmm3
        vmovsd  %xmm3, -448(%rbp)
        vmulsd  -40(%rax), %xmm2, %xmm3
        vmovsd  %xmm3, -440(%rbp)
        vmulsd  -32(%rax), %xmm2, %xmm3
        vmovsd  %xmm3, -432(%rbp)
        vmovsd  -48(%rax), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vmovsd  -40(%rax), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  -32(%rax), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  .LChalf(%rip), %xmm2, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  -8(%rax), %xmm4, %xmm4
        vmovsd  %xmm4, -424(%rbp)

        /* cons(b = &Q(c,0), ub) */
        vmovsd  (%rax), %xmm2
        vmovsd  %xmm2, -504(%rbp)
        vmulsd  8(%rax), %xmm2, %xmm3
        vmovsd  %xmm3, -496(%rbp)
        vmulsd  16(%rax), %xmm2, %xmm3
        vmovsd  %xmm3, -488(%rbp)
        vmulsd  24(%rax), %xmm2, %xmm3
        vmovsd  %xmm3, -480(%rbp)
        vmovsd  8(%rax), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vmovsd  16(%rax), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  24(%rax), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  .LChalf(%rip), %xmm2, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  48(%rax), %xmm4, %xmm4
        vmovsd  %xmm4, -472(%rbp)

        xor     %ecx, %ecx
        mov     $5, %edx
.Lcvisc_loop:
        vmovsd  -456(%rbp,%rcx,1), %xmm0
        vsubsd  -504(%rbp,%rcx,1), %xmm0, %xmm0  /* ua - ub */
        vmulsd  %xmm1, %xmm0, %xmm0              /* nu * (...) */
        vaddsd  (%r10,%rcx,1), %xmm0, %xmm0      /* + F */
        vmovsd  %xmm0, (%r10,%rcx,1)
        add     $8, %rcx
        dec     %edx
        jnz     .Lcvisc_loop

/* ------------------- prevp = qp ; next cell ---------------------- */
.Lfdone:
        vmovups -168(%rbp), %xmm0
        vmovups %xmm0, -56(%rbp)
        vmovups -152(%rbp), %xmm1
        vmovups %xmm1, -40(%rbp)
        vmovups -136(%rbp), %xmm2
        vmovups %xmm2, -24(%rbp)
        vmovsd  -120(%rbp), %xmm3
        vmovsd  %xmm3, -8(%rbp)

        inc     %rdi
        cmp     %r11, %rdi
        jle     .Lc_loop

        mov     %rbp, %rsp
        pop     %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux
