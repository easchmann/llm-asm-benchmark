/*  void spark_riemann(long n, const double *qm, const double *qp,
        const long *shock, long hybrid, double tiny, double *flux);

    Arguments (System V AMD64):
        rdi = n, rsi = qm, rdx = qp, rcx = shock,
        r8  = hybrid, xmm0 = tiny, r9 = flux

    Stack map (offsets from %rsp, frame size 0x1a0):
        0x000 UL[5]   (0x00,0x08,0x10,0x18,0x20)
        0x040 UR[5]   (0x40,0x48,0x50,0x58,0x60)
        0x080 FL[5]   (0x80,0x88,0x90,0x98,0xa0)
        0x0c0 FR[5]   (0xc0,0xc8,0xd0,0xd8,0xe0)
        0x100 US[5]   (0x100,0x108,0x110,0x118,0x120)
        0x128 nL   0x130 dL   0x138 nR   0x140 dR
        0x148 SL   0x150 SR   0x158 S    0x160 ps
        0x168 qs   0x170 rL   0x178 rR   0x180 pL
        0x188 pR   0x190 uL   0x198 uR
*/

        .text

        .section        .rodata
        .balign 8
.Lhalf:
        .double 0.5

        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $0x1a0, %rsp

        movq    %rdx, %r10              /* L pointer = qp (face f) */
        leaq    56(%rsi), %r11          /* R pointer = qm + 56 */
        leaq    1(%rdi), %rdi           /* iteration count = n + 1 */

        .p2align 4
.Lloop:
        vmovsd  (%r10), %xmm6           /* rL */
        vmovsd  (%r11), %xmm7           /* rR */
        vmovsd  0x20(%r10), %xmm8       /* pL */
        vmovsd  0x20(%r11), %xmm9       /* pR */
        vmovsd  0x08(%r10), %xmm4       /* uL */
        vmovsd  0x08(%r11), %xmm5       /* uR */
        vmovsd  %xmm6, 0x170(%rsp)      /* rL */
        vmovsd  %xmm7, 0x178(%rsp)      /* rR */
        vmovsd  %xmm8, 0x180(%rsp)      /* pL */
        vmovsd  %xmm9, 0x188(%rsp)      /* pR */
        vmovsd  %xmm4, 0x190(%rsp)      /* uL */
        vmovsd  %xmm5, 0x198(%rsp)      /* uR */
        vxorpd  %ymm15, %ymm15, %ymm15  /* zero */

        /* ------ tiny test : (x < tiny && x > 0) for rL,pL,rR,pR ------ */
        vucomisd %xmm0, %xmm6           /* rL < tiny ? */
        jb      .Lt_rL
.Lt_c1:
        vucomisd %xmm0, %xmm8           /* pL < tiny ? */
        jb      .Lt_pL
.Lt_c2:
        vucomisd %xmm0, %xmm7           /* rR < tiny ? */
        jb      .Lt_rR
.Lt_c3:
        vucomisd %xmm0, %xmm9           /* pR < tiny ? */
        jb      .Lt_pR
        jmp     .Lnormal
.Lt_rL:
        vucomisd %xmm15, %xmm6          /* rL > 0 ? */
        ja      .Lzero_flux
        jmp     .Lt_c1
.Lt_pL:
        vucomisd %xmm15, %xmm8
        ja      .Lzero_flux
        jmp     .Lt_c2
.Lt_rR:
        vucomisd %xmm15, %xmm7
        ja      .Lzero_flux
        jmp     .Lt_c3
.Lt_pR:
        vucomisd %xmm15, %xmm9
        ja      .Lzero_flux
        jmp     .Lnormal

.Lzero_flux:
        vmovupd %ymm15, (%r9)           /* F[0..3] = 0 */
        vmovsd  %xmm15, 32(%r9)         /* F[4]     = 0 */
        jmp     .Ladvance

        /* ---------------- normal path ---------------- */
.Lnormal:
        /* cL = sqrt(gL*pL/rL) */
        vmovsd  0x28(%r10), %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vdivsd  %xmm6, %xmm10, %xmm10
        vsqrtsd %xmm10, %xmm10, %xmm10  /* cL */
        /* cR = sqrt(gR*pR/rR) */
        vmovsd  0x28(%r11), %xmm11
        vmulsd  %xmm9, %xmm11, %xmm11
        vdivsd  %xmm7, %xmm11, %xmm11
        vsqrtsd %xmm11, %xmm11, %xmm11  /* cR */

        /* SL = min(uL-cL, uR-cR) */
        vsubsd  %xmm10, %xmm4, %xmm1
        vsubsd  %xmm11, %xmm5, %xmm2
        vminsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 0x148(%rsp)      /* SL */
        /* SR = max(uL+cL, uR+cR) */
        vaddsd  %xmm10, %xmm4, %xmm1
        vaddsd  %xmm11, %xmm5, %xmm2
        vmaxsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, 0x150(%rsp)      /* SR */

        vmovsd  0x10(%r10), %xmm10      /* vyL */
        vmovsd  0x18(%r10), %xmm11      /* vzL */
        vmovsd  0x10(%r11), %xmm12      /* vyR */
        vmovsd  0x18(%r11), %xmm13      /* vzR */

        /* u2L = ((uL*uL + vyL*vyL) + vzL*vzL) */
        vmulsd  %xmm4, %xmm4, %xmm14
        vmulsd  %xmm10, %xmm10, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm11, %xmm11, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14

        /* UL[] */
        vmovsd  %xmm6, 0x00(%rsp)       /* UL[0] */
        vmulsd  %xmm4, %xmm6, %xmm15    /* rL*uL */
        vmovsd  %xmm15, 0x08(%rsp)      /* UL[1] (= FL[0]) */
        vmulsd  %xmm10, %xmm6, %xmm1
        vmovsd  %xmm1, 0x10(%rsp)       /* UL[2] */
        vmulsd  %xmm11, %xmm6, %xmm1
        vmovsd  %xmm1, 0x18(%rsp)       /* UL[3] */
        /* UL[4] = 0.5*rL*u2L + eL */
        vmulsd  .Lhalf(%rip), %xmm6, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm2
        vmovsd  0x30(%r10), %xmm1       /* eL */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 0x20(%rsp)       /* UL[4] */

        /* FL[] */
        vmovsd  0x08(%rsp), %xmm1       /* FL[0] */
        vmovsd  %xmm1, 0x80(%rsp)
        vmulsd  %xmm4, %xmm1, %xmm2     /* FL[0]*uL */
        vaddsd  %xmm8, %xmm2, %xmm2     /* + pL */
        vmovsd  %xmm2, 0x88(%rsp)       /* FL[1] */
        vmulsd  %xmm10, %xmm1, %xmm2
        vmovsd  %xmm2, 0x90(%rsp)       /* FL[2] */
        vmulsd  %xmm11, %xmm1, %xmm2
        vmovsd  %xmm2, 0x98(%rsp)       /* FL[3] */
        vmovsd  0x20(%rsp), %xmm2       /* UL[4] */
        vaddsd  %xmm8, %xmm2, %xmm2     /* + pL */
        vmulsd  %xmm4, %xmm2, %xmm2     /* * uL */
        vmovsd  %xmm2, 0xa0(%rsp)       /* FL[4] */

        /* u2R = ((uR*uR + vyR*vyR) + vzR*vzR) */
        vmulsd  %xmm5, %xmm5, %xmm14
        vmulsd  %xmm12, %xmm12, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm13, %xmm13, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14

        /* UR[] */
        vmovsd  %xmm7, 0x40(%rsp)       /* UR[0] */
        vmulsd  %xmm5, %xmm7, %xmm15    /* rR*uR */
        vmovsd  %xmm15, 0x48(%rsp)      /* UR[1] (= FR[0]) */
        vmulsd  %xmm12, %xmm7, %xmm1
        vmovsd  %xmm1, 0x50(%rsp)       /* UR[2] */
        vmulsd  %xmm13, %xmm7, %xmm1
        vmovsd  %xmm1, 0x58(%rsp)       /* UR[3] */
        vmulsd  .Lhalf(%rip), %xmm7, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm2
        vmovsd  0x30(%r11), %xmm1       /* eR */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 0x60(%rsp)       /* UR[4] */

        /* FR[] */
        vmovsd  0x48(%rsp), %xmm1       /* FR[0] */
        vmovsd  %xmm1, 0xc0(%rsp)
        vmulsd  %xmm5, %xmm1, %xmm2     /* FR[0]*uR */
        vaddsd  %xmm9, %xmm2, %xmm2     /* + pR */
        vmovsd  %xmm2, 0xc8(%rsp)       /* FR[1] */
        vmulsd  %xmm12, %xmm1, %xmm2
        vmovsd  %xmm2, 0xd0(%rsp)       /* FR[2] */
        vmulsd  %xmm13, %xmm1, %xmm2
        vmovsd  %xmm2, 0xd8(%rsp)       /* FR[3] */
        vmovsd  0x60(%rsp), %xmm2       /* UR[4] */
        vaddsd  %xmm9, %xmm2, %xmm2     /* + pR */
        vmulsd  %xmm5, %xmm2, %xmm2     /* * uR */
        vmovsd  %xmm2, 0xe0(%rsp)       /* FR[4] */

        /* -------- hybrid & shock test -------- */
        testq   %r8, %r8
        je      .Lnshock
        movq    (%rcx), %rax
        orq     8(%rcx), %rax
        jne     .Lhybrid

.Lnshock:
        /* if (SL >= 0.0) F = FL */
        vpxor   %xmm1, %xmm1, %xmm1
        vmovsd  0x148(%rsp), %xmm2
        vucomisd %xmm1, %xmm2
        jae     .LcopyFL

        /* ---------- qs ---------- */
        vmovsd  0x150(%rsp), %xmm2      /* SR */
        vmovsd  0x198(%rsp), %xmm3      /* uR */
        vsubsd  %xmm3, %xmm2, %xmm4     /* SR-uR */
        vmovsd  0x178(%rsp), %xmm5      /* rR */
        vmulsd  %xmm3, %xmm5, %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6     /* (rR*uR)*(SR-uR) */
        vmovsd  0x148(%rsp), %xmm7      /* SL */
        vmovsd  0x190(%rsp), %xmm8      /* uL */
        vsubsd  %xmm8, %xmm7, %xmm9     /* SL-uL */
        vmovsd  0x170(%rsp), %xmm10     /* rL */
        vmulsd  %xmm8, %xmm10, %xmm11
        vmulsd  %xmm9, %xmm11, %xmm11   /* (rL*uL)*(SL-uL) */
        vsubsd  %xmm11, %xmm6, %xmm6
        vmovsd  0x180(%rsp), %xmm12     /* pL */
        vmovsd  0x188(%rsp), %xmm13     /* pR */
        vaddsd  %xmm12, %xmm6, %xmm6
        vsubsd  %xmm13, %xmm6, %xmm6    /* numerator */
        vmulsd  %xmm4, %xmm5, %xmm14    /* rR*(SR-uR) */
        vmulsd  %xmm9, %xmm10, %xmm15   /* rL*(SL-uL) */
        vsubsd  %xmm15, %xmm14, %xmm14  /* denominator */
        vdivsd  %xmm14, %xmm6, %xmm14   /* qs */
        vmovsd  %xmm14, 0x168(%rsp)     /* qs */
        vmovsd  %xmm9, 0x128(%rsp)      /* nL */
        vsubsd  %xmm14, %xmm7, %xmm15   /* SL - qs */
        vmovsd  %xmm15, 0x130(%rsp)     /* dL */
        vsubsd  %xmm3, %xmm2, %xmm9     /* SR - uR */
        vmovsd  %xmm9, 0x138(%rsp)      /* nR */
        vsubsd  %xmm14, %xmm2, %xmm15   /* SR - qs */
        vmovsd  %xmm15, 0x140(%rsp)     /* dR */

        /* ps = rL*nL*(qs-uL) + pL */
        vmovsd  0x128(%rsp), %xmm2      /* nL */
        vmulsd  %xmm2, %xmm10, %xmm3    /* rL*nL */
        vsubsd  %xmm8, %xmm14, %xmm4    /* qs - uL */
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm12, %xmm3, %xmm3    /* + pL */
        vmovsd  %xmm3, 0x160(%rsp)      /* ps */

        /* -------- star region selection -------- */
        vpxor   %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm14          /* qs >= 0 ? */
        jae     .Lleftstar
        vmovsd  0x150(%rsp), %xmm2      /* SR */
        vucomisd %xmm1, %xmm2           /* SR >= 0 ? */
        jae     .Lrightstar
        jmp     .LcopyFR

        /* ---------- left star region : S = SL, U = UL, FF = FL ---------- */
.Lleftstar:
        vmovsd  0x148(%rsp), %xmm1
        vmovsd  %xmm1, 0x158(%rsp)      /* S = SL */
        leaq    0x00(%rsp), %rax        /* U  = UL */
        leaq    0x80(%rsp), %rdx        /* FF = FL */
        vmovsd  0x128(%rsp), %xmm3      /* nL */
        vmovsd  0x130(%rsp), %xmm4      /* dL */

        vmovsd  0x00(%rsp), %xmm2       /* UL[0] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 0x100(%rsp)      /* US[0] */
        vmulsd  0x168(%rsp), %xmm2, %xmm2 /* US[1] = US[0]*qs */
        vmovsd  %xmm2, 0x108(%rsp)

        vmovsd  0x10(%rsp), %xmm2       /* UL[2] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 0x110(%rsp)      /* US[2] */

        vmovsd  0x18(%rsp), %xmm2       /* UL[3] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 0x118(%rsp)      /* US[3] */

        vmovsd  0x20(%rsp), %xmm2       /* UL[4] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2     /* (UL[4]*nL)/dL */
        vmovsd  0x160(%rsp), %xmm5      /* ps */
        vmulsd  0x168(%rsp), %xmm5, %xmm5 /* ps*qs */
        vmovsd  0x180(%rsp), %xmm6      /* pL */
        vmulsd  0x190(%rsp), %xmm6, %xmm6 /* pL*uL */
        vsubsd  %xmm6, %xmm5, %xmm5
        vdivsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  %xmm2, 0x120(%rsp)      /* US[4] */
        jmp     .Lfinal

        /* ---------- right star region : S = SR, U = UR, FF = FR ---------- */
.Lrightstar:
        vmovsd  0x150(%rsp), %xmm1
        vmovsd  %xmm1, 0x158(%rsp)      /* S = SR */
        leaq    0x40(%rsp), %rax        /* U  = UR */
        leaq    0xc0(%rsp), %rdx        /* FF = FR */
        vmovsd  0x138(%rsp), %xmm3      /* nR */
        vmovsd  0x140(%rsp), %xmm4      /* dR */

        vmovsd  0x40(%rsp), %xmm2       /* UR[0] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 0x100(%rsp)      /* US[0] */
        vmulsd  0x168(%rsp), %xmm2, %xmm2 /* US[1] = US[0]*qs */
        vmovsd  %xmm2, 0x108(%rsp)

        vmovsd  0x50(%rsp), %xmm2       /* UR[2] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 0x110(%rsp)      /* US[2] */

        vmovsd  0x58(%rsp), %xmm2       /* UR[3] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, 0x118(%rsp)      /* US[3] */

        vmovsd  0x60(%rsp), %xmm2       /* UR[4] */
        vmulsd  %xmm3, %xmm2, %xmm2
        vdivsd  %xmm4, %xmm2, %xmm2     /* (UR[4]*nR)/dR */
        vmovsd  0x160(%rsp), %xmm5      /* ps */
        vmulsd  0x168(%rsp), %xmm5, %xmm5 /* ps*qs */
        vmovsd  0x188(%rsp), %xmm6      /* pR */
        vmulsd  0x198(%rsp), %xmm6, %xmm6 /* pR*uR */
        vsubsd  %xmm6, %xmm5, %xmm5
        vdivsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  %xmm2, 0x120(%rsp)      /* US[4] */
        jmp     .Lfinal

        /* ---------- F[v] = FF[v] + S*(US[v] - U[v]) ---------- */
.Lfinal:
        vmovsd  0x158(%rsp), %xmm8      /* S */
        vmovupd (%rdx), %ymm1           /* FF[0..3] */
        vmovupd (%rax), %ymm2           /* U[0..3] */
        vmovupd 0x100(%rsp), %ymm3      /* US[0..3] */
        vsubpd  %ymm2, %ymm3, %ymm3     /* US - U */
        vbroadcastsd %xmm8, %ymm4       /* S */
        vmulpd  %ymm4, %ymm3, %ymm3     /* S*(US-U) */
        vaddpd  %ymm1, %ymm3, %ymm3     /* + FF */
        vmovupd %ymm3, (%r9)

        vmovsd  32(%rdx), %xmm1         /* FF[4] */
        vmovsd  32(%rax), %xmm2         /* U[4] */
        vmovsd  0x120(%rsp), %xmm3      /* US[4] */
        vsubsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm8, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, 32(%r9)          /* F[4] */
        jmp     .Ladvance

        /* ---------- F = FL ---------- */
.LcopyFL:
        vmovupd 0x80(%rsp), %ymm1
        vmovupd %ymm1, (%r9)
        vmovsd  0xa0(%rsp), %xmm1
        vmovsd  %xmm1, 32(%r9)
        jmp     .Ladvance

        /* ---------- F = FR ---------- */
.LcopyFR:
        vmovupd 0xc0(%rsp), %ymm1
        vmovupd %ymm1, (%r9)
        vmovsd  0xe0(%rsp), %xmm1
        vmovsd  %xmm1, 32(%r9)
        jmp     .Ladvance

        /* ---------- hybrid / shock flux ---------- */
.Lhybrid:
        vmovsd  0x148(%rsp), %xmm1      /* SL */
        vpxor   %xmm2, %xmm2, %xmm2
        vucomisd %xmm2, %xmm1
        jp      .Lhyb_ray               /* unordered -> Rayleigh */
        ja      .LcopyFL                /* SL > 0 */
        vmovsd  0x150(%rsp), %xmm3      /* SR */
        vucomisd %xmm2, %xmm3
        jp      .Lhyb_ray
        jb      .LcopyFR                /* SR < 0 */

.Lhyb_ray:
        vmovsd  0x148(%rsp), %xmm1      /* SL */
        vmovsd  0x150(%rsp), %xmm3      /* SR */
        vmulsd  %xmm3, %xmm1, %xmm4     /* SR*SL */
        vsubsd  %xmm1, %xmm3, %xmm5     /* SR-SL */
        vbroadcastsd %xmm3, %ymm6
        vbroadcastsd %xmm1, %ymm7
        vbroadcastsd %xmm4, %ymm8
        vbroadcastsd %xmm5, %ymm9

        vmovupd 0x80(%rsp), %ymm10      /* FL[0..3] */
        vmovupd 0xc0(%rsp), %ymm11      /* FR[0..3] */
        vmovupd 0x40(%rsp), %ymm12      /* UR[0..3] */
        vmovupd 0x00(%rsp), %ymm13      /* UL[0..3] */
        vmulpd  %ymm6, %ymm10, %ymm10   /* SR*FL */
        vmulpd  %ymm7, %ymm11, %ymm11   /* SL*FR */
        vsubpd  %ymm11, %ymm10, %ymm10  /* SR*FL - SL*FR */
        vsubpd  %ymm13, %ymm12, %ymm12  /* UR - UL */
        vmulpd  %ymm8, %ymm12, %ymm12   /* SR*SL*(UR-UL) */
        vaddpd  %ymm12, %ymm10, %ymm10
        vdivpd  %ymm9, %ymm10, %ymm10   /* / (SR-SL) */
        vmovupd %ymm10, (%r9)

        vmovsd  0xa0(%rsp), %xmm10      /* FL[4] */
        vmovsd  0xe0(%rsp), %xmm11      /* FR[4] */
        vmovsd  0x60(%rsp), %xmm12      /* UR[4] */
        vmovsd  0x20(%rsp), %xmm13      /* UL[4] */
        vmulsd  %xmm3, %xmm10, %xmm10   /* SR*FL[4] */
        vmulsd  %xmm1, %xmm11, %xmm11   /* SL*FR[4] */
        vsubsd  %xmm11, %xmm10, %xmm10
        vsubsd  %xmm13, %xmm12, %xmm12  /* UR[4]-UL[4] */
        vmulsd  %xmm4, %xmm12, %xmm12   /* SR*SL*(..) */
        vaddsd  %xmm12, %xmm10, %xmm10
        vdivsd  %xmm5, %xmm10, %xmm10
        vmovsd  %xmm10, 32(%r9)
        jmp     .Ladvance

        /* ---------- next face ---------- */
.Ladvance:
        addq    $56, %r10               /* next L */
        addq    $56, %r11               /* next R */
        addq    $40, %r9                /* next F */
        addq    $8, %rcx                /* next shock[f] */
        decq    %rdi
        jne     .Lloop

        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        ret

        .size   spark_riemann, .-spark_riemann
