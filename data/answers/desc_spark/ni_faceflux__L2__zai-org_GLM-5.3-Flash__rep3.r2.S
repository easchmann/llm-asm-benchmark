/* ni_faceflux -- x86-64 AVX implementation (GNU as, AT&T syntax) */

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* frame = 112*(n+2) dynamic + 512 bytes fixed spill */
    mov  %rdi, %r10
    add  $2, %r10
    imul $112, %r10, %r10
    add  $512, %r10
    lea  -512(%rsp), %r14          /* fixed spill area base */
    sub  %r10, %rsp

    /* register file (fixed area offsets from %r14):
       0:n  8:hybrid  16:tiny  24:smalldens  32:smallpres  40:cvisc
       48:q  56:shock  64:flux
       72:qstar  80:pstar  88:S_L  96:S_R
       104..136: F_L[5]   144..176: F_R[5]   184..216: Fout[5]
       224:E_L  232:E_R  240:c_L  248:c_R  256:D_L  264:D_R
       288..328: WENO scratch (P1,P2,P3,M1,M2,M3)               */
    mov  %rdi, (%r14)
    mov  %rcx, 8(%r14)
    vmovsd %xmm0, 16(%r14)
    vmovsd %xmm1, 24(%r14)
    vmovsd %xmm2, 32(%r14)
    vmovsd %xmm3, 40(%r14)
    mov  %rsi, 48(%r14)
    mov  %rdx, 56(%r14)
    mov  %r8, 64(%r14)

    mov  %rsp, %rbp                /* QP base  (Q+ per cell) */
    mov  (%r14), %r10
    add  $2, %r10
    imul $56, %r10, %r10
    lea  (%rsp, %r10), %r12        /* QM base  (Q- per cell) */

    /* ---------------- cell loop: flattening + WENO (+/-) ---------------- */
    /* %rbx: q address of cell C-2 (stencil base), %r8: QP pointer,
       %r9: QM pointer, %r11: cell countdown.  C runs -1 .. n          */
    mov  48(%r14), %rbx
    mov  %rbp, %r8
    mov  %r12, %r9
    mov  (%r14), %r11
    add  $2, %r11
.Lcellloop:
    /* ---- flattening f_C ----
       stencil offsets: cell k(=-2..2) at +0,+56,+112,+168,+224;
       p at +32, gamma at +40, u at +8 inside a cell block             */
    vmovsd 200(%rbx), %xmm0                     /* p_{C+1} */
    vsubsd 88(%rbx), %xmm0, %xmm0               /* - p_{C-1} */
    vandpd .LABSMASK(%rip), %xmm0, %xmm0        /* Delta p */
    vmovsd 256(%rbx), %xmm1                     /* p_{C+2} */
    vsubsd 32(%rbx), %xmm1, %xmm1               /* - p_{C-2} */
    vandpd .LABSMASK(%rip), %xmm1, %xmm1
    vmaxsd .LETA(%rip), %xmm1, %xmm1            /* max(eta, |dp2|) */
    vdivsd %xmm1, %xmm0, %xmm1                  /* b = dp/max(...) */
    vmovsd 144(%rbx), %xmm2                     /* p_C */
    vmulsd 152(%rbx), %xmm2, %xmm2              /* gamma_C * p_C */
    vdivsd %xmm2, %xmm0, %xmm2                  /* Z */
    vmovsd .LC85(%rip), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3                  /* 0.85 - b */
    vmovsd .LC85(%rip), %xmm4
    vsubsd .LC75(%rip), %xmm4, %xmm4            /* 0.85 - 0.75 */
    vdivsd %xmm4, %xmm3, %xmm3
    vmaxsd .LZERO(%rip), %xmm3, %xmm3
    vminsd .LONE(%rip), %xmm3, %xmm3            /* a_C */
    vmovsd .LC75(%rip), %xmm4
    vsubsd %xmm2, %xmm4, %xmm4                  /* 0.75 - Z */
    vmulsd .LTWO(%rip), %xmm4, %xmm4            /* /(0.75-0.25) = *2 */
    vmaxsd .LZERO(%rip), %xmm4, %xmm4
    vminsd .LONE(%rip), %xmm4, %xmm4
    vmovsd .LONE(%rip), %xmm5                   /* f = 1 default */
    vmovsd 120(%rbx), %xmm6                     /* u_C */
    vmovsd 176(%rbx), %xmm7                     /* u_{C+1} */
    vcomisd %xmm6, %xmm7
    jae 1f                                      /* f=1 unless u_{C+1}<u_C */
    vmaxsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, %xmm3, %xmm5
1:  vmovsd %xmm5, %xmm5, %xmm14                 /* f_C */
    vmovsd .LONE(%rip), %xmm5
    vsubsd %xmm14, %xmm5, %xmm15                /* 1 - f_C */

    /* ---- WENO reconstruction, 7 variables ---- */
    /* %rax: byte offset of variable in cell, 0,8,...,48              */
    xor  %eax, %eax
.Lvloop:
    vmovsd (%rbx, %rax), %xmm0                  /* x_{-2} */
    vmovsd 56(%rbx, %rax), %xmm1                /* x_{-1} */
    vmovsd 112(%rbx, %rax), %xmm2               /* x_0  (center) */
    vmovsd 168(%rbx, %rax), %xmm3               /* x_{+1} */
    vmovsd 224(%rbx, %rax), %xmm4               /* x_{+2} */

    /* polynomials P1,P2,P3 (plus) and M1,M2,M3 (minus) */
    vmulsd .LC13(%rip), %xmm0, %xmm5
    vmulsd .LCN76(%rip), %xmm1, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LC116(%rip), %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 288(%r14)                     /* P1 */

    vmulsd .LCN16(%rip), %xmm1, %xmm5
    vmulsd .LC56(%rip), %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LC13(%rip), %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 296(%r14)                     /* P2 */

    vmulsd .LC13(%rip), %xmm2, %xmm5
    vmulsd .LC56(%rip), %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LCN16(%rip), %xmm4, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 304(%r14)                     /* P3 */

    vmulsd .LCN16(%rip), %xmm0, %xmm5
    vmulsd .LC56(%rip), %xmm1, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LC13(%rip), %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 312(%r14)                     /* M1 */

    vmulsd .LC13(%rip), %xmm1, %xmm5
    vmulsd .LC56(%rip), %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LCN16(%rip), %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 320(%r14)                     /* M2 */

    vmulsd .LC116(%rip), %xmm2, %xmm5
    vmulsd .LCN76(%rip), %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LC13(%rip), %xmm4, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 328(%r14)                     /* M3 */

    /* smoothness indicators */
    vmulsd .LTWO(%rip), %xmm1, %xmm8
    vsubsd %xmm8, %xmm0, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8                  /* d1 */
    vmulsd .LFOUR(%rip), %xmm1, %xmm9
    vsubsd %xmm9, %xmm0, %xmm9
    vmulsd .LTHREE(%rip), %xmm2, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9                 /* e1 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd .LC1312(%rip), %xmm8, %xmm8
    vmulsd .LC025(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm5                  /* beta1 */

    vmulsd .LTWO(%rip), %xmm2, %xmm8
    vsubsd %xmm8, %xmm1, %xmm8
    vaddsd %xmm3, %xmm8, %xmm8                  /* d2 */
    vsubsd %xmm3, %xmm1, %xmm9                  /* e2 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd .LC1312(%rip), %xmm8, %xmm8
    vmulsd .LC025(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm6                  /* beta2 */

    vmulsd .LTWO(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm2, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8                  /* d3 */
    vmulsd .LTHREE(%rip), %xmm2, %xmm9
    vmulsd .LFOUR(%rip), %xmm3, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9                  /* e3 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd .LC1312(%rip), %xmm8, %xmm8
    vmulsd .LC025(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm7                  /* beta3 */

    vsubsd %xmm7, %xmm5, %xmm8
    vandpd .LABSMASK(%rip), %xmm8, %xmm8        /* tau5 */

    /* nonlinear weights: alpha_k = g_k*(1 + tau5/(beta_k+1e-36)) */
    vxorpd %xmm11, %xmm11, %xmm11               /* sum+ */
    vxorpd %xmm12, %xmm12, %xmm12               /* sum- */

    vaddsd .LEPW(%rip), %xmm5, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9                  /* tau/(b1+eps) */
    vaddsd .LONE(%rip), %xmm9, %xmm10
    vmulsd .LGP0(%rip), %xmm10, %xmm0           /* alpha+_0 */
    vaddsd %xmm0, %xmm11, %xmm11
    vmulsd .LGM0(%rip), %xmm10, %xmm4           /* alpha-_0 */
    vaddsd %xmm4, %xmm12, %xmm12

    vaddsd .LEPW(%rip), %xmm6, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9                  /* tau/(b2+eps) */
    vaddsd .LONE(%rip), %xmm9, %xmm10
    vmulsd .LGP1(%rip), %xmm10, %xmm1           /* alpha+_1 */
    vaddsd %xmm1, %xmm11, %xmm11
    vmulsd .LGM1(%rip), %xmm10, %xmm9           /* alpha-_1 */
    vaddsd %xmm9, %xmm12, %xmm12

    vaddsd .LEPW(%rip), %xmm7, %xmm13
    vdivsd %xmm13, %xmm8, %xmm13                /* tau/(b3+eps) */
    vaddsd .LONE(%rip), %xmm13, %xmm10
    vmulsd .LGP2(%rip), %xmm10, %xmm3           /* alpha+_2 */
    vaddsd %xmm3, %xmm11, %xmm11
    vmulsd .LGM2(%rip), %xmm10, %xmm13          /* alpha-_2 */
    vaddsd %xmm13, %xmm12, %xmm12

    /* q+ = f*sum_k (alpha+_k/sum+) P_k + (1-f) x0 */
    vmovsd 288(%r14), %xmm5
    vdivsd %xmm11, %xmm0, %xmm10
    vmulsd %xmm10, %xmm5, %xmm5
    vmovsd 296(%r14), %xmm6
    vdivsd %xmm11, %xmm1, %xmm10
    vmulsd %xmm10, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd 304(%r14), %xmm6
    vdivsd %xmm11, %xmm3, %xmm10
    vmulsd %xmm10, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm14, %xmm5, %xmm5
    vmulsd %xmm15, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5                  /* q+ */

    /* q- = f*sum_k (alpha-_k/sum-) M_k + (1-f) x0 */
    vmovsd 312(%r14), %xmm8
    vdivsd %xmm12, %xmm4, %xmm10
    vmulsd %xmm10, %xmm8, %xmm8
    vmovsd 320(%r14), %xmm6
    vdivsd %xmm12, %xmm9, %xmm10
    vmulsd %xmm10, %xmm6, %xmm6
    vaddsd %xmm6, %xmm8, %xmm8
    vmovsd 328(%r14), %xmm6
    vdivsd %xmm12, %xmm13, %xmm10
    vmulsd %xmm10, %xmm6, %xmm6
    vaddsd %xmm6, %xmm8, %xmm8
    vmulsd %xmm14, %xmm8, %xmm8
    vmulsd %xmm15, %xmm2, %xmm6
    vaddsd %xmm6, %xmm8, %xmm8                  /* q- */

    /* TVD limiter: (q+-x0)(x0-q-) <= 0 -> both = x0 */
    vsubsd %xmm2, %xmm5, %xmm6
    vsubsd %xmm8, %xmm2, %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vcomisd .LZERO(%rip), %xmm6
    jbe 2f
    jmp 3f
2:  vmovsd %xmm2, %xmm2, %xmm5
    vmovsd %xmm2, %xmm2, %xmm8
3:
    /* floor small density/pressure on reconstructed states */
    test %rax, %rax
    jnz 4f
    vmaxsd 24(%r14), %xmm5, %xmm5               /* rho -> max(smalldens,.) */
    vmaxsd 24(%r14), %xmm8, %xmm8
    jmp 5f
4:  cmp  $32, %rax
    jne  5f
    vmaxsd 32(%r14), %xmm5, %xmm5               /* p -> max(smallpres,.) */
    vmaxsd 32(%r14), %xmm8, %xmm8
5:  vmovsd %xmm5, (%r8, %rax)
    vmovsd %xmm8, (%r9, %rax)
    add  $8, %rax
    cmp  $56, %rax
    jb   .Lvloop

    add  $56, %rbx
    add  $56, %r8
    add  $56, %r9
    dec  %r11
    jnz  .Lcellloop

    /* ---------------- face loop: f = 0 .. n ---------------- */
    /* %rbx: QP entry of cell f-1 (left), %r13: QM entry of cell f (right),
       %rsi: flux output pointer, %r10 = f, %r11 = countdown          */
    mov  64(%r14), %r15
    mov  %rbp, %rbx
    mov  %r12, %r13
    add  $56, %r13
    mov  %r15, %rsi
    mov  (%r14), %r11
    inc  %r11                                   /* n+1 faces */
    xor  %r10d, %r10d
.Lfaceloop:
    /* shock flags: cell f-1 -> shock[f], cell f -> shock[f+1] */
    mov  56(%r14), %rdi
    mov  (%rdi, %r10, 8), %rax
    or   8(%rdi, %r10, 8), %rax                 /* H */

    /* degenerate-state check: any of rho/p < tiny -> zero flux */
    vmovsd 16(%r14), %xmm8                      /* tiny */
    vcomisd (%rbx), %xmm8
    ja   .Lzeroflux
    vcomisd 32(%rbx), %xmm8
    ja   .Lzeroflux
    vcomisd (%r13), %xmm8
    ja   .Lzeroflux
    vcomisd 32(%r13), %xmm8
    ja   .Lzeroflux

    /* E_left = 0.5*rho*(u^2+v^2+w^2) + eps */
    vmovsd (%rbx), %xmm0
    vmovsd 8(%rbx), %xmm1
    vmovsd 16(%rbx), %xmm2
    vmovsd 24(%rbx), %xmm3
    vmulsd %xmm1, %xmm1, %xmm4
    vmulsd %xmm2, %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmulsd %xmm3, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmulsd .LHALF(%rip), %xmm0, %xmm11
    vmulsd %xmm4, %xmm11, %xmm11
    vaddsd 48(%rbx), %xmm11, %xmm11
    vmovsd %xmm11, 224(%r14)                    /* E_L */

    vmovsd (%r13), %xmm0
    vmovsd 8(%r13), %xmm1
    vmovsd 16(%r13), %xmm2
    vmovsd 24(%r13), %xmm3
    vmulsd %xmm1, %xmm1, %xmm4
    vmulsd %xmm2, %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmulsd %xmm3, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmulsd .LHALF(%rip), %xmm0, %xmm12
    vmulsd %xmm4, %xmm12, %xmm12
    vaddsd 48(%r13), %xmm12, %xmm12
    vmovsd %xmm12, 232(%r14)                    /* E_R */

    /* physical fluxes */
    vmovsd (%rbx), %xmm0
    vmulsd 8(%rbx), %xmm0, %xmm13
    vmovsd %xmm13, 104(%r14)                    /* F_L0 = rho u */
    vmovsd 8(%rbx), %xmm1
    vmulsd %xmm1, %xmm13, %xmm13
    vaddsd 32(%rbx), %xmm13, %xmm13
    vmovsd %xmm13, 112(%r14)                    /* F_L1 = rho u^2 + p */
    vmovsd 104(%r14), %xmm13
    vmulsd 16(%rbx), %xmm13, %xmm13
    vmovsd %xmm13, 120(%r14)                    /* F_L2 = rho u v */
    vmovsd 104(%r14), %xmm13
    vmulsd 24(%rbx), %xmm13, %xmm13
    vmovsd %xmm13, 128(%r14)                    /* F_L3 = rho u w */
    vmovsd 224(%r14), %xmm13
    vaddsd 32(%rbx), %xmm13, %xmm13
    vmulsd 8(%rbx), %xmm13, %xmm13
    vmovsd %xmm13, 136(%r14)                    /* F_L4 = (E+p) u */

    vmovsd (%r13), %xmm0
    vmulsd 8(%r13), %xmm0, %xmm13
    vmovsd %xmm13, 144(%r14)
    vmovsd 8(%r13), %xmm1
    vmulsd %xmm1, %xmm13, %xmm13
    vaddsd 32(%r13), %xmm13, %xmm13
    vmovsd %xmm13, 152(%r14)
    vmovsd 144(%r14), %xmm13
    vmulsd 16(%r13), %xmm13, %xmm13
    vmovsd %xmm13, 160(%r14)
    vmovsd 144(%r14), %xmm13
    vmulsd 24(%r13), %xmm13, %xmm13
    vmovsd %xmm13, 168(%r14)
    vmovsd 232(%r14), %xmm13
    vaddsd 32(%r13), %xmm13, %xmm13
    vmulsd 8(%r13), %xmm13, %xmm13
    vmovsd %xmm13, 176(%r14)

    /* sound speeds c = sqrt(gamma*p/rho) */
    vmovsd 40(%rbx), %xmm6
    vmulsd 32(%rbx), %xmm6, %xmm6
    vdivsd (%rbx), %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6
    vmovsd %xmm6, 240(%r14)                     /* c_L */
    vmovsd 40(%r13), %xmm6
    vmulsd 32(%r13), %xmm6, %xmm6
    vdivsd (%r13), %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6
    vmovsd %xmm6, 248(%r14)                     /* c_R */

    /* S_L, S_R */
    vmovsd 8(%rbx), %xmm7
    vsubsd 240(%r14), %xmm7, %xmm0
    vmovsd 8(%r13), %xmm7
    vsubsd 248(%r14), %xmm7, %xmm1
    vminsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 88(%r14)                      /* S_L */
    vmovsd 8(%rbx), %xmm7
    vaddsd 240(%r14), %xmm7, %xmm0
    vmovsd 8(%r13), %xmm7
    vaddsd 248(%r14), %xmm7, %xmm1
    vmaxsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 96(%r14)                      /* S_R */

    /* N_s, HLLC middle state q*, p*, D_s */
    vmovsd 88(%r14), %xmm2
    vsubsd 8(%rbx), %xmm2, %xmm2                /* N_L = S_L - u_L */
    vmovsd 96(%r14), %xmm3
    vsubsd 8(%r13), %xmm3, %xmm3                /* N_R = S_R - u_R */
    vmovsd (%r13), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4                  /* rho_R N_R */
    vmovsd (%rbx), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5                  /* rho_L N_L */
    vsubsd %xmm5, %xmm4, %xmm4                  /* denominator */
    vmovsd (%r13), %xmm6
    vmulsd 8(%r13), %xmm6, %xmm6
    vmulsd %xmm3, %xmm6, %xmm6                  /* rho_R u_R N_R */
    vmovsd (%rbx), %xmm7
    vmulsd 8(%rbx), %xmm7, %xmm7
    vmulsd %xmm2, %xmm7, %xmm7                  /* rho_L u_L N_L */
    vsubsd %xmm7, %xmm6, %xmm6
    vaddsd 32(%rbx), %xmm6, %xmm6
    vsubsd 32(%r13), %xmm6, %xmm6
    vdivsd %xmm4, %xmm6, %xmm6
    vmovsd %xmm6, 72(%r14)                      /* q* */
    vmovsd (%rbx), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5                  /* rho_L N_L */
    vsubsd 8(%rbx), %xmm6, %xmm0                /* q* - u_L */
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd 32(%rbx), %xmm5, %xmm5
    vmovsd %xmm5, 80(%r14)                      /* p* */
    vmovsd 88(%r14), %xmm0
    vsubsd 72(%r14), %xmm0, %xmm0
    vmovsd %xmm0, 256(%r14)                     /* D_L */
    vmovsd 96(%r14), %xmm0
    vsubsd 72(%r14), %xmm0, %xmm0
    vmovsd %xmm0, 264(%r14)                     /* D_R */

    /* mode selection */
    mov  8(%r14), %rcx
    test %rcx, %rcx
    jz   .Lhllc
    test %rax, %rax
    jz   .Lhllc

.Lhybrid:
    vmovsd 88(%r14), %xmm0
    vcomisd .LZERO(%rip), %xmm0
    ja   .LcopyFL                               /* S_L > 0 -> F_L */
    vmovsd 96(%r14), %xmm0
    vcomisd .LZERO(%rip), %xmm0
    jb   .LcopyFR                               /* S_R < 0 -> F_R */
    /* HLL: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    vmovsd 96(%r14), %xmm8                      /* S_R */
    vmovsd 88(%r14), %xmm9                      /* S_L */
    vsubsd %xmm9, %xmm8, %xmm10                 /* S_R - S_L */
    vmulsd %xmm9, %xmm8, %xmm11                 /* S_R S_L */
    vmulsd 104(%r14), %xmm8, %xmm12
    vmulsd 144(%r14), %xmm9, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmovsd (%r13), %xmm13
    vsubsd (%rbx), %xmm13, %xmm13
    vmulsd %xmm11, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    vmovsd %xmm12, 184(%r14)
    vmulsd 112(%r14), %xmm8, %xmm12
    vmulsd 152(%r14), %xmm9, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmovsd (%r13), %xmm13
    vmulsd 8(%r13), %xmm13, %xmm13
    vmovsd (%rbx), %xmm14
    vmulsd 8(%rbx), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm11, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    vmovsd %xmm12, 192(%r14)
    vmulsd 120(%r14), %xmm8, %xmm12
    vmulsd 160(%r14), %xmm9, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmovsd (%r13), %xmm13
    vmulsd 16(%r13), %xmm13, %xmm13
    vmovsd (%rbx), %xmm14
    vmulsd 16(%rbx), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm11, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    vmovsd %xmm12, 200(%r14)
    vmulsd 128(%r14), %xmm8, %xmm12
    vmulsd 168(%r14), %xmm9, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmovsd (%r13), %xmm13
    vmulsd 24(%r13), %xmm13, %xmm13
    vmovsd (%rbx), %xmm14
    vmulsd 24(%rbx), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm11, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    vmovsd %xmm12, 208(%r14)
    vmulsd 136(%r14), %xmm8, %xmm12
    vmulsd 176(%r14), %xmm9, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmovsd 232(%r14), %xmm13                    /* E_R */
    vsubsd 224(%r14), %xmm13, %xmm13            /* E_R - E_L */
    vmulsd %xmm11, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    vmovsd %xmm12, 216(%r14)
    jmp  .Lvisc

.LcopyFL:
    vmovups 104(%r14), %xmm0
    vmovups %xmm0, 184(%r14)
    vmovups 120(%r14), %xmm0
    vmovups %xmm0, 200(%r14)
    vmovsd 136(%r14), %xmm0
    vmovsd %xmm0, 216(%r14)
    jmp  .Lvisc
.LcopyFR:
    vmovups 144(%r14), %xmm0
    vmovups %xmm0, 184(%r14)
    vmovups 160(%r14), %xmm0
    vmovups %xmm0, 200(%r14)
    vmovsd 176(%r14), %xmm0
    vmovsd %xmm0, 216(%r14)
    jmp  .Lvisc

.Lhllc:
    vmovsd 88(%r14), %xmm0                      /* S_L */
    vcomisd .LZERO(%rip), %xmm0
    jae  .LcopyFL                               /* S_L >= 0 -> F_L */
    vmovsd 72(%r14), %xmm0                      /* q* */
    vcomisd .LZERO(%rip), %xmm0
    jb   .Lqneg
    /* left star region: F_L + S_L (U*_L - U_L) */
    vmovsd 88(%r14), %xmm2
    vsubsd 8(%rbx), %xmm2, %xmm2                /* N_L */
    vmovsd (%rbx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vdivsd 256(%r14), %xmm3, %xmm3              /* t0 = rho N_L / D_L */
    vmovsd 224(%r14), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4                  /* E_L N_L */
    vmovsd 80(%r14), %xmm5
    vmulsd 72(%r14), %xmm5, %xmm5               /* p* q* */
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd 32(%rbx), %xmm6
    vmulsd 8(%rbx), %xmm6, %xmm6                /* p_L u_L */
    vsubsd %xmm6, %xmm4, %xmm4
    vdivsd 256(%r14), %xmm4, %xmm4              /* U*_L,4 */
    vmovsd 88(%r14), %xmm7                      /* S_L */
    vmovsd 104(%r14), %xmm12
    vsubsd (%rbx), %xmm3, %xmm13                /* t0 - rho_L */
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 184(%r14)
    vmovsd 112(%r14), %xmm12
    vmulsd 72(%r14), %xmm3, %xmm13              /* t0 q* */
    vmovsd (%rbx), %xmm14
    vmulsd 8(%rbx), %xmm14, %xmm14              /* rho_L u_L */
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 192(%r14)
    vmovsd 120(%r14), %xmm12
    vmulsd 16(%rbx), %xmm3, %xmm13              /* t0 v_L */
    vmovsd (%rbx), %xmm14
    vmulsd 16(%rbx), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 200(%r14)
    vmovsd 128(%r14), %xmm12
    vmulsd 24(%rbx), %xmm3, %xmm13              /* t0 w_L */
    vmovsd (%rbx), %xmm14
    vmulsd 24(%rbx), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 208(%r14)
    vmovsd 136(%r14), %xmm12
    vsubsd 224(%r14), %xmm4, %xmm13             /* U*_L,4 - E_L */
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 216(%r14)
    jmp  .Lvisc
.Lqneg:
    vmovsd 96(%r14), %xmm0                      /* S_R */
    vcomisd .LZERO(%rip), %xmm0
    jb   .LcopyFR                               /* S_R < 0 -> F_R */
    /* right star region: F_R + S_R (U*_R - U_R) */
    vmovsd 96(%r14), %xmm2
    vsubsd 8(%r13), %xmm2, %xmm2                /* N_R */
    vmovsd (%r13), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vdivsd 264(%r14), %xmm3, %xmm3              /* t0 = rho N_R / D_R */
    vmovsd 232(%r14), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4                  /* E_R N_R */
    vmovsd 80(%r14), %xmm5
    vmulsd 72(%r14), %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd 32(%r13), %xmm6
    vmulsd 8(%r13), %xmm6, %xmm6
    vsubsd %xmm6, %xmm4, %xmm4
    vdivsd 264(%r14), %xmm4, %xmm4              /* U*_R,4 */
    vmovsd 96(%r14), %xmm7                      /* S_R */
    vmovsd 144(%r14), %xmm12
    vsubsd (%r13), %xmm3, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 184(%r14)
    vmovsd 152(%r14), %xmm12
    vmulsd 72(%r14), %xmm3, %xmm13
    vmovsd (%r13), %xmm14
    vmulsd 8(%r13), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 192(%r14)
    vmovsd 160(%r14), %xmm12
    vmulsd 16(%r13), %xmm3, %xmm13
    vmovsd (%r13), %xmm14
    vmulsd 16(%r13), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 200(%r14)
    vmovsd 168(%r14), %xmm12
    vmulsd 24(%r13), %xmm3, %xmm13
    vmovsd (%r13), %xmm14
    vmulsd 24(%r13), %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 208(%r14)
    vmovsd 176(%r14), %xmm12
    vsubsd 232(%r14), %xmm4, %xmm13             /* U*_R,4 - E_R */
    vmulsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd %xmm12, 216(%r14)
    /* fall through */

.Lvisc:
    /* artificial viscosity: nu = C_v max(u_A - u_B, 0);
       un-reconstructed cell values A = f-1, B = f from q.
       %rdx = byte offset of rho_A in q (= 56f+112); cell B at +56.
       offsets from %rdx: A: rho +0, u +8, v +16, w +24, eps +48
                          B: rho +56, u +64, v +72, w +80, eps +104 */
    mov  48(%r14), %rcx                         /* q */
    mov  %r10, %rax
    shl  $3, %rax                               /* 8f */
    mov  %rax, %rdx
    shl  $3, %rdx                               /* 64f */
    sub  %rax, %rdx                             /* 56f */
    add  $112, %rdx                             /* offset of rho_A */
    vmovsd 8(%rcx, %rdx), %xmm0                 /* u_A */
    vsubsd 64(%rcx, %rdx), %xmm0, %xmm0         /* u_A - u_B */
    vmaxsd .LZERO(%rip), %xmm0, %xmm0
    vmulsd 40(%r14), %xmm0, %xmm0               /* nu */

    /* E_A = 0.5 rho_A |u_A|^2 + eps_A */
    vmovsd (%rcx, %rdx), %xmm1
    vmovsd 8(%rcx, %rdx), %xmm2
    vmovsd 16(%rcx, %rdx), %xmm3
    vmovsd 24(%rcx, %rdx), %xmm4
    vmulsd %xmm2, %xmm2, %xmm5
    vmulsd %xmm3, %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm4, %xmm4, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LHALF(%rip), %xmm1, %xmm7
    vmulsd %xmm5, %xmm7, %xmm7
    vaddsd 48(%rcx, %rdx), %xmm7, %xmm7         /* E_A */
    /* E_B */
    vmovsd 56(%rcx, %rdx), %xmm1
    vmovsd 64(%rcx, %rdx), %xmm2
    vmovsd 72(%rcx, %rdx), %xmm3
    vmovsd 80(%rcx, %rdx), %xmm4
    vmulsd %xmm2, %xmm2, %xmm5
    vmulsd %xmm3, %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm4, %xmm4, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .LHALF(%rip), %xmm1, %xmm8
    vmulsd %xmm5, %xmm8, %xmm8
    vaddsd 104(%rcx, %rdx), %xmm8, %xmm8        /* E_B */

    /* Fout_k += nu * (W_A - W_B)_k */
    vmovsd (%rcx, %rdx), %xmm1                  /* rho_A */
    vsubsd 56(%rcx, %rdx), %xmm1, %xmm1         /* - rho_B */
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd 184(%r14), %xmm1, %xmm1
    vmovsd %xmm1, 184(%r14)
    vmovsd 8(%rcx, %rdx), %xmm2                 /* u_A */
    vmulsd (%rcx, %rdx), %xmm2, %xmm2           /* rho_A u_A */
    vmovsd 64(%rcx, %rdx), %xmm3                /* u_B */
    vmulsd 56(%rcx, %rdx), %xmm3, %xmm3         /* rho_B u_B */
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd 192(%r14), %xmm2, %xmm2
    vmovsd %xmm2, 192(%r14)
    vmovsd 16(%rcx, %rdx), %xmm2                /* v_A */
    vmulsd (%rcx, %rdx), %xmm2, %xmm2
    vmovsd 72(%rcx, %rdx), %xmm3                /* v_B */
    vmulsd 56(%rcx, %rdx), %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd 200(%r14), %xmm2, %xmm2
    vmovsd %xmm2, 200(%r14)
    vmovsd 24(%rcx, %rdx), %xmm2                /* w_A */
    vmulsd (%rcx, %rdx), %xmm2, %xmm2
    vmovsd 80(%rcx, %rdx), %xmm3                /* w_B */
    vmulsd 56(%rcx, %rdx), %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd 208(%r14), %xmm2, %xmm2
    vmovsd %xmm2, 208(%r14)
    vsubsd %xmm8, %xmm7, %xmm1                  /* E_A - E_B */
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd 216(%r14), %xmm1, %xmm1
    vmovsd %xmm1, 216(%r14)

    /* store face flux */
    vmovups 184(%r14), %xmm0
    vmovups %xmm0, (%rsi)
    vmovups 200(%r14), %xmm0
    vmovups %xmm0, 16(%rsi)
    vmovsd 216(%r14), %xmm0
    vmovsd %xmm0, 32(%rsi)

    add  $56, %rbx
    add  $56, %r13
    add  $40, %rsi
    inc  %r10
    dec  %r11
    jnz  .Lfaceloop

    /* epilogue */
    mov  (%r14), %rax
    add  $2, %rax
    imul $112, %rax, %rax
    add  $512, %rax
    add  %rax, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.Lzeroflux:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 184(%r14)
    vmovsd %xmm0, 192(%r14)
    vmovsd %xmm0, 200(%r14)
    vmovsd %xmm0, 208(%r14)
    vmovsd %xmm0, 216(%r14)
    jmp  .Lvisc

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
.LZERO:    .double 0.0
.LONE:     .double 1.0
.LHALF:    .double 0.5
.LTWO:     .double 2.0
.LTHREE:   .double 3.0
.LFOUR:    .double 4.0
.LC85:     .double 0.85
.LC75:     .double 0.75
.LETA:     .double 1e-99
.LEPW:     .double 1e-36
.LC1312:   .double 1.0833333333333333
.LC025:    .double 0.25
.LC13:     .double 0.3333333333333333
.LC56:     .double 0.8333333333333334
.LCN16:    .double -0.16666666666666666
.LCN76:    .double -1.1666666666666667
.LC116:    .double 1.8333333333333333
.LGP0:     .double 0.1
.LGP1:     .double 0.6
.LGP2:     .double 0.3
.LGM0:     .double 0.3
.LGM1:     .double 0.6
.LGM2:     .double 0.1
.LABSMASK: .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
