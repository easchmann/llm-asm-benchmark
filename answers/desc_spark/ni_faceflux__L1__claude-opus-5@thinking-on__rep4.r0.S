/* ni_faceflux : WENO reconstruction + HLL/HLLC Riemann flux, x86-64 AVX
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 * xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 */

        .section .rodata
        .align 16
cABS:   .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
cHALF:  .double 0.5
cQTR:   .double 0.25
cONE:   .double 1.0
cTHREE: .double 3.0
cFOUR:  .double 4.0
cFIVE:  .double 5.0
cSIX:   .double 6.0
cSEVEN: .double 7.0
cELEV:  .double 11.0
c1312:  .double 1.08333333333333333333333333333
cE36:   .double 1.0e-36
cE99:   .double 1.0e-99
c085:   .double 0.85
c010:   .double 0.10
c075:   .double 0.75
c050:   .double 0.50
cW01:   .double 0.1
cW06:   .double 0.6
cW03:   .double 0.3

/* ------------------------------------------------------------------ */
/* stack frame layout (offsets from %rsp)                              */
        .set OFF_L,     0       /* left[c]   : 7 doubles              */
        .set OFF_R,     56      /* right[c]  : 7 doubles              */
        .set OFF_PR,    112     /* right[c-1]: 7 doubles              */
        .set OFF_FLAT,  168
        .set OFF_UL,    176     /* 5 doubles */
        .set OFF_UR,    216
        .set OFF_FL,    256
        .set OFF_FR,    296
        .set OFF_F,     336
        .set OFF_TINY,  376
        .set OFF_SDENS, 384
        .set OFF_SPRES, 392
        .set OFF_CVISC, 400
        .set OFF_HYB,   408
        .set OFF_SL,    416
        .set OFF_SR,    424
        .set OFF_QS,    432
        .set OFF_PS,    440
        .set FRAME,     520

/* ------------------------------------------------------------------ */
/* WENO reconstruction of variable k of cell c (cell base in %rbp)     */
        .macro RECON k
        vmovsd  -112+8*\k(%rbp),%xmm0           /* s0 */
        vmovsd  -56+8*\k(%rbp),%xmm1            /* s1 */
        vmovsd  8*\k(%rbp),%xmm2                /* s2 */
        vmovsd  56+8*\k(%rbp),%xmm3             /* s3 */
        vmovsd  112+8*\k(%rbp),%xmm4            /* s4 */

        /* b1 -> xmm5 */
        vaddsd  %xmm1,%xmm1,%xmm12
        vsubsd  %xmm12,%xmm0,%xmm13
        vaddsd  %xmm2,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  c1312(%rip),%xmm13,%xmm5
        vmulsd  cFOUR(%rip),%xmm1,%xmm13
        vsubsd  %xmm13,%xmm0,%xmm13
        vmulsd  cTHREE(%rip),%xmm2,%xmm14
        vaddsd  %xmm14,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  cQTR(%rip),%xmm13,%xmm13
        vaddsd  %xmm13,%xmm5,%xmm5
        /* b2 -> xmm6 */
        vaddsd  %xmm2,%xmm2,%xmm12
        vsubsd  %xmm12,%xmm1,%xmm13
        vaddsd  %xmm3,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  c1312(%rip),%xmm13,%xmm6
        vsubsd  %xmm3,%xmm1,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  cQTR(%rip),%xmm13,%xmm13
        vaddsd  %xmm13,%xmm6,%xmm6
        /* b3 -> xmm7 */
        vaddsd  %xmm3,%xmm3,%xmm12
        vsubsd  %xmm12,%xmm2,%xmm13
        vaddsd  %xmm4,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  c1312(%rip),%xmm13,%xmm7
        vmulsd  cTHREE(%rip),%xmm2,%xmm13
        vmulsd  cFOUR(%rip),%xmm3,%xmm14
        vsubsd  %xmm14,%xmm13,%xmm13
        vaddsd  %xmm4,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  cQTR(%rip),%xmm13,%xmm13
        vaddsd  %xmm13,%xmm7,%xmm7
        /* tau = |b1-b3| */
        vsubsd  %xmm7,%xmm5,%xmm8
        vandpd  cABS(%rip),%xmm8,%xmm8
        /* c1,c2,c3 */
        vaddsd  cE36(%rip),%xmm5,%xmm13
        vdivsd  %xmm13,%xmm8,%xmm9
        vaddsd  cONE(%rip),%xmm9,%xmm9
        vaddsd  cE36(%rip),%xmm6,%xmm13
        vdivsd  %xmm13,%xmm8,%xmm10
        vaddsd  cONE(%rip),%xmm10,%xmm10
        vaddsd  cE36(%rip),%xmm7,%xmm13
        vdivsd  %xmm13,%xmm8,%xmm11
        vaddsd  cONE(%rip),%xmm11,%xmm11

        /* ---- right state ---- */
        vmulsd  cW01(%rip),%xmm9,%xmm5
        vmulsd  cW06(%rip),%xmm10,%xmm6
        vmulsd  cW03(%rip),%xmm11,%xmm7
        vaddsd  %xmm6,%xmm5,%xmm8
        vaddsd  %xmm7,%xmm8,%xmm8
        vdivsd  %xmm8,%xmm5,%xmm5
        vdivsd  %xmm8,%xmm6,%xmm6
        vdivsd  %xmm8,%xmm7,%xmm7
        /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
        vaddsd  %xmm0,%xmm0,%xmm13
        vmulsd  cSEVEN(%rip),%xmm1,%xmm14
        vsubsd  %xmm14,%xmm13,%xmm13
        vmulsd  cELEV(%rip),%xmm2,%xmm14
        vaddsd  %xmm14,%xmm13,%xmm13
        vdivsd  cSIX(%rip),%xmm13,%xmm13
        vmulsd  %xmm13,%xmm5,%xmm15
        /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
        vmulsd  cFIVE(%rip),%xmm2,%xmm13
        vsubsd  %xmm1,%xmm13,%xmm13
        vaddsd  %xmm3,%xmm13,%xmm13
        vaddsd  %xmm3,%xmm13,%xmm13
        vdivsd  cSIX(%rip),%xmm13,%xmm13
        vmulsd  %xmm13,%xmm6,%xmm13
        vaddsd  %xmm13,%xmm15,%xmm15
        /* R3 = (2*s2 + 5*s3 - s4)/6 */
        vaddsd  %xmm2,%xmm2,%xmm13
        vmulsd  cFIVE(%rip),%xmm3,%xmm14
        vaddsd  %xmm14,%xmm13,%xmm13
        vsubsd  %xmm4,%xmm13,%xmm13
        vdivsd  cSIX(%rip),%xmm13,%xmm13
        vmulsd  %xmm13,%xmm7,%xmm13
        vaddsd  %xmm13,%xmm15,%xmm15            /* r */

        /* ---- left state ---- */
        vmulsd  cW03(%rip),%xmm9,%xmm5
        vmulsd  cW06(%rip),%xmm10,%xmm6
        vmulsd  cW01(%rip),%xmm11,%xmm7
        vaddsd  %xmm6,%xmm5,%xmm8
        vaddsd  %xmm7,%xmm8,%xmm8
        vdivsd  %xmm8,%xmm5,%xmm5
        vdivsd  %xmm8,%xmm6,%xmm6
        vdivsd  %xmm8,%xmm7,%xmm7
        /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
        vmulsd  cFIVE(%rip),%xmm1,%xmm13
        vsubsd  %xmm0,%xmm13,%xmm13
        vaddsd  %xmm2,%xmm13,%xmm13
        vaddsd  %xmm2,%xmm13,%xmm13
        vdivsd  cSIX(%rip),%xmm13,%xmm13
        vmulsd  %xmm13,%xmm5,%xmm12
        /* L2 = (2*s1 + 5*s2 - s3)/6 */
        vaddsd  %xmm1,%xmm1,%xmm13
        vmulsd  cFIVE(%rip),%xmm2,%xmm14
        vaddsd  %xmm14,%xmm13,%xmm13
        vsubsd  %xmm3,%xmm13,%xmm13
        vdivsd  cSIX(%rip),%xmm13,%xmm13
        vmulsd  %xmm13,%xmm6,%xmm13
        vaddsd  %xmm13,%xmm12,%xmm12
        /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
        vmulsd  cELEV(%rip),%xmm2,%xmm13
        vmulsd  cSEVEN(%rip),%xmm3,%xmm14
        vsubsd  %xmm14,%xmm13,%xmm13
        vaddsd  %xmm4,%xmm13,%xmm13
        vaddsd  %xmm4,%xmm13,%xmm13
        vdivsd  cSIX(%rip),%xmm13,%xmm13
        vmulsd  %xmm13,%xmm7,%xmm13
        vaddsd  %xmm13,%xmm12,%xmm12            /* l */

        /* flattening blend */
        vmovsd  OFF_FLAT(%rsp),%xmm6
        vmovsd  cONE(%rip),%xmm7
        vsubsd  %xmm6,%xmm7,%xmm7               /* 1-flat */
        vmulsd  %xmm2,%xmm7,%xmm7               /* (1-flat)*s2 */
        vmulsd  %xmm6,%xmm12,%xmm12
        vaddsd  %xmm7,%xmm12,%xmm12
        vmulsd  %xmm6,%xmm15,%xmm15
        vaddsd  %xmm7,%xmm15,%xmm15
        /* monotonicity */
        vsubsd  %xmm2,%xmm15,%xmm5
        vsubsd  %xmm12,%xmm2,%xmm6
        vmulsd  %xmm6,%xmm5,%xmm5
        vxorpd  %xmm7,%xmm7,%xmm7
        vucomisd %xmm7,%xmm5
        ja      1f
        vmovapd %xmm2,%xmm12
        vmovapd %xmm2,%xmm15
1:
        vmovsd  %xmm12,OFF_L+8*\k(%rsp)
        vmovsd  %xmm15,OFF_R+8*\k(%rsp)
        .endm

/* ------------------------------------------------------------------ */
/* conserved vector + physical flux from a face state                  */
/*  sb = state offset, ub = U offset, fb = F offset                    */
        .macro BUILD sb, ub, fb
        vmovsd  \sb+0(%rsp),%xmm0               /* rho */
        vmovsd  \sb+8(%rsp),%xmm1               /* u   */
        vmovsd  \sb+16(%rsp),%xmm2              /* v   */
        vmovsd  \sb+24(%rsp),%xmm3              /* w   */
        vmovsd  \sb+32(%rsp),%xmm4              /* p   */
        vmovsd  %xmm0,\ub+0(%rsp)
        vmulsd  %xmm1,%xmm0,%xmm5
        vmovsd  %xmm5,\ub+8(%rsp)
        vmulsd  %xmm2,%xmm0,%xmm6
        vmovsd  %xmm6,\ub+16(%rsp)
        vmulsd  %xmm3,%xmm0,%xmm7
        vmovsd  %xmm7,\ub+24(%rsp)
        vmulsd  %xmm1,%xmm1,%xmm8
        vmulsd  %xmm2,%xmm2,%xmm9
        vaddsd  %xmm9,%xmm8,%xmm8
        vmulsd  %xmm3,%xmm3,%xmm9
        vaddsd  %xmm9,%xmm8,%xmm8
        vmulsd  cHALF(%rip),%xmm0,%xmm9
        vmulsd  %xmm9,%xmm8,%xmm8
        vaddsd  \sb+48(%rsp),%xmm8,%xmm8        /* U4 */
        vmovsd  %xmm8,\ub+32(%rsp)
        vmulsd  %xmm1,%xmm0,%xmm9
        vmovsd  %xmm9,\fb+0(%rsp)
        vmulsd  %xmm1,%xmm5,%xmm9
        vaddsd  %xmm4,%xmm9,%xmm9
        vmovsd  %xmm9,\fb+8(%rsp)
        vmulsd  %xmm1,%xmm6,%xmm9
        vmovsd  %xmm9,\fb+16(%rsp)
        vmulsd  %xmm1,%xmm7,%xmm9
        vmovsd  %xmm9,\fb+24(%rsp)
        vaddsd  %xmm4,%xmm8,%xmm9
        vmulsd  %xmm1,%xmm9,%xmm9
        vmovsd  %xmm9,\fb+32(%rsp)
        .endm

/* copy 5 doubles inside frame */
        .macro COPY5 s, d
        vmovupd \s+0(%rsp),%ymm0
        vmovsd  \s+32(%rsp),%xmm1
        vmovupd %ymm0,\d+0(%rsp)
        vmovsd  %xmm1,\d+32(%rsp)
        .endm

/* ------------------------------------------------------------------ */
        .text
        .globl  ni_faceflux
        .type   ni_faceflux,@function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME,%rsp

        movq    %rdi,%r15                       /* n */
        leaq    168(%rsi),%r12                  /* &q[cell 0] */
        leaq    8(%rdx),%r14                    /* &shock[cell 0] */
        movq    %r8,%r13                        /* flux */
        movq    %rcx,OFF_HYB(%rsp)
        vmovsd  %xmm0,OFF_TINY(%rsp)
        vmovsd  %xmm1,OFF_SDENS(%rsp)
        vmovsd  %xmm2,OFF_SPRES(%rsp)
        vmovsd  %xmm3,OFF_CVISC(%rsp)

        movq    $-1,%rbx                        /* c = -1 */

/* =================== main loop over cells c = -1 .. n ============== */
.Lloop:
        movq    %rbx,%rax
        imulq   $56,%rax
        leaq    (%r12,%rax),%rbp                /* base of cell c */

/* ---------------- step 1 : flattening coefficient ------------------ */
        vmovsd  88(%rbp),%xmm0                  /* p[c+1] */
        vsubsd  -24(%rbp),%xmm0,%xmm0           /* - p[c-1] */
        vandpd  cABS(%rip),%xmm0,%xmm0          /* d1 */
        vmovsd  144(%rbp),%xmm1                 /* p[c+2] */
        vsubsd  -80(%rbp),%xmm1,%xmm1           /* - p[c-2] */
        vandpd  cABS(%rip),%xmm1,%xmm1          /* d2 */
        vmaxsd  cE99(%rip),%xmm1,%xmm1
        vdivsd  %xmm1,%xmm0,%xmm2               /* b */
        vmovsd  40(%rbp),%xmm3                  /* gamma[c] */
        vmulsd  32(%rbp),%xmm3,%xmm3            /* g*p */
        vdivsd  %xmm3,%xmm0,%xmm3               /* z */
        vmovsd  c085(%rip),%xmm4
        vsubsd  %xmm2,%xmm4,%xmm4
        vdivsd  c010(%rip),%xmm4,%xmm4
        vminsd  cONE(%rip),%xmm4,%xmm4
        vxorpd  %xmm5,%xmm5,%xmm5
        vmaxsd  %xmm5,%xmm4,%xmm4               /* a */
        vmovsd  cONE(%rip),%xmm6                /* g = 1 */
        vmovsd  64(%rbp),%xmm7                  /* u[c+1] */
        vucomisd 8(%rbp),%xmm7                  /* vs u[c] */
        jnb     .Lnoflat
        vmovsd  c075(%rip),%xmm6
        vsubsd  %xmm3,%xmm6,%xmm6
        vdivsd  c050(%rip),%xmm6,%xmm6
        vminsd  cONE(%rip),%xmm6,%xmm6
        vmaxsd  %xmm4,%xmm6,%xmm6
.Lnoflat:
        vminsd  cONE(%rip),%xmm6,%xmm6
        vmovsd  %xmm6,OFF_FLAT(%rsp)

/* ---------------- step 2 : face states of cell c ------------------- */
        .irp k,0,1,2,3,4,5,6
        RECON   \k
        .endr
        /* floors on density and pressure */
        vmovsd  OFF_SDENS(%rsp),%xmm0
        vmovsd  OFF_SPRES(%rsp),%xmm1
        vmovsd  OFF_L+0(%rsp),%xmm2
        vmaxsd  %xmm0,%xmm2,%xmm2
        vmovsd  %xmm2,OFF_L+0(%rsp)
        vmovsd  OFF_L+32(%rsp),%xmm2
        vmaxsd  %xmm1,%xmm2,%xmm2
        vmovsd  %xmm2,OFF_L+32(%rsp)
        vmovsd  OFF_R+0(%rsp),%xmm2
        vmaxsd  %xmm0,%xmm2,%xmm2
        vmovsd  %xmm2,OFF_R+0(%rsp)
        vmovsd  OFF_R+32(%rsp),%xmm2
        vmaxsd  %xmm1,%xmm2,%xmm2
        vmovsd  %xmm2,OFF_R+32(%rsp)

        testq   %rbx,%rbx
        js      .Lnext                          /* c = -1: no face yet */

/* ---------------- step 3 : Riemann flux of face f = c -------------- */
        vmovsd  OFF_PR+0(%rsp),%xmm0
        vminsd  OFF_L+0(%rsp),%xmm0,%xmm0
        vminsd  OFF_PR+32(%rsp),%xmm0,%xmm0
        vminsd  OFF_L+32(%rsp),%xmm0,%xmm0
        vucomisd OFF_TINY(%rsp),%xmm0
        jb      .Lzero

        BUILD   OFF_PR, OFF_UL, OFF_FL
        BUILD   OFF_L,  OFF_UR, OFF_FR

        /* sound speeds and signal speeds */
        vmovsd  OFF_PR+40(%rsp),%xmm0
        vmulsd  OFF_PR+32(%rsp),%xmm0,%xmm0
        vdivsd  OFF_PR+0(%rsp),%xmm0,%xmm0
        vsqrtsd %xmm0,%xmm0,%xmm0               /* cL */
        vmovsd  OFF_L+40(%rsp),%xmm1
        vmulsd  OFF_L+32(%rsp),%xmm1,%xmm1
        vdivsd  OFF_L+0(%rsp),%xmm1,%xmm1
        vsqrtsd %xmm1,%xmm1,%xmm1               /* cR */
        vmovsd  OFF_PR+8(%rsp),%xmm2            /* uL */
        vmovsd  OFF_L+8(%rsp),%xmm3             /* uR */
        vsubsd  %xmm0,%xmm2,%xmm4
        vsubsd  %xmm1,%xmm3,%xmm5
        vminsd  %xmm5,%xmm4,%xmm4
        vmovsd  %xmm4,OFF_SL(%rsp)
        vaddsd  %xmm0,%xmm2,%xmm4
        vaddsd  %xmm1,%xmm3,%xmm5
        vmaxsd  %xmm5,%xmm4,%xmm4
        vmovsd  %xmm4,OFF_SR(%rsp)

        cmpq    $0,OFF_HYB(%rsp)
        je      .Lstd
        movq    (%r14,%rbx,8),%rax              /* shock of cell f   */
        orq     -8(%r14,%rbx,8),%rax            /* shock of cell f-1 */
        testq   %rax,%rax
        je      .Lstd

/* ---- HLL branch (hybrid & shocked) ---- */
        vxorpd  %xmm6,%xmm6,%xmm6
        vmovsd  OFF_SL(%rsp),%xmm0
        vucomisd %xmm6,%xmm0
        ja      .LuseFL                         /* SL > 0 */
        vmovsd  OFF_SR(%rsp),%xmm1
        vucomisd %xmm6,%xmm1
        jb      .LuseFR                         /* SR < 0 */
        vmovsd  OFF_SR(%rsp),%xmm14
        vmovsd  OFF_SL(%rsp),%xmm15
        vsubsd  %xmm15,%xmm14,%xmm13            /* SR - SL */
        vmulsd  %xmm15,%xmm14,%xmm12            /* SR * SL */
        .irp i,0,1,2,3,4
        vmovsd  OFF_FL+8*\i(%rsp),%xmm0
        vmulsd  %xmm14,%xmm0,%xmm0
        vmovsd  OFF_FR+8*\i(%rsp),%xmm1
        vmulsd  %xmm15,%xmm1,%xmm1
        vsubsd  %xmm1,%xmm0,%xmm0
        vmovsd  OFF_UR+8*\i(%rsp),%xmm2
        vsubsd  OFF_UL+8*\i(%rsp),%xmm2,%xmm2
        vmulsd  %xmm12,%xmm2,%xmm2
        vaddsd  %xmm2,%xmm0,%xmm0
        vdivsd  %xmm13,%xmm0,%xmm0
        vmovsd  %xmm0,OFF_F+8*\i(%rsp)
        .endr
        jmp     .Lvisc

/* ---- HLLC branch ---- */
.Lstd:
        vxorpd  %xmm6,%xmm6,%xmm6
        vmovsd  OFF_SL(%rsp),%xmm0
        vucomisd %xmm6,%xmm0
        jae     .LuseFL                         /* SL >= 0 */
        vmovsd  OFF_SR(%rsp),%xmm1
        vucomisd %xmm6,%xmm1
        jb      .LuseFR                         /* SR < 0 */

        vmovsd  OFF_SL(%rsp),%xmm0
        vsubsd  OFF_PR+8(%rsp),%xmm0,%xmm0
        vmulsd  OFF_PR+0(%rsp),%xmm0,%xmm0      /* lm */
        vmovsd  OFF_SR(%rsp),%xmm1
        vsubsd  OFF_L+8(%rsp),%xmm1,%xmm1
        vmulsd  OFF_L+0(%rsp),%xmm1,%xmm1       /* rm */
        vmulsd  OFF_L+8(%rsp),%xmm1,%xmm2       /* rm*uR */
        vmulsd  OFF_PR+8(%rsp),%xmm0,%xmm3      /* lm*uL */
        vsubsd  %xmm3,%xmm2,%xmm2
        vaddsd  OFF_PR+32(%rsp),%xmm2,%xmm2
        vsubsd  OFF_L+32(%rsp),%xmm2,%xmm2
        vsubsd  %xmm0,%xmm1,%xmm3               /* rm - lm */
        vdivsd  %xmm3,%xmm2,%xmm2               /* qs */
        vmovsd  %xmm2,OFF_QS(%rsp)
        vsubsd  OFF_PR+8(%rsp),%xmm2,%xmm4
        vmulsd  %xmm0,%xmm4,%xmm4
        vaddsd  OFF_PR+32(%rsp),%xmm4,%xmm4     /* ps */
        vmovsd  %xmm4,OFF_PS(%rsp)

        vxorpd  %xmm5,%xmm5,%xmm5
        vucomisd %xmm5,%xmm2
        jb      .Lkright
        leaq    OFF_PR(%rsp),%r9
        leaq    OFF_UL(%rsp),%r10
        leaq    OFF_FL(%rsp),%r11
        vmovsd  OFF_SL(%rsp),%xmm6
        jmp     .Lkgo
.Lkright:
        leaq    OFF_L(%rsp),%r9
        leaq    OFF_UR(%rsp),%r10
        leaq    OFF_FR(%rsp),%r11
        vmovsd  OFF_SR(%rsp),%xmm6
.Lkgo:
        vmovsd  8(%r9),%xmm7                    /* uK */
        vsubsd  %xmm7,%xmm6,%xmm8               /* nk = S - uK */
        vmovsd  OFF_QS(%rsp),%xmm9              /* qs */
        vsubsd  %xmm9,%xmm6,%xmm10              /* dk = S - qs */
        /* component 0 */
        vmovsd  0(%r9),%xmm11                   /* rhoK */
        vmulsd  %xmm8,%xmm11,%xmm12
        vdivsd  %xmm10,%xmm12,%xmm12            /* Us0 */
        vsubsd  0(%r10),%xmm12,%xmm13
        vmulsd  %xmm6,%xmm13,%xmm13
        vaddsd  0(%r11),%xmm13,%xmm13
        vmovsd  %xmm13,OFF_F+0(%rsp)
        /* component 1 */
        vmulsd  %xmm9,%xmm12,%xmm13             /* Us1 */
        vsubsd  8(%r10),%xmm13,%xmm13
        vmulsd  %xmm6,%xmm13,%xmm13
        vaddsd  8(%r11),%xmm13,%xmm13
        vmovsd  %xmm13,OFF_F+8(%rsp)
        /* component 2 */
        vmovsd  16(%r10),%xmm13
        vmulsd  %xmm8,%xmm13,%xmm14
        vdivsd  %xmm10,%xmm14,%xmm14
        vsubsd  %xmm13,%xmm14,%xmm14
        vmulsd  %xmm6,%xmm14,%xmm14
        vaddsd  16(%r11),%xmm14,%xmm14
        vmovsd  %xmm14,OFF_F+16(%rsp)
        /* component 3 */
        vmovsd  24(%r10),%xmm13
        vmulsd  %xmm8,%xmm13,%xmm14
        vdivsd  %xmm10,%xmm14,%xmm14
        vsubsd  %xmm13,%xmm14,%xmm14
        vmulsd  %xmm6,%xmm14,%xmm14
        vaddsd  24(%r11),%xmm14,%xmm14
        vmovsd  %xmm14,OFF_F+24(%rsp)
        /* component 4 */
        vmovsd  32(%r10),%xmm13                 /* UK4 */
        vmulsd  %xmm8,%xmm13,%xmm14
        vmovsd  OFF_PS(%rsp),%xmm15
        vmulsd  %xmm9,%xmm15,%xmm15             /* ps*qs */
        vaddsd  %xmm15,%xmm14,%xmm14
        vmovsd  32(%r9),%xmm15                  /* pK */
        vmulsd  %xmm7,%xmm15,%xmm15             /* pK*uK */
        vsubsd  %xmm15,%xmm14,%xmm14
        vdivsd  %xmm10,%xmm14,%xmm14            /* Us4 */
        vsubsd  %xmm13,%xmm14,%xmm14
        vmulsd  %xmm6,%xmm14,%xmm14
        vaddsd  32(%r11),%xmm14,%xmm14
        vmovsd  %xmm14,OFF_F+32(%rsp)
        jmp     .Lvisc

.LuseFL:
        COPY5   OFF_FL, OFF_F
        jmp     .Lvisc
.LuseFR:
        COPY5   OFF_FR, OFF_F
        jmp     .Lvisc
.Lzero:
        vxorpd  %ymm0,%ymm0,%ymm0
        vmovupd %ymm0,OFF_F+0(%rsp)
        vmovsd  %xmm0,OFF_F+32(%rsp)

/* ---------------- step 4 : artificial viscosity -------------------- */
.Lvisc:
        vmovsd  OFF_CVISC(%rsp),%xmm0
        vxorpd  %xmm1,%xmm1,%xmm1
        vucomisd %xmm1,%xmm0
        je      .Lstore
        vmovsd  -48(%rbp),%xmm2                 /* uA */
        vsubsd  8(%rbp),%xmm2,%xmm2             /* uA - uB */
        vmaxsd  %xmm1,%xmm2,%xmm2
        vmulsd  %xmm0,%xmm2,%xmm2               /* nu */
        vmovsd  -56(%rbp),%xmm3                 /* rhoA */
        vmovsd  -48(%rbp),%xmm4                 /* uA   */
        vmovsd  -40(%rbp),%xmm5                 /* vA   */
        vmovsd  -32(%rbp),%xmm6                 /* wA   */
        vmovsd  0(%rbp),%xmm7                   /* rhoB */
        vmovsd  8(%rbp),%xmm8                   /* uB   */
        vmovsd  16(%rbp),%xmm9                  /* vB   */
        vmovsd  24(%rbp),%xmm10                 /* wB   */
        /* mass */
        vsubsd  %xmm7,%xmm3,%xmm11
        vmulsd  %xmm2,%xmm11,%xmm11
        vaddsd  OFF_F+0(%rsp),%xmm11,%xmm11
        vmovsd  %xmm11,OFF_F+0(%rsp)
        /* x-momentum */
        vmulsd  %xmm4,%xmm3,%xmm11
        vmulsd  %xmm8,%xmm7,%xmm12
        vsubsd  %xmm12,%xmm11,%xmm11
        vmulsd  %xmm2,%xmm11,%xmm11
        vaddsd  OFF_F+8(%rsp),%xmm11,%xmm11
        vmovsd  %xmm11,OFF_F+8(%rsp)
        /* y-momentum */
        vmulsd  %xmm5,%xmm3,%xmm11
        vmulsd  %xmm9,%xmm7,%xmm12
        vsubsd  %xmm12,%xmm11,%xmm11
        vmulsd  %xmm2,%xmm11,%xmm11
        vaddsd  OFF_F+16(%rsp),%xmm11,%xmm11
        vmovsd  %xmm11,OFF_F+16(%rsp)
        /* z-momentum */
        vmulsd  %xmm6,%xmm3,%xmm11
        vmulsd  %xmm10,%xmm7,%xmm12
        vsubsd  %xmm12,%xmm11,%xmm11
        vmulsd  %xmm2,%xmm11,%xmm11
        vaddsd  OFF_F+24(%rsp),%xmm11,%xmm11
        vmovsd  %xmm11,OFF_F+24(%rsp)
        /* energy */
        vmulsd  %xmm4,%xmm4,%xmm11
        vmulsd  %xmm5,%xmm5,%xmm12
        vaddsd  %xmm12,%xmm11,%xmm11
        vmulsd  %xmm6,%xmm6,%xmm12
        vaddsd  %xmm12,%xmm11,%xmm11
        vmulsd  cHALF(%rip),%xmm3,%xmm12
        vmulsd  %xmm12,%xmm11,%xmm11
        vaddsd  -8(%rbp),%xmm11,%xmm11          /* EA */
        vmulsd  %xmm8,%xmm8,%xmm12
        vmulsd  %xmm9,%xmm9,%xmm13
        vaddsd  %xmm13,%xmm12,%xmm12
        vmulsd  %xmm10,%xmm10,%xmm13
        vaddsd  %xmm13,%xmm12,%xmm12
        vmulsd  cHALF(%rip),%xmm7,%xmm13
        vmulsd  %xmm13,%xmm12,%xmm12
        vaddsd  48(%rbp),%xmm12,%xmm12          /* EB */
        vsubsd  %xmm12,%xmm11,%xmm11
        vmulsd  %xmm2,%xmm11,%xmm11
        vaddsd  OFF_F+32(%rsp),%xmm11,%xmm11
        vmovsd  %xmm11,OFF_F+32(%rsp)

/* ---------------- store flux of face f = c ------------------------- */
.Lstore:
        movq    %rbx,%rax
        imulq   $40,%rax
        addq    %r13,%rax
        vmovupd OFF_F+0(%rsp),%ymm0
        vmovupd %ymm0,(%rax)
        vmovsd  OFF_F+32(%rsp),%xmm1
        vmovsd  %xmm1,32(%rax)

/* ---------------- shift right state and advance -------------------- */
.Lnext:
        vmovupd OFF_R+0(%rsp),%ymm0
        vmovupd OFF_R+24(%rsp),%ymm1
        vmovupd %ymm0,OFF_PR+0(%rsp)
        vmovupd %ymm1,OFF_PR+24(%rsp)
        incq    %rbx
        cmpq    %r15,%rbx
        jle     .Lloop

        vzeroupper
        addq    $FRAME,%rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux,.-ni_faceflux

        .section .note.GNU-stack,"",@progbits
