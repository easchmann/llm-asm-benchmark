/* ni_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 *   rdi=n  rsi=q  rdx=shock  rcx=hybrid  r8=flux
 *   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 */

        .text

/* ---------------- stack frame offsets (all relative to aligned %rsp) ------- */
        .set S_LB,   0          /* left-face state of current cell  (8 dbl) */
        .set S_RB,   64         /* right-face state of current cell (8 dbl) */
        .set S_RP,   128        /* right-face state of previous cell(8 dbl) */
        .set S_TINY, 192
        .set S_SDEN, 200
        .set S_SPRE, 208
        .set S_CVIS, 216
        .set S_FX,   224        /* 5 flux components */
        .set S_UL,   264        /* conserved, left side */
        .set S_FL,   304        /* physical flux, left side */
        .set S_UR,   344
        .set S_FR,   384
        .set S_AL,   424        /* sound speed left */
        .set S_AR,   432

/* ------------------------------------------------------------------ RECON --
 * reconstruct 4 variables (at byte offset \off inside a cell) for cell in %r13
 * ymm14 = flattening coefficient (broadcast)
 * results: right-face -> S_RB+\off , left-face -> S_LB+\off
 */
.macro RECON off
        vmovupd (-112+\off)(%r13),%ymm0         /* s0 = cell c-2 */
        vmovupd (-56+\off)(%r13),%ymm1          /* s1 = cell c-1 */
        vmovupd (\off)(%r13),%ymm2              /* s2 = cell c   */
        vmovupd (56+\off)(%r13),%ymm3           /* s3 = cell c+1 */
        vmovupd (112+\off)(%r13),%ymm4          /* s4 = cell c+2 */

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        vmulpd  CTWO(%rip),%ymm1,%ymm8
        vsubpd  %ymm8,%ymm0,%ymm8
        vaddpd  %ymm2,%ymm8,%ymm8
        vmulpd  %ymm8,%ymm8,%ymm8
        vmulpd  C1312(%rip),%ymm8,%ymm8
        vmulpd  CFOUR(%rip),%ymm1,%ymm9
        vsubpd  %ymm9,%ymm0,%ymm9
        vmulpd  CTHREE(%rip),%ymm2,%ymm10
        vaddpd  %ymm10,%ymm9,%ymm9
        vmulpd  %ymm9,%ymm9,%ymm9
        vmulpd  CQTR(%rip),%ymm9,%ymm9
        vaddpd  %ymm9,%ymm8,%ymm5               /* b1 */

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        vmulpd  CTWO(%rip),%ymm2,%ymm8
        vsubpd  %ymm8,%ymm1,%ymm8
        vaddpd  %ymm3,%ymm8,%ymm8
        vmulpd  %ymm8,%ymm8,%ymm8
        vmulpd  C1312(%rip),%ymm8,%ymm8
        vsubpd  %ymm3,%ymm1,%ymm9
        vmulpd  %ymm9,%ymm9,%ymm9
        vmulpd  CQTR(%rip),%ymm9,%ymm9
        vaddpd  %ymm9,%ymm8,%ymm6               /* b2 */

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        vmulpd  CTWO(%rip),%ymm3,%ymm8
        vsubpd  %ymm8,%ymm2,%ymm8
        vaddpd  %ymm4,%ymm8,%ymm8
        vmulpd  %ymm8,%ymm8,%ymm8
        vmulpd  C1312(%rip),%ymm8,%ymm8
        vmulpd  CTHREE(%rip),%ymm2,%ymm9
        vmulpd  CFOUR(%rip),%ymm3,%ymm10
        vsubpd  %ymm10,%ymm9,%ymm9
        vaddpd  %ymm4,%ymm9,%ymm9
        vmulpd  %ymm9,%ymm9,%ymm9
        vmulpd  CQTR(%rip),%ymm9,%ymm9
        vaddpd  %ymm9,%ymm8,%ymm7               /* b3 */

        /* tau = |b1-b3| ; c_k = 1 + tau/(b_k+1e-36) */
        vsubpd  %ymm7,%ymm5,%ymm8
        vandpd  CABS(%rip),%ymm8,%ymm8          /* tau */
        vaddpd  CEPS(%rip),%ymm5,%ymm9
        vdivpd  %ymm9,%ymm8,%ymm5
        vaddpd  CONE(%rip),%ymm5,%ymm5          /* c1 */
        vaddpd  CEPS(%rip),%ymm6,%ymm9
        vdivpd  %ymm9,%ymm8,%ymm6
        vaddpd  CONE(%rip),%ymm6,%ymm6          /* c2 */
        vaddpd  CEPS(%rip),%ymm7,%ymm9
        vdivpd  %ymm9,%ymm8,%ymm7
        vaddpd  CONE(%rip),%ymm7,%ymm7          /* c3 */

        /* ---- right face value ---- */
        vmulpd  C01(%rip),%ymm5,%ymm11
        vmulpd  C06(%rip),%ymm6,%ymm12
        vmulpd  C03(%rip),%ymm7,%ymm13
        vaddpd  %ymm12,%ymm11,%ymm15
        vaddpd  %ymm13,%ymm15,%ymm15            /* sum of weights */
        /* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
        vmulpd  CTWO(%rip),%ymm0,%ymm8
        vmulpd  CSEVEN(%rip),%ymm1,%ymm9
        vsubpd  %ymm9,%ymm8,%ymm8
        vmulpd  CELEV(%rip),%ymm2,%ymm9
        vaddpd  %ymm9,%ymm8,%ymm8
        vdivpd  CSIX(%rip),%ymm8,%ymm8
        vmulpd  %ymm11,%ymm8,%ymm10
        /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
        vmulpd  CFIVE(%rip),%ymm2,%ymm8
        vsubpd  %ymm1,%ymm8,%ymm8
        vmulpd  CTWO(%rip),%ymm3,%ymm9
        vaddpd  %ymm9,%ymm8,%ymm8
        vdivpd  CSIX(%rip),%ymm8,%ymm8
        vmulpd  %ymm12,%ymm8,%ymm8
        vaddpd  %ymm8,%ymm10,%ymm10
        /* p3 = (2 s2 + 5 s3 - s4)/6 */
        vmulpd  CTWO(%rip),%ymm2,%ymm8
        vmulpd  CFIVE(%rip),%ymm3,%ymm9
        vaddpd  %ymm9,%ymm8,%ymm8
        vsubpd  %ymm4,%ymm8,%ymm8
        vdivpd  CSIX(%rip),%ymm8,%ymm8
        vmulpd  %ymm13,%ymm8,%ymm8
        vaddpd  %ymm8,%ymm10,%ymm10
        vdivpd  %ymm15,%ymm10,%ymm10            /* right */

        /* ---- left face value ---- */
        vmulpd  C03(%rip),%ymm5,%ymm11
        vmulpd  C06(%rip),%ymm6,%ymm12
        vmulpd  C01(%rip),%ymm7,%ymm13
        vaddpd  %ymm12,%ymm11,%ymm15
        vaddpd  %ymm13,%ymm15,%ymm15
        /* q1 = (-s0 + 5 s1 + 2 s2)/6 */
        vmulpd  CFIVE(%rip),%ymm1,%ymm6
        vsubpd  %ymm0,%ymm6,%ymm6
        vmulpd  CTWO(%rip),%ymm2,%ymm7
        vaddpd  %ymm7,%ymm6,%ymm6
        vdivpd  CSIX(%rip),%ymm6,%ymm6
        vmulpd  %ymm11,%ymm6,%ymm5
        /* q2 = (2 s1 + 5 s2 - s3)/6 */
        vmulpd  CTWO(%rip),%ymm1,%ymm6
        vmulpd  CFIVE(%rip),%ymm2,%ymm7
        vaddpd  %ymm7,%ymm6,%ymm6
        vsubpd  %ymm3,%ymm6,%ymm6
        vdivpd  CSIX(%rip),%ymm6,%ymm6
        vmulpd  %ymm12,%ymm6,%ymm6
        vaddpd  %ymm6,%ymm5,%ymm5
        /* q3 = (11 s2 - 7 s3 + 2 s4)/6 */
        vmulpd  CELEV(%rip),%ymm2,%ymm6
        vmulpd  CSEVEN(%rip),%ymm3,%ymm7
        vsubpd  %ymm7,%ymm6,%ymm6
        vmulpd  CTWO(%rip),%ymm4,%ymm7
        vaddpd  %ymm7,%ymm6,%ymm6
        vdivpd  CSIX(%rip),%ymm6,%ymm6
        vmulpd  %ymm13,%ymm6,%ymm6
        vaddpd  %ymm6,%ymm5,%ymm5
        vdivpd  %ymm15,%ymm5,%ymm5              /* left */

        /* flattening mix: v = f*v + (1-f)*s2 */
        vmovapd CONE(%rip),%ymm6
        vsubpd  %ymm14,%ymm6,%ymm6
        vmulpd  %ymm2,%ymm6,%ymm7
        vmulpd  %ymm14,%ymm10,%ymm10
        vaddpd  %ymm7,%ymm10,%ymm10
        vmulpd  %ymm14,%ymm5,%ymm5
        vaddpd  %ymm7,%ymm5,%ymm5

        /* monotonicity: (r-s2)*(s2-l) <= 0  ->  both = s2 */
        vsubpd  %ymm2,%ymm10,%ymm6
        vsubpd  %ymm5,%ymm2,%ymm7
        vmulpd  %ymm7,%ymm6,%ymm6
        vxorpd  %ymm7,%ymm7,%ymm7
        vcmppd  $0x1e,%ymm7,%ymm6,%ymm6         /* prod > 0 ? */
        vblendvpd %ymm6,%ymm10,%ymm2,%ymm10
        vblendvpd %ymm6,%ymm5,%ymm2,%ymm5

        vmovupd %ymm10,(S_RB+\off)(%rsp)
        vmovupd %ymm5,(S_LB+\off)(%rsp)
.endm

/* ------------------------------------------------------------------- SIDE --
 * sound speed, conserved vector and physical flux for one face state
 */
.macro SIDE sb, ub, fb, ab
        vmovsd  (\sb+40)(%rsp),%xmm0            /* gamma */
        vmulsd  (\sb+32)(%rsp),%xmm0,%xmm0      /* *p */
        vdivsd  (\sb+0)(%rsp),%xmm0,%xmm0       /* /rho */
        vsqrtsd %xmm0,%xmm0,%xmm0
        vmovsd  %xmm0,\ab(%rsp)
        vmovsd  (\sb+8)(%rsp),%xmm1             /* u */
        vmulsd  %xmm1,%xmm1,%xmm2
        vmovsd  (\sb+16)(%rsp),%xmm3            /* v */
        vmulsd  %xmm3,%xmm3,%xmm4
        vaddsd  %xmm4,%xmm2,%xmm2
        vmovsd  (\sb+24)(%rsp),%xmm5            /* w */
        vmulsd  %xmm5,%xmm5,%xmm4
        vaddsd  %xmm4,%xmm2,%xmm2               /* u^2+v^2+w^2 */
        vmovsd  (\sb+0)(%rsp),%xmm6             /* rho */
        vmulsd  CHALF(%rip),%xmm6,%xmm7
        vmulsd  %xmm2,%xmm7,%xmm7
        vaddsd  (\sb+48)(%rsp),%xmm7,%xmm7      /* E */
        vmovsd  %xmm6,(\ub+0)(%rsp)
        vmulsd  %xmm1,%xmm6,%xmm8               /* rho u */
        vmovsd  %xmm8,(\ub+8)(%rsp)
        vmulsd  %xmm3,%xmm6,%xmm9
        vmovsd  %xmm9,(\ub+16)(%rsp)
        vmulsd  %xmm5,%xmm6,%xmm10
        vmovsd  %xmm10,(\ub+24)(%rsp)
        vmovsd  %xmm7,(\ub+32)(%rsp)
        vmovsd  %xmm8,(\fb+0)(%rsp)
        vmulsd  %xmm1,%xmm8,%xmm11
        vaddsd  (\sb+32)(%rsp),%xmm11,%xmm11
        vmovsd  %xmm11,(\fb+8)(%rsp)
        vmulsd  %xmm1,%xmm9,%xmm11
        vmovsd  %xmm11,(\fb+16)(%rsp)
        vmulsd  %xmm1,%xmm10,%xmm11
        vmovsd  %xmm11,(\fb+24)(%rsp)
        vaddsd  (\sb+32)(%rsp),%xmm7,%xmm11
        vmulsd  %xmm1,%xmm11,%xmm11
        vmovsd  %xmm11,(\fb+32)(%rsp)
.endm

/* ------------------------------------------------------------------- STAR --
 * HLLC star state flux for the chosen side.  xmm8 = qs, xmm11 = ps, \S = wave
 */
.macro STAR sb, ub, fb, S
        vsubsd  (\sb+8)(%rsp),\S,%xmm12         /* k  = S - u  */
        vsubsd  %xmm8,\S,%xmm13                 /* dd = S - qs */
        vmovsd  (\sb+0)(%rsp),%xmm14
        vmulsd  %xmm12,%xmm14,%xmm14
        vdivsd  %xmm13,%xmm14,%xmm14            /* rstar */
        vmovsd  (\ub+0)(%rsp),%xmm15
        vsubsd  %xmm15,%xmm14,%xmm15
        vmulsd  \S,%xmm15,%xmm15
        vaddsd  (\fb+0)(%rsp),%xmm15,%xmm15
        vmovsd  %xmm15,(S_FX+0)(%rsp)
        vmulsd  %xmm8,%xmm14,%xmm15
        vsubsd  (\ub+8)(%rsp),%xmm15,%xmm15
        vmulsd  \S,%xmm15,%xmm15
        vaddsd  (\fb+8)(%rsp),%xmm15,%xmm15
        vmovsd  %xmm15,(S_FX+8)(%rsp)
        vmovsd  (\sb+16)(%rsp),%xmm15
        vmulsd  %xmm14,%xmm15,%xmm15
        vsubsd  (\ub+16)(%rsp),%xmm15,%xmm15
        vmulsd  \S,%xmm15,%xmm15
        vaddsd  (\fb+16)(%rsp),%xmm15,%xmm15
        vmovsd  %xmm15,(S_FX+16)(%rsp)
        vmovsd  (\sb+24)(%rsp),%xmm15
        vmulsd  %xmm14,%xmm15,%xmm15
        vsubsd  (\ub+24)(%rsp),%xmm15,%xmm15
        vmulsd  \S,%xmm15,%xmm15
        vaddsd  (\fb+24)(%rsp),%xmm15,%xmm15
        vmovsd  %xmm15,(S_FX+24)(%rsp)
        vmovsd  (\ub+32)(%rsp),%xmm15
        vmulsd  %xmm12,%xmm15,%xmm15            /* E k */
        vmulsd  %xmm8,%xmm11,%xmm0              /* ps qs */
        vaddsd  %xmm0,%xmm15,%xmm15
        vmovsd  (\sb+32)(%rsp),%xmm0
        vmulsd  (\sb+8)(%rsp),%xmm0,%xmm0       /* p u */
        vsubsd  %xmm0,%xmm15,%xmm15
        vdivsd  %xmm13,%xmm15,%xmm15
        vsubsd  (\ub+32)(%rsp),%xmm15,%xmm15
        vmulsd  \S,%xmm15,%xmm15
        vaddsd  (\fb+32)(%rsp),%xmm15,%xmm15
        vmovsd  %xmm15,(S_FX+32)(%rsp)
.endm

/* viscous momentum component at byte offset \o */
.macro VISCMOM o
        vmovsd  0(%r9),%xmm3
        vmulsd  \o(%r9),%xmm3,%xmm3
        vmovsd  0(%r13),%xmm4
        vmulsd  \o(%r13),%xmm4,%xmm4
        vsubsd  %xmm4,%xmm3,%xmm3
        vmulsd  %xmm0,%xmm3,%xmm3
        vaddsd  (S_FX+\o)(%rsp),%xmm3,%xmm3
        vmovsd  %xmm3,(S_FX+\o)(%rsp)
.endm

/* total energy of a raw cell -> \dst */
.macro VISCE base, dst
        vmovsd  8(\base),%xmm5
        vmulsd  %xmm5,%xmm5,%xmm5
        vmovsd  16(\base),%xmm6
        vmulsd  %xmm6,%xmm6,%xmm6
        vaddsd  %xmm6,%xmm5,%xmm5
        vmovsd  24(\base),%xmm6
        vmulsd  %xmm6,%xmm6,%xmm6
        vaddsd  %xmm6,%xmm5,%xmm5
        vmulsd  0(\base),%xmm5,%xmm5
        vmulsd  CHALF(%rip),%xmm5,%xmm5
        vaddsd  48(\base),%xmm5,\dst
.endm

/* ========================================================================== */
        .globl  ni_faceflux
        .type   ni_faceflux,@function
ni_faceflux:
        push    %rbp
        mov     %rsp,%rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $640,%rsp
        and     $-32,%rsp

        vmovsd  %xmm0,S_TINY(%rsp)
        vmovsd  %xmm1,S_SDEN(%rsp)
        vmovsd  %xmm2,S_SPRE(%rsp)
        vmovsd  %xmm3,S_CVIS(%rsp)

        mov     %rdi,%r15                       /* n */
        mov     %rdx,%r12                       /* shock */
        mov     %r8,%r14                        /* flux write pointer */
        lea     112(%rsi),%r13                  /* cell c = -1 base */
        mov     $-1,%rbx                        /* c */

/* ------------------------------- per-cell loop ---------------------------- */
.Lloop:
        /* ---------- step 1: flattening coefficient ---------- */
        vmovsd  88(%r13),%xmm0                  /* p[c+1] */
        vsubsd  -24(%r13),%xmm0,%xmm0           /* - p[c-1] */
        vandpd  CABS(%rip),%xmm0,%xmm0          /* d */
        vmovsd  144(%r13),%xmm1                 /* p[c+2] */
        vsubsd  -80(%r13),%xmm1,%xmm1           /* - p[c-2] */
        vandpd  CABS(%rip),%xmm1,%xmm1
        vmaxsd  CT99(%rip),%xmm1,%xmm1
        vdivsd  %xmm1,%xmm0,%xmm2               /* b */
        vmovsd  40(%r13),%xmm3                  /* gamma */
        vmulsd  32(%r13),%xmm3,%xmm3            /* gamma*p */
        vdivsd  %xmm3,%xmm0,%xmm3               /* z */
        vmovsd  C085(%rip),%xmm4
        vsubsd  %xmm2,%xmm4,%xmm4
        vdivsd  C010(%rip),%xmm4,%xmm4
        vxorpd  %xmm5,%xmm5,%xmm5
        vmaxsd  %xmm5,%xmm4,%xmm4
        vminsd  CONE(%rip),%xmm4,%xmm4          /* t1 in [0,1] */
        vmovsd  C075(%rip),%xmm6
        vsubsd  %xmm3,%xmm6,%xmm6
        vdivsd  C050(%rip),%xmm6,%xmm6
        vminsd  CONE(%rip),%xmm6,%xmm6          /* t2 <= 1 */
        vmaxsd  %xmm6,%xmm4,%xmm4
        vminsd  CONE(%rip),%xmm4,%xmm4
        vmovsd  CONE(%rip),%xmm7
        vmovsd  64(%r13),%xmm8                  /* u[c+1] */
        vcomisd 8(%r13),%xmm8                   /* vs u[c] */
        jnb     1f
        vmovapd %xmm4,%xmm7
1:      vbroadcastsd %xmm7,%ymm14

        /* ---------- step 2: reconstruction ---------- */
        RECON 0
        RECON 24

        /* floors on density and pressure */
        vmovsd  S_SDEN(%rsp),%xmm0
        vmaxsd  (S_LB+0)(%rsp),%xmm0,%xmm1
        vmovsd  %xmm1,(S_LB+0)(%rsp)
        vmaxsd  (S_RB+0)(%rsp),%xmm0,%xmm1
        vmovsd  %xmm1,(S_RB+0)(%rsp)
        vmovsd  S_SPRE(%rsp),%xmm0
        vmaxsd  (S_LB+32)(%rsp),%xmm0,%xmm1
        vmovsd  %xmm1,(S_LB+32)(%rsp)
        vmaxsd  (S_RB+32)(%rsp),%xmm0,%xmm1
        vmovsd  %xmm1,(S_RB+32)(%rsp)

        test    %rbx,%rbx
        js      .Lnoface

        /* ---------- step 3: Riemann solver at face f = c ---------- */
        vmovsd  (S_RP+0)(%rsp),%xmm0
        vminsd  (S_LB+0)(%rsp),%xmm0,%xmm0
        vminsd  (S_RP+32)(%rsp),%xmm0,%xmm0
        vminsd  (S_LB+32)(%rsp),%xmm0,%xmm0
        vcomisd S_TINY(%rsp),%xmm0
        jb      .Lzero

        SIDE S_RP, S_UL, S_FL, S_AL
        SIDE S_LB, S_UR, S_FR, S_AR

        vmovsd  (S_RP+8)(%rsp),%xmm0
        vmovsd  S_AL(%rsp),%xmm1
        vsubsd  %xmm1,%xmm0,%xmm2
        vaddsd  %xmm1,%xmm0,%xmm3
        vmovsd  (S_LB+8)(%rsp),%xmm4
        vmovsd  S_AR(%rsp),%xmm5
        vsubsd  %xmm5,%xmm4,%xmm6
        vaddsd  %xmm5,%xmm4,%xmm7
        vminsd  %xmm6,%xmm2,%xmm2               /* SL */
        vmaxsd  %xmm7,%xmm3,%xmm3               /* SR */
        vxorpd  %xmm0,%xmm0,%xmm0

        test    %rcx,%rcx
        jz      .Lhllc
        mov     (%r12,%rbx,8),%rax
        or      8(%r12,%rbx,8),%rax
        jz      .Lhllc

        /* ---- HLL ---- */
        vcomisd %xmm0,%xmm2
        ja      .LcpFL
        vcomisd %xmm0,%xmm3
        jb      .LcpFR
        vsubsd  %xmm2,%xmm3,%xmm4               /* SR-SL */
        vmulsd  %xmm2,%xmm3,%xmm5               /* SR*SL */
        xor     %r9,%r9
2:      vmovsd  S_FL(%rsp,%r9,1),%xmm6
        vmulsd  %xmm3,%xmm6,%xmm6
        vmovsd  S_FR(%rsp,%r9,1),%xmm7
        vmulsd  %xmm2,%xmm7,%xmm7
        vsubsd  %xmm7,%xmm6,%xmm6
        vmovsd  S_UR(%rsp,%r9,1),%xmm7
        vsubsd  S_UL(%rsp,%r9,1),%xmm7,%xmm7
        vmulsd  %xmm5,%xmm7,%xmm7
        vaddsd  %xmm7,%xmm6,%xmm6
        vdivsd  %xmm4,%xmm6,%xmm6
        vmovsd  %xmm6,S_FX(%rsp,%r9,1)
        add     $8,%r9
        cmp     $40,%r9
        jb      2b
        jmp     .Lvisc

        /* ---- HLLC ---- */
.Lhllc:
        vcomisd %xmm0,%xmm2
        jae     .LcpFL
        vcomisd %xmm0,%xmm3
        jb      .LcpFR
        vmovsd  (S_RP+0)(%rsp),%xmm4
        vsubsd  (S_RP+8)(%rsp),%xmm2,%xmm5
        vmulsd  %xmm5,%xmm4,%xmm4               /* mL */
        vmovsd  (S_LB+0)(%rsp),%xmm6
        vsubsd  (S_LB+8)(%rsp),%xmm3,%xmm7
        vmulsd  %xmm7,%xmm6,%xmm6               /* mR */
        vmovsd  (S_LB+8)(%rsp),%xmm8
        vmulsd  %xmm6,%xmm8,%xmm8               /* mR uR */
        vmovsd  (S_RP+8)(%rsp),%xmm9
        vmulsd  %xmm4,%xmm9,%xmm9               /* mL uL */
        vsubsd  %xmm9,%xmm8,%xmm8
        vaddsd  (S_RP+32)(%rsp),%xmm8,%xmm8
        vsubsd  (S_LB+32)(%rsp),%xmm8,%xmm8
        vsubsd  %xmm4,%xmm6,%xmm10              /* mR-mL */
        vdivsd  %xmm10,%xmm8,%xmm8              /* qs */
        vsubsd  (S_RP+8)(%rsp),%xmm8,%xmm11
        vmulsd  %xmm4,%xmm11,%xmm11
        vaddsd  (S_RP+32)(%rsp),%xmm11,%xmm11   /* ps */
        vcomisd %xmm0,%xmm8
        jb      3f
        STAR S_RP, S_UL, S_FL, %xmm2
        jmp     .Lvisc
3:      STAR S_LB, S_UR, S_FR, %xmm3
        jmp     .Lvisc

.LcpFL:
        vmovupd S_FL(%rsp),%ymm0
        vmovupd %ymm0,S_FX(%rsp)
        vmovsd  (S_FL+32)(%rsp),%xmm1
        vmovsd  %xmm1,(S_FX+32)(%rsp)
        jmp     .Lvisc
.LcpFR:
        vmovupd S_FR(%rsp),%ymm0
        vmovupd %ymm0,S_FX(%rsp)
        vmovsd  (S_FR+32)(%rsp),%xmm1
        vmovsd  %xmm1,(S_FX+32)(%rsp)
        jmp     .Lvisc
.Lzero:
        vxorpd  %xmm0,%xmm0,%xmm0
        vmovsd  %xmm0,(S_FX+0)(%rsp)
        vmovsd  %xmm0,(S_FX+8)(%rsp)
        vmovsd  %xmm0,(S_FX+16)(%rsp)
        vmovsd  %xmm0,(S_FX+24)(%rsp)
        vmovsd  %xmm0,(S_FX+32)(%rsp)

        /* ---------- step 4: artificial viscosity ---------- */
.Lvisc:
        vmovsd  S_CVIS(%rsp),%xmm0
        vxorpd  %xmm1,%xmm1,%xmm1
        vucomisd %xmm1,%xmm0
        je      .Lstore
        lea     -56(%r13),%r9                   /* cell f-1 */
        vmovsd  8(%r9),%xmm2
        vsubsd  8(%r13),%xmm2,%xmm2
        vmaxsd  %xmm1,%xmm2,%xmm2
        vmulsd  %xmm2,%xmm0,%xmm0               /* nu */
        vmovsd  0(%r9),%xmm3
        vsubsd  0(%r13),%xmm3,%xmm3
        vmulsd  %xmm0,%xmm3,%xmm3
        vaddsd  (S_FX+0)(%rsp),%xmm3,%xmm3
        vmovsd  %xmm3,(S_FX+0)(%rsp)
        VISCMOM 8
        VISCMOM 16
        VISCMOM 24
        VISCE %r9, %xmm7
        VISCE %r13, %xmm8
        vsubsd  %xmm8,%xmm7,%xmm7
        vmulsd  %xmm0,%xmm7,%xmm7
        vaddsd  (S_FX+32)(%rsp),%xmm7,%xmm7
        vmovsd  %xmm7,(S_FX+32)(%rsp)

.Lstore:
        vmovapd S_FX(%rsp),%ymm0
        vmovupd %ymm0,(%r14)
        vmovsd  (S_FX+32)(%rsp),%xmm1
        vmovsd  %xmm1,32(%r14)
        add     $40,%r14

.Lnoface:
        /* current right-face state becomes previous for the next face */
        vmovapd (S_RB)(%rsp),%ymm0
        vmovapd (S_RB+32)(%rsp),%ymm1
        vmovapd %ymm0,(S_RP)(%rsp)
        vmovapd %ymm1,(S_RP+32)(%rsp)
        add     $56,%r13
        inc     %rbx
        cmp     %r15,%rbx
        jle     .Lloop

        vzeroupper
        lea     -40(%rbp),%rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   ni_faceflux,.-ni_faceflux

/* ---------------------------------- constants ----------------------------- */
        .section .rodata
        .align  32
CONE:   .double 1.0,1.0,1.0,1.0
CTWO:   .double 2.0,2.0,2.0,2.0
CTHREE: .double 3.0,3.0,3.0,3.0
CFOUR:  .double 4.0,4.0,4.0,4.0
CFIVE:  .double 5.0,5.0,5.0,5.0
CSIX:   .double 6.0,6.0,6.0,6.0
CSEVEN: .double 7.0,7.0,7.0,7.0
CELEV:  .double 11.0,11.0,11.0,11.0
CQTR:   .double 0.25,0.25,0.25,0.25
CHALF:  .double 0.5,0.5,0.5,0.5
C1312:  .quad   0x3FF1555555555555, 0x3FF1555555555555
        .quad   0x3FF1555555555555, 0x3FF1555555555555
CEPS:   .double 1e-36,1e-36,1e-36,1e-36
C01:    .double 0.1,0.1,0.1,0.1
C06:    .double 0.6,0.6,0.6,0.6
C03:    .double 0.3,0.3,0.3,0.3
CABS:   .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
C085:   .double 0.85,0.85,0.85,0.85
C075:   .double 0.75,0.75,0.75,0.75
C010:   .double 0.10,0.10,0.10,0.10
C050:   .double 0.50,0.50,0.50,0.50
CT99:   .double 1e-99,1e-99,1e-99,1e-99

        .section .note.GNU-stack,"",@progbits
