/* spark_faceflux: x86-64 (SSE2/AVX), System V ABI, GNU as / AT&T syntax
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * rdi=n  rsi=q  rdx=shock  rcx=hybrid
 * xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 * r8=flux
 *
 * q      : cell i, variable v  at  q     + 56*(i+4) + 8*v   (v=0..6)
 * shock  : cell i              at  shock + 8*(i+1)
 * flux   : face f, comp v      at  flux  + 40*f + 8*v       (v=0..4)
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/* ---- stack slots, all rbp-relative.
 * NOTE: rbp-8 .. rbp-40 hold the pushed callee-saved registers
 * (rbx, r12, r13, r14, r15), so every slot below starts at -64.
 */
#define TINY      -64
#define SMLDEN    -72
#define SMLPRE    -80
#define CVISC     -88
#define HYBRID    -96
#define NN       -104
#define QBASE    -112
#define SHKBASE  -120
#define FLXBASE  -128
#define CIDX     -136
#define CPTR     -144
#define QPTMP    -152          /* temporary q+ during reconstruction */
#define HFLAG    -160
#define FC       -168
#define FT0      -176
#define FT1      -184
#define FT2      -192
#define QSTAR    -200
#define PSTAR    -208
#define SLV      -216
#define SRV      -224

#define QPCUR    -320          /* 7 doubles */
#define QMCUR    -384          /* 7 doubles */
#define QPPRV    -448          /* 7 doubles */
#define VL       -512          /* 7 doubles */
#define VR       -576          /* 7 doubles */
#define FLV      -640          /* 5 doubles */
#define FRV      -688
#define ULV      -736
#define URV      -784
#define USL      -832
#define USR      -880
#define FOUT     -928
#define WA       -976          /* 5 doubles */
#define WB      -1024          /* 5 doubles */

        .align  16
spark_faceflux:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx                    /* rbp-8  */
        push    %r12                    /* rbp-16 */
        push    %r13                    /* rbp-24 */
        push    %r14                    /* rbp-32 */
        push    %r15                    /* rbp-40 */
        sub     $1088, %rsp             /* room down to rbp-1128 */

        vmovsd  %xmm0, TINY(%rbp)
        vmovsd  %xmm1, SMLDEN(%rbp)
        vmovsd  %xmm2, SMLPRE(%rbp)
        vmovsd  %xmm3, CVISC(%rbp)
        mov     %rcx, HYBRID(%rbp)
        mov     %rdi, NN(%rbp)
        mov     %rsi, QBASE(%rbp)
        mov     %rdx, SHKBASE(%rbp)
        mov     %r8,  FLXBASE(%rbp)

        movq    $-1, CIDX(%rbp)

/* ===================== loop over cells C = -1 .. n ===================== */
.Lcell_loop:
        mov     CIDX(%rbp), %rbx
        lea     4(%rbx), %rax
        imul    $56, %rax, %rax
        add     QBASE(%rbp), %rax
        mov     %rax, CPTR(%rbp)             /* -> cell C */

/* ---------------------- flattening coefficient ------------------------ */
        mov     %rax, %r12
        sub     $56, %r12                    /* j = C-1 */
        lea     FT0(%rbp), %r13
        mov     $3, %r15

.Lflat_loop:
        /* dp = |p_{j+1} - p_{j-1}| */
        vmovsd  88(%r12), %xmm0              /* p_{j+1} : 56+32 */
        vsubsd  -24(%r12), %xmm0, %xmm0      /* p_{j-1} : -56+32 */
        vandpd  .LCabs(%rip), %xmm0, %xmm0

        /* den = max(1e-99, |p_{j+2} - p_{j-2}|) */
        vmovsd  144(%r12), %xmm1             /* 112+32 */
        vsubsd  -80(%r12), %xmm1, %xmm1      /* -112+32 */
        vandpd  .LCabs(%rip), %xmm1, %xmm1
        vmaxsd  .LCeta(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2          /* b */

        /* Z = dp / (gamma*p) */
        vmovsd  40(%r12), %xmm3
        vmulsd  32(%r12), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3          /* Z */

        /* a = max(0, min(1, (0.85-b)*10)) */
        vmovsd  .LC085(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vmulsd  .LC10(%rip), %xmm4, %xmm4
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4

        /* cand = max(a, min(1, (0.75-Z)*2)) */
        vmovsd  .LC075(%rip), %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vmulsd  .LC2(%rip), %xmm6, %xmm6
        vminsd  .LC1(%rip), %xmm6, %xmm6
        vmaxsd  %xmm4, %xmm6, %xmm6

        /* use cand only if u_{j+1} < u_{j-1} */
        vmovsd  64(%r12), %xmm7              /* u_{j+1} : 56+8 */
        vmovsd  -48(%r12), %xmm8             /* u_{j-1} : -56+8 */
        vmovsd  .LC1(%rip), %xmm9
        vcmpltsd %xmm8, %xmm7, %xmm10
        vblendvpd %xmm10, %xmm6, %xmm9, %xmm0
        vmovsd  %xmm0, (%r13)

        add     $56, %r12
        add     $-8, %r13
        dec     %r15
        jnz     .Lflat_loop

        vmovsd  FT0(%rbp), %xmm0
        vminsd  FT1(%rbp), %xmm0, %xmm0
        vminsd  FT2(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, FC(%rbp)

/* --------------- WENO reconstruction, 7 variables --------------------- */
        mov     CPTR(%rbp), %r12
        xor     %r15, %r15

.Lrecon_loop:
        vmovsd  -112(%r12), %xmm8            /* q_{-2} */
        vmovsd  -56(%r12),  %xmm9            /* q_{-1} */
        vmovsd  (%r12),     %xmm10           /* q_0   */
        vmovsd  56(%r12),   %xmm11           /* q_{+1} */
        vmovsd  112(%r12),  %xmm12           /* q_{+2} */

        /* beta1 */
        vaddsd  %xmm9, %xmm9, %xmm0
        vsubsd  %xmm0, %xmm8, %xmm1
        vaddsd  %xmm10, %xmm1, %xmm1
        vmulsd  .LC4(%rip), %xmm9, %xmm2
        vsubsd  %xmm2, %xmm8, %xmm2
        vmulsd  .LC3(%rip), %xmm10, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  .LC1312(%rip), %xmm1, %xmm1
        vmulsd  .LC025(%rip), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm13

        /* beta2 */
        vaddsd  %xmm10, %xmm10, %xmm0
        vsubsd  %xmm0, %xmm9, %xmm1
        vaddsd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm11, %xmm9, %xmm2
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  .LC1312(%rip), %xmm1, %xmm1
        vmulsd  .LC025(%rip), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm14

        /* beta3 */
        vaddsd  %xmm11, %xmm11, %xmm0
        vsubsd  %xmm0, %xmm10, %xmm1
        vaddsd  %xmm12, %xmm1, %xmm1
        vmulsd  .LC3(%rip), %xmm10, %xmm2
        vmulsd  .LC4(%rip), %xmm11, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2
        vmulsd  %xmm1, %xmm1, %xmm1
        vmulsd  %xmm2, %xmm2, %xmm2
        vmulsd  .LC1312(%rip), %xmm1, %xmm1
        vmulsd  .LC025(%rip), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm15

        /* tau5 and r_k = 1 + tau5/(beta_k + 1e-36) */
        vsubsd  %xmm15, %xmm13, %xmm0
        vandpd  .LCabs(%rip), %xmm0, %xmm0
        vmovsd  .LCeps(%rip), %xmm1
        vmovsd  .LC1(%rip), %xmm7

        vaddsd  %xmm1, %xmm13, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm7, %xmm2, %xmm13
        vaddsd  %xmm1, %xmm14, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm7, %xmm2, %xmm14
        vaddsd  %xmm1, %xmm15, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm7, %xmm2, %xmm15

        /* ---- plus side ---- */
        vmulsd  .LC01(%rip), %xmm13, %xmm0
        vmulsd  .LC06(%rip), %xmm14, %xmm1
        vmulsd  .LC03(%rip), %xmm15, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm1, %xmm1
        vdivsd  %xmm3, %xmm2, %xmm2

        vmulsd  .LC1_3(%rip),  %xmm8,  %xmm4
        vmulsd  .LC7_6(%rip),  %xmm9,  %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vmulsd  .LC11_6(%rip), %xmm10, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4          /* P1 */

        vmulsd  .LC5_6(%rip), %xmm10, %xmm5
        vmulsd  .LC1_6(%rip), %xmm9,  %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  .LC1_3(%rip), %xmm11, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5          /* P2 */

        vmulsd  .LC1_3(%rip), %xmm10, %xmm6
        vmulsd  .LC5_6(%rip), %xmm11, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .LC1_6(%rip), %xmm12, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6          /* P3 */

        vmulsd  %xmm4, %xmm0, %xmm4
        vmulsd  %xmm5, %xmm1, %xmm5
        vmulsd  %xmm6, %xmm2, %xmm6
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4

        vsubsd  %xmm10, %xmm4, %xmm4
        vmulsd  FC(%rbp), %xmm4, %xmm4
        vaddsd  %xmm10, %xmm4, %xmm4
        vmovsd  %xmm4, QPTMP(%rbp)

        /* ---- minus side ---- */
        vmulsd  .LC03(%rip), %xmm13, %xmm0
        vmulsd  .LC06(%rip), %xmm14, %xmm1
        vmulsd  .LC01(%rip), %xmm15, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm1, %xmm1
        vdivsd  %xmm3, %xmm2, %xmm2

        vmulsd  .LC5_6(%rip), %xmm9,  %xmm4
        vmulsd  .LC1_6(%rip), %xmm8,  %xmm6
        vsubsd  %xmm6, %xmm4, %xmm4
        vmulsd  .LC1_3(%rip), %xmm10, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4          /* M1 */

        vmulsd  .LC1_3(%rip), %xmm9,  %xmm5
        vmulsd  .LC5_6(%rip), %xmm10, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        vmulsd  .LC1_6(%rip), %xmm11, %xmm7
        vsubsd  %xmm7, %xmm5, %xmm5          /* M2 */

        vmulsd  .LC11_6(%rip), %xmm10, %xmm6
        vmulsd  .LC7_6(%rip),  %xmm11, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vmulsd  .LC1_3(%rip),  %xmm12, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6          /* M3 */

        vmulsd  %xmm4, %xmm0, %xmm4
        vmulsd  %xmm5, %xmm1, %xmm5
        vmulsd  %xmm6, %xmm2, %xmm6
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4

        vsubsd  %xmm10, %xmm4, %xmm4
        vmulsd  FC(%rbp), %xmm4, %xmm4
        vaddsd  %xmm10, %xmm4, %xmm5         /* q- */

        vmovsd  QPTMP(%rbp), %xmm4           /* q+ */

        /* monotonicity check */
        vsubsd  %xmm10, %xmm4, %xmm0
        vsubsd  %xmm5,  %xmm10, %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vcmpnlesd %xmm1, %xmm0, %xmm2        /* product > 0 ? */
        vblendvpd %xmm2, %xmm4, %xmm10, %xmm4
        vblendvpd %xmm2, %xmm5, %xmm10, %xmm5

        lea     QPCUR(%rbp), %rax
        vmovsd  %xmm4, (%rax,%r15,8)
        lea     QMCUR(%rbp), %rax
        vmovsd  %xmm5, (%rax,%r15,8)

        add     $8, %r12
        inc     %r15
        cmp     $7, %r15
        jl      .Lrecon_loop

/* -------------------- face flux (only for C >= 0) -------------------- */
        mov     CIDX(%rbp), %rbx
        test    %rbx, %rbx
        js      .Lno_face

        /* VL = Q+ of cell C-1, VR = Q- of cell C */
        xor     %rax, %rax
.Lcopy_lr:
        lea     QPPRV(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm0
        lea     VL(%rbp), %rcx
        vmovsd  %xmm0, (%rcx,%rax,8)
        lea     QMCUR(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm0
        lea     VR(%rbp), %rcx
        vmovsd  %xmm0, (%rcx,%rax,8)
        inc     %rax
        cmp     $7, %rax
        jl      .Lcopy_lr

        /* floors */
        vmovsd  SMLDEN(%rbp), %xmm0
        vmovsd  SMLPRE(%rbp), %xmm1
        vmovsd  VL+0(%rbp), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, VL+0(%rbp)
        vmovsd  VR+0(%rbp), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, VR+0(%rbp)
        vmovsd  VL+32(%rbp), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, VL+32(%rbp)
        vmovsd  VR+32(%rbp), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, VR+32(%rbp)

        /* H flag from shock[C-1], shock[C]  (shock + 8*(i+1)) */
        mov     SHKBASE(%rbp), %rax
        mov     (%rax,%rbx,8), %r9
        or      8(%rax,%rbx,8), %r9
        xor     %ecx, %ecx
        test    %r9, %r9
        jz      1f
        mov     $1, %ecx
1:      mov     %rcx, HFLAG(%rbp)

        /* zero-flux degeneracy test on both sides */
        vmovsd  TINY(%rbp), %xmm3
        vxorpd  %xmm7, %xmm7, %xmm7
        xor     %r9d, %r9d

        vmovsd  VL+0(%rbp), %xmm0
        vcmpltsd %xmm3, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm7, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        and     $1, %eax
        or      %eax, %r9d

        vmovsd  VL+32(%rbp), %xmm0
        vcmpltsd %xmm3, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm7, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        and     $1, %eax
        or      %eax, %r9d

        vmovsd  VR+0(%rbp), %xmm0
        vcmpltsd %xmm3, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm7, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        and     $1, %eax
        or      %eax, %r9d

        vmovsd  VR+32(%rbp), %xmm0
        vcmpltsd %xmm3, %xmm0, %xmm1
        vcmpltsd %xmm0, %xmm7, %xmm2
        vandpd  %xmm2, %xmm1, %xmm1
        vmovmskpd %xmm1, %eax
        and     $1, %eax
        or      %eax, %r9d

        test    %r9d, %r9d
        jz      .Lriemann

        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, FOUT+0(%rbp)
        vmovsd  %xmm0, FOUT+8(%rbp)
        vmovsd  %xmm0, FOUT+16(%rbp)
        vmovsd  %xmm0, FOUT+24(%rbp)
        vmovsd  %xmm0, FOUT+32(%rbp)
        jmp     .Lvisc

.Lriemann:
        /* sound speeds */
        vmovsd  VL+40(%rbp), %xmm0
        vmulsd  VL+32(%rbp), %xmm0, %xmm0
        vdivsd  VL+0(%rbp), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0          /* cL */
        vmovsd  VR+40(%rbp), %xmm1
        vmulsd  VR+32(%rbp), %xmm1, %xmm1
        vdivsd  VR+0(%rbp), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1          /* cR */

        vmovsd  VL+8(%rbp), %xmm2
        vmovsd  VR+8(%rbp), %xmm3
        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, SLV(%rbp)
        vaddsd  %xmm0, %xmm2, %xmm4
        vaddsd  %xmm1, %xmm3, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, SRV(%rbp)

        /* U and F for each side */
        lea     VL(%rbp), %r12
        lea     ULV(%rbp), %r13
        lea     FLV(%rbp), %r14
        xor     %r15d, %r15d
.Lstate:
        vmovsd  0(%r12),  %xmm0
        vmovsd  8(%r12),  %xmm1
        vmovsd  16(%r12), %xmm2
        vmovsd  24(%r12), %xmm3
        vmovsd  32(%r12), %xmm4
        vmovsd  48(%r12), %xmm5
        vmulsd  %xmm1, %xmm1, %xmm6
        vmulsd  %xmm2, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vmulsd  .LChalf(%rip), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6          /* E */

        vmovsd  %xmm0, 0(%r13)
        vmulsd  %xmm1, %xmm0, %xmm7          /* rho u */
        vmovsd  %xmm7, 8(%r13)
        vmulsd  %xmm2, %xmm0, %xmm8
        vmovsd  %xmm8, 16(%r13)
        vmulsd  %xmm3, %xmm0, %xmm9
        vmovsd  %xmm9, 24(%r13)
        vmovsd  %xmm6, 32(%r13)

        vmovsd  %xmm7, 0(%r14)
        vmulsd  %xmm1, %xmm7, %xmm10
        vaddsd  %xmm4, %xmm10, %xmm10
        vmovsd  %xmm10, 8(%r14)
        vmulsd  %xmm2, %xmm7, %xmm10
        vmovsd  %xmm10, 16(%r14)
        vmulsd  %xmm3, %xmm7, %xmm10
        vmovsd  %xmm10, 24(%r14)
        vaddsd  %xmm4, %xmm6, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmovsd  %xmm10, 32(%r14)

        test    %r15d, %r15d
        jnz     .Lstate_done
        mov     $1, %r15d
        lea     VR(%rbp), %r12
        lea     URV(%rbp), %r13
        lea     FRV(%rbp), %r14
        jmp     .Lstate
.Lstate_done:

        /* q* and p* */
        vmovsd  SLV(%rbp), %xmm0
        vmovsd  SRV(%rbp), %xmm1
        vmovsd  VL+8(%rbp), %xmm2
        vmovsd  VR+8(%rbp), %xmm3
        vsubsd  %xmm2, %xmm0, %xmm4          /* NL */
        vsubsd  %xmm3, %xmm1, %xmm5          /* NR */
        vmulsd  VL+0(%rbp), %xmm4, %xmm9     /* rhoL NL */
        vmulsd  VR+0(%rbp), %xmm5, %xmm8     /* rhoR NR */
        vmulsd  %xmm3, %xmm8, %xmm10
        vmulsd  %xmm2, %xmm9, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  VL+32(%rbp), %xmm10, %xmm10
        vsubsd  VR+32(%rbp), %xmm10, %xmm10
        vsubsd  %xmm9, %xmm8, %xmm12
        vdivsd  %xmm12, %xmm10, %xmm10
        vmovsd  %xmm10, QSTAR(%rbp)

        vsubsd  %xmm2, %xmm10, %xmm13
        vmulsd  %xmm9, %xmm13, %xmm13
        vaddsd  VL+32(%rbp), %xmm13, %xmm13
        vmovsd  %xmm13, PSTAR(%rbp)

        /* U* for both sides */
        lea     VL(%rbp), %r12
        lea     ULV(%rbp), %r13
        lea     USL(%rbp), %r14
        vmovsd  SLV(%rbp), %xmm15
        xor     %r8d, %r8d
.Lustar:
        vmovsd  0(%r12),  %xmm0
        vmovsd  8(%r12),  %xmm1
        vmovsd  16(%r12), %xmm2
        vmovsd  24(%r12), %xmm3
        vmovsd  32(%r12), %xmm4
        vmovsd  32(%r13), %xmm6              /* E */
        vmovsd  QSTAR(%rbp), %xmm10
        vmovsd  PSTAR(%rbp), %xmm13
        vsubsd  %xmm1,  %xmm15, %xmm5        /* N = S - u */
        vsubsd  %xmm10, %xmm15, %xmm7        /* D = S - q* */
        vmulsd  %xmm5, %xmm0, %xmm8
        vdivsd  %xmm7, %xmm8, %xmm8          /* rho N / D */
        vmovsd  %xmm8, 0(%r14)
        vmulsd  %xmm10, %xmm8, %xmm9
        vmovsd  %xmm9, 8(%r14)
        vmulsd  %xmm2, %xmm8, %xmm9
        vmovsd  %xmm9, 16(%r14)
        vmulsd  %xmm3, %xmm8, %xmm9
        vmovsd  %xmm9, 24(%r14)
        vmulsd  %xmm5, %xmm6, %xmm9          /* E N */
        vmulsd  %xmm10, %xmm13, %xmm11       /* p* q* */
        vaddsd  %xmm11, %xmm9, %xmm9
        vmulsd  %xmm1, %xmm4, %xmm11         /* p u */
        vsubsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm7, %xmm9, %xmm9
        vmovsd  %xmm9, 32(%r14)

        test    %r8d, %r8d
        jnz     .Lustar_done
        mov     $1, %r8d
        lea     VR(%rbp), %r12
        lea     URV(%rbp), %r13
        lea     USR(%rbp), %r14
        vmovsd  SRV(%rbp), %xmm15
        jmp     .Lustar
.Lustar_done:

        /* flux selection */
        mov     HYBRID(%rbp), %rax
        test    %rax, %rax
        jz      .Lhllc
        mov     HFLAG(%rbp), %rax
        test    %rax, %rax
        jz      .Lhllc

        /* --- HLL branch --- */
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  SLV(%rbp), %xmm0
        vcomisd %xmm1, %xmm0
        ja      .Luse_FL
        vmovsd  SRV(%rbp), %xmm2
        vcomisd %xmm1, %xmm2
        jb      .Luse_FR

        vmovsd  SLV(%rbp), %xmm0
        vmovsd  SRV(%rbp), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm2
        vmulsd  %xmm1, %xmm0, %xmm3
        xor     %rax, %rax
.Lhll_loop:
        lea     FLV(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        lea     FRV(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        lea     URV(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm6
        lea     ULV(%rbp), %rcx
        vsubsd  (%rcx,%rax,8), %xmm6, %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vdivsd  %xmm2, %xmm4, %xmm4
        lea     FOUT(%rbp), %rcx
        vmovsd  %xmm4, (%rcx,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lhll_loop
        jmp     .Lvisc

        /* --- HLLC branch --- */
.Lhllc:
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  SLV(%rbp), %xmm0
        vcomisd %xmm1, %xmm0
        jae     .Luse_FL
        vmovsd  QSTAR(%rbp), %xmm2
        vcomisd %xmm1, %xmm2
        jae     .Lstar_L
        vmovsd  SRV(%rbp), %xmm3
        vcomisd %xmm1, %xmm3
        jae     .Lstar_R
        jmp     .Luse_FR

.Lstar_L:
        vmovsd  SLV(%rbp), %xmm0
        xor     %rax, %rax
.Lsl_loop:
        lea     USL(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm1
        lea     ULV(%rbp), %rcx
        vsubsd  (%rcx,%rax,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        lea     FLV(%rbp), %rcx
        vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
        lea     FOUT(%rbp), %rcx
        vmovsd  %xmm1, (%rcx,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lsl_loop
        jmp     .Lvisc

.Lstar_R:
        vmovsd  SRV(%rbp), %xmm0
        xor     %rax, %rax
.Lsr_loop:
        lea     USR(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm1
        lea     URV(%rbp), %rcx
        vsubsd  (%rcx,%rax,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        lea     FRV(%rbp), %rcx
        vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
        lea     FOUT(%rbp), %rcx
        vmovsd  %xmm1, (%rcx,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lsr_loop
        jmp     .Lvisc

.Luse_FL:
        xor     %rax, %rax
.Lfl_loop:
        lea     FLV(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm0
        lea     FOUT(%rbp), %rcx
        vmovsd  %xmm0, (%rcx,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lfl_loop
        jmp     .Lvisc

.Luse_FR:
        xor     %rax, %rax
.Lfr_loop:
        lea     FRV(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm0
        lea     FOUT(%rbp), %rcx
        vmovsd  %xmm0, (%rcx,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lfr_loop

/* ------------- artificial viscosity on raw cells C-1, C -------------- */
.Lvisc:
        mov     CIDX(%rbp), %rbx
        mov     CPTR(%rbp), %r12             /* cell C = B */
        lea     -56(%r12), %r13              /* cell C-1 = A */

        vmovsd  8(%r13), %xmm0
        vsubsd  8(%r12), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  CVISC(%rbp), %xmm0, %xmm15   /* nu */

        /* W_A */
        vmovsd  0(%r13),  %xmm0
        vmovsd  8(%r13),  %xmm1
        vmovsd  16(%r13), %xmm2
        vmovsd  24(%r13), %xmm3
        vmovsd  48(%r13), %xmm4
        vmulsd  %xmm1, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vmulsd  .LChalf(%rip), %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm0, WA+0(%rbp)
        vmulsd  %xmm1, %xmm0, %xmm6
        vmovsd  %xmm6, WA+8(%rbp)
        vmulsd  %xmm2, %xmm0, %xmm6
        vmovsd  %xmm6, WA+16(%rbp)
        vmulsd  %xmm3, %xmm0, %xmm6
        vmovsd  %xmm6, WA+24(%rbp)
        vmovsd  %xmm5, WA+32(%rbp)

        /* W_B */
        vmovsd  0(%r12),  %xmm0
        vmovsd  8(%r12),  %xmm1
        vmovsd  16(%r12), %xmm2
        vmovsd  24(%r12), %xmm3
        vmovsd  48(%r12), %xmm4
        vmulsd  %xmm1, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vmulsd  .LChalf(%rip), %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm0, WB+0(%rbp)
        vmulsd  %xmm1, %xmm0, %xmm6
        vmovsd  %xmm6, WB+8(%rbp)
        vmulsd  %xmm2, %xmm0, %xmm6
        vmovsd  %xmm6, WB+16(%rbp)
        vmulsd  %xmm3, %xmm0, %xmm6
        vmovsd  %xmm6, WB+24(%rbp)
        vmovsd  %xmm5, WB+32(%rbp)

        mov     FLXBASE(%rbp), %r14
        imul    $40, %rbx, %rax
        add     %rax, %r14

        xor     %rax, %rax
.Lvisc_loop:
        lea     WA(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm0
        lea     WB(%rbp), %rcx
        vsubsd  (%rcx,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        lea     FOUT(%rbp), %rcx
        vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jl      .Lvisc_loop

.Lno_face:
        /* shift Q+ : prev <- cur */
        xor     %rax, %rax
.Lshift_loop:
        lea     QPCUR(%rbp), %rcx
        vmovsd  (%rcx,%rax,8), %xmm0
        lea     QPPRV(%rbp), %rcx
        vmovsd  %xmm0, (%rcx,%rax,8)
        inc     %rax
        cmp     $7, %rax
        jl      .Lshift_loop

        mov     CIDX(%rbp), %rbx
        inc     %rbx
        mov     %rbx, CIDX(%rbp)
        cmp     NN(%rbp), %rbx
        jle     .Lcell_loop

        add     $1088, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

/* ---------------------------- constants ----------------------------- */
        .section .rodata
        .align  16
.LCabs:    .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff
        .align  8
.LCeta:    .double 1e-99
.LCeps:    .double 1e-36
.LC1:      .double 1.0
.LC2:      .double 2.0
.LC3:      .double 3.0
.LC4:      .double 4.0
.LC10:     .double 10.0
.LChalf:   .double 0.5
.LC025:    .double 0.25
.LC085:    .double 0.85
.LC075:    .double 0.75
.LC01:     .double 0.1
.LC03:     .double 0.3
.LC06:     .double 0.6
.LC1312:   .double 1.0833333333333333
.LC1_3:    .double 0.3333333333333333
.LC1_6:    .double 0.16666666666666666
.LC5_6:    .double 0.8333333333333334
.LC7_6:    .double 1.1666666666666667
.LC11_6:   .double 1.8333333333333333

        .section .note.GNU-stack,"",@progbits
