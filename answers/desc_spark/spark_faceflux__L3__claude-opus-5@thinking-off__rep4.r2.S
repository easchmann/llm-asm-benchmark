/* spark_faceflux: WENO-Z reconstruction + HLLC/HLLE Riemann solver + viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * 16(%rbp)=flux
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---------------- frame layout (offsets from %rbp, all negative) -------- */
#define oN        -8
#define oQ       -16
#define oSHOCK   -24
#define oHYBRID  -32
#define oFLUX    -40
#define oTINY    -48
#define oSMALLD  -56
#define oSMALLP  -64
#define oCVISC   -72
#define oFLATC   -80
#define oRET     -88            /* return label for reconstruct helper */
#define oFPTR    -96
#define oSPTR   -104
#define oSL     -112
#define oSR     -120
#define oQS     -128
#define oPS     -136
#define oT0     -144
#define oT1     -152
#define oT2     -160
#define oT3     -168
#define oSAV    -176

#define oLST    -256            /* left  state (7 doubles) */
#define oRST    -320            /* right state (7 doubles) */
#define oRFV    -384            /* reconstruction: right-face values (7) */
#define oLFV    -448            /* reconstruction: left-face values  (7) */
#define oULV    -512            /* UL (5) */
#define oURV    -576            /* UR (5) */
#define oFLV    -640            /* FL (5) */
#define oFRV    -704            /* FR (5) */
#define oUSV    -768            /* U* (5) */
#define oCA     -832            /* cons vector of cell f-1 (5) */
#define oCB     -896            /* cons vector of cell f   (5) */

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1152, %rsp
    andq    $-16, %rsp

    movq    %rdi, oN(%rbp)
    movq    %rsi, oQ(%rbp)
    movq    %rdx, oSHOCK(%rbp)
    movq    %rcx, oHYBRID(%rbp)
    movq    16(%rbp), %rax
    movq    %rax, oFLUX(%rbp)
    movsd   %xmm0, oTINY(%rbp)
    movsd   %xmm1, oSMALLD(%rbp)
    movsd   %xmm2, oSMALLP(%rbp)
    movsd   %xmm3, oCVISC(%rbp)

/* =====================================================================
 * main loop over faces f = 0 .. n   (%r12 = f)
 * ===================================================================== */
    xorq    %r12, %r12

.Lface_loop:
    /* ---- reconstruct cell f-1 -> right-face values go to LST ---- */
    leaq    -1(%r12), %r13
    leaq    .Lrb1(%rip), %rax
    movq    %rax, oRET(%rbp)
    jmp     .Lreconstruct_cell
.Lrb1:
    movsd   oRFV+0(%rbp),  %xmm0
    movsd   %xmm0, oLST+0(%rbp)
    movsd   oRFV+8(%rbp),  %xmm0
    movsd   %xmm0, oLST+8(%rbp)
    movsd   oRFV+16(%rbp), %xmm0
    movsd   %xmm0, oLST+16(%rbp)
    movsd   oRFV+24(%rbp), %xmm0
    movsd   %xmm0, oLST+24(%rbp)
    movsd   oRFV+32(%rbp), %xmm0
    movsd   %xmm0, oLST+32(%rbp)
    movsd   oRFV+40(%rbp), %xmm0
    movsd   %xmm0, oLST+40(%rbp)
    movsd   oRFV+48(%rbp), %xmm0
    movsd   %xmm0, oLST+48(%rbp)

    /* ---- reconstruct cell f -> left-face values go to RST ---- */
    movq    %r12, %r13
    leaq    .Lrb2(%rip), %rax
    movq    %rax, oRET(%rbp)
    jmp     .Lreconstruct_cell
.Lrb2:
    movsd   oLFV+0(%rbp),  %xmm0
    movsd   %xmm0, oRST+0(%rbp)
    movsd   oLFV+8(%rbp),  %xmm0
    movsd   %xmm0, oRST+8(%rbp)
    movsd   oLFV+16(%rbp), %xmm0
    movsd   %xmm0, oRST+16(%rbp)
    movsd   oLFV+24(%rbp), %xmm0
    movsd   %xmm0, oRST+24(%rbp)
    movsd   oLFV+32(%rbp), %xmm0
    movsd   %xmm0, oRST+32(%rbp)
    movsd   oLFV+40(%rbp), %xmm0
    movsd   %xmm0, oRST+40(%rbp)
    movsd   oLFV+48(%rbp), %xmm0
    movsd   %xmm0, oRST+48(%rbp)

    /* ---------------- step 3: Riemann solver ---------------- */
    movq    oFLUX(%rbp), %r14
    leaq    (%r12,%r12,4), %rax           /* 5*f */
    leaq    (%r14,%rax,8), %r14           /* &flux[5*f] */

    /* tiny test */
    movsd   oTINY(%rbp), %xmm7
    xorpd   %xmm6, %xmm6

    movsd   oLST+0(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     .Lchk2
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk2:
    movsd   oLST+32(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     .Lchk3
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk3:
    movsd   oRST+0(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     .Lchk4
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk4:
    movsd   oRST+32(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jbe     .Lchk_ok
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk_ok:

    /* ---- left side: cL, EL, UL, FL ---- */
    movsd   oLST+40(%rbp), %xmm0
    mulsd   oLST+32(%rbp), %xmm0
    divsd   oLST+0(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, %xmm8                  /* cL */

    movsd   oLST+8(%rbp), %xmm1           /* u */
    movsd   oLST+16(%rbp), %xmm2          /* v */
    movsd   oLST+24(%rbp), %xmm3          /* w */
    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4                  /* u2+v2+w2 */
    mulsd   oLST+0(%rbp), %xmm4
    movsd   .LChalf(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   oLST+48(%rbp), %xmm4          /* EL */

    movsd   oLST+0(%rbp), %xmm5           /* rho */
    movsd   %xmm5, oULV+0(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6                  /* rho*u */
    movsd   %xmm6, oULV+8(%rbp)
    movsd   %xmm6, oFLV+0(%rbp)
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, oULV+16(%rbp)
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, oULV+24(%rbp)
    movsd   %xmm4, oULV+32(%rbp)

    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   oLST+32(%rbp), %xmm7
    movsd   %xmm7, oFLV+8(%rbp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, oFLV+16(%rbp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, oFLV+24(%rbp)
    movapd  %xmm4, %xmm7
    addsd   oLST+32(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, oFLV+32(%rbp)

    /* ---- right side: cR, ER, UR, FR ---- */
    movsd   oRST+40(%rbp), %xmm0
    mulsd   oRST+32(%rbp), %xmm0
    divsd   oRST+0(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, %xmm9                  /* cR */

    movsd   oRST+8(%rbp), %xmm1
    movsd   oRST+16(%rbp), %xmm2
    movsd   oRST+24(%rbp), %xmm3
    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   oRST+0(%rbp), %xmm4
    movsd   .LChalf(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   oRST+48(%rbp), %xmm4          /* ER */

    movsd   oRST+0(%rbp), %xmm5
    movsd   %xmm5, oURV+0(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, oURV+8(%rbp)
    movsd   %xmm6, oFRV+0(%rbp)
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, oURV+16(%rbp)
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, oURV+24(%rbp)
    movsd   %xmm4, oURV+32(%rbp)

    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   oRST+32(%rbp), %xmm7
    movsd   %xmm7, oFRV+8(%rbp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, oFRV+16(%rbp)
    movapd  %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, oFRV+24(%rbp)
    movapd  %xmm4, %xmm7
    addsd   oRST+32(%rbp), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, oFRV+32(%rbp)

    /* ---- Davis wave speeds ---- */
    movsd   oLST+8(%rbp), %xmm0
    subsd   %xmm8, %xmm0
    movsd   oRST+8(%rbp), %xmm1
    subsd   %xmm9, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, oSL(%rbp)

    movsd   oLST+8(%rbp), %xmm0
    addsd   %xmm8, %xmm0
    movsd   oRST+8(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, oSR(%rbp)

    /* ---- select HLLE (hybrid & shock) or HLLC ---- */
    cmpq    $0, oHYBRID(%rbp)
    je      .Lhllc
    movq    oSHOCK(%rbp), %rax
    cmpq    $0, (%rax,%r12,8)             /* shock[(f-1)+1] */
    jne     .Lhlle
    cmpq    $0, 8(%rax,%r12,8)            /* shock[f+1] */
    jne     .Lhlle

/* ------------------------- HLLC ------------------------- */
.Lhllc:
    xorpd   %xmm6, %xmm6
    movsd   oSL(%rbp), %xmm0
    comisd  %xmm6, %xmm0                  /* SL >= 0 */
    jb      .Lhllc_nl
    leaq    oFLV(%rbp), %rsi
    jmp     .Lstore5
.Lhllc_nl:
    movsd   oSR(%rbp), %xmm0
    subsd   oRST+8(%rbp), %xmm0           /* SR-uR */
    movsd   oSL(%rbp), %xmm1
    subsd   oLST+8(%rbp), %xmm1           /* SL-uL */

    movsd   oRST+0(%rbp), %xmm2
    mulsd   %xmm0, %xmm2                  /* rhoR(SR-uR) */
    movsd   oLST+0(%rbp), %xmm3
    mulsd   %xmm1, %xmm3                  /* rhoL(SL-uL) */

    movapd  %xmm2, %xmm4
    mulsd   oRST+8(%rbp), %xmm4
    movapd  %xmm3, %xmm5
    mulsd   oLST+8(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    addsd   oLST+32(%rbp), %xmm4
    subsd   oRST+32(%rbp), %xmm4

    movapd  %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    divsd   %xmm5, %xmm4
    movsd   %xmm4, oQS(%rbp)              /* qs */

    movapd  %xmm4, %xmm6
    subsd   oLST+8(%rbp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   oLST+32(%rbp), %xmm6
    movsd   %xmm6, oPS(%rbp)              /* ps */

    xorpd   %xmm7, %xmm7
    movsd   oQS(%rbp), %xmm0
    comisd  %xmm7, %xmm0                  /* qs >= 0 */
    jb      .Lhllc_rs

    leaq    oLST(%rbp), %rax
    movq    %rax, oSPTR(%rbp)
    leaq    oULV(%rbp), %rbx
    leaq    oFLV(%rbp), %rax
    movq    %rax, oFPTR(%rbp)
    movsd   oSL(%rbp), %xmm10
    jmp     .Lhllc_star

.Lhllc_rs:
    xorpd   %xmm7, %xmm7
    movsd   oSR(%rbp), %xmm0
    comisd  %xmm7, %xmm0                  /* SR >= 0 */
    jb      .Lhllc_pr
    leaq    oRST(%rbp), %rax
    movq    %rax, oSPTR(%rbp)
    leaq    oURV(%rbp), %rbx
    leaq    oFRV(%rbp), %rax
    movq    %rax, oFPTR(%rbp)
    movsd   oSR(%rbp), %xmm10
    jmp     .Lhllc_star

.Lhllc_pr:
    leaq    oFRV(%rbp), %rsi
    jmp     .Lstore5

.Lhllc_star:
    movq    oSPTR(%rbp), %r15
    /* r = (S-u)/(S-qs) */
    movapd  %xmm10, %xmm0
    subsd   8(%r15), %xmm0
    movapd  %xmm10, %xmm1
    subsd   oQS(%rbp), %xmm1              /* S-qs */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                  /* r */

    movsd   0(%r15), %xmm3
    mulsd   %xmm2, %xmm3                  /* rho*r */
    movsd   %xmm3, oUSV+0(%rbp)
    movapd  %xmm3, %xmm5
    mulsd   oQS(%rbp), %xmm5
    movsd   %xmm5, oUSV+8(%rbp)
    movapd  %xmm3, %xmm5
    mulsd   16(%r15), %xmm5
    movsd   %xmm5, oUSV+16(%rbp)
    movapd  %xmm3, %xmm5
    mulsd   24(%r15), %xmm5
    movsd   %xmm5, oUSV+24(%rbp)

    movsd   32(%rbx), %xmm5               /* E */
    mulsd   %xmm2, %xmm5
    movsd   oPS(%rbp), %xmm6
    mulsd   oQS(%rbp), %xmm6
    movsd   32(%r15), %xmm7
    mulsd   8(%r15), %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, oUSV+32(%rbp)

    movq    oFPTR(%rbp), %rsi
    leaq    oUSV(%rbp), %rdi
    xorl    %ecx, %ecx
.Lstar_loop:
    movsd   (%rdi,%rcx,8), %xmm0
    subsd   (%rbx,%rcx,8), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   (%rsi,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lstar_loop
    jmp     .Lviscosity

/* ------------------------- HLLE ------------------------- */
.Lhlle:
    xorpd   %xmm6, %xmm6
    movsd   oSL(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    ja      .Lhlle_l                      /* SL > 0 */
    movsd   oSR(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jb      .Lhlle_r                      /* SR < 0 */

    movsd   oSR(%rbp), %xmm10
    movsd   oSL(%rbp), %xmm11
    movapd  %xmm10, %xmm12
    mulsd   %xmm11, %xmm12                /* SR*SL */
    movapd  %xmm10, %xmm13
    subsd   %xmm11, %xmm13                /* SR-SL */
    leaq    oFLV(%rbp), %rsi
    leaq    oFRV(%rbp), %rdi
    leaq    oULV(%rbp), %r8
    leaq    oURV(%rbp), %r9
    xorl    %ecx, %ecx
.Lhlle_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   (%r9,%rcx,8), %xmm2
    subsd   (%r8,%rcx,8), %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lhlle_loop
    jmp     .Lviscosity

.Lhlle_l:
    leaq    oFLV(%rbp), %rsi
    jmp     .Lstore5
.Lhlle_r:
    leaq    oFRV(%rbp), %rsi
    jmp     .Lstore5

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     .Lviscosity

.Lstore5:
    movsd   0(%rsi), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, 32(%r14)

/* ---------------- step 4: artificial viscosity ---------------- */
.Lviscosity:
    movq    oQ(%rbp), %rax
    leaq    3(%r12), %rcx                 /* 7*((f-1)+4) = 7*(f+3) */
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %rbx           /* &q[cell f-1] */
    leaq    56(%rbx), %r15                /* &q[cell f] */

    movsd   8(%rbx), %xmm0
    subsd   8(%r15), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   oCVISC(%rbp), %xmm0
    movapd  %xmm0, %xmm14                 /* nu */

    /* conserved of A */
    movsd   0(%rbx), %xmm2
    movsd   8(%rbx), %xmm3
    movsd   16(%rbx), %xmm4
    movsd   24(%rbx), %xmm5
    movsd   %xmm2, oCA+0(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, oCA+8(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, oCA+16(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, oCA+24(%rbp)
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movapd  %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .LChalf(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   48(%rbx), %xmm6
    movsd   %xmm6, oCA+32(%rbp)

    /* conserved of B */
    movsd   0(%r15), %xmm2
    movsd   8(%r15), %xmm3
    movsd   16(%r15), %xmm4
    movsd   24(%r15), %xmm5
    movsd   %xmm2, oCB+0(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, oCB+8(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, oCB+16(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, oCB+24(%rbp)
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movapd  %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .LChalf(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   48(%r15), %xmm6
    movsd   %xmm6, oCB+32(%rbp)

    leaq    oCA(%rbp), %rsi
    leaq    oCB(%rbp), %rdi
    xorl    %ecx, %ecx
.Lvisc_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    subsd   (%rdi,%rcx,8), %xmm0
    mulsd   %xmm14, %xmm0
    addsd   (%r14,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lvisc_loop

    incq    %r12
    cmpq    oN(%rbp), %r12
    jle     .Lface_loop

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* =====================================================================
 * reconstruct cell %r13  ->  oRFV[0..6], oLFV[0..6]
 * entered by jmp, returns by jmp *oRET(%rbp)
 * clobbers: rax,rcx,rsi,rdi,r8,r9,r10,r11, xmm0-xmm15
 * preserves: r12,r13,r14 (r14 is set after the reconstructions)
 * ===================================================================== */
.Lreconstruct_cell:
    /* ---- step 1: flattening coefficient ---- */
    movsd   .LCone(%rip), %xmm15          /* running min */
    movq    %r13, %r8
    decq    %r8                           /* j = c-1 */
    movl    $3, %r9d

.Lflat_loop:
    movq    oQ(%rbp), %rax
    leaq    4(%r8), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %r10           /* &q[cell j] */

    /* if u(j+1) >= u(j-1) -> value 1 */
    movsd   64(%r10), %xmm0               /* u_{j+1} */
    movsd   -48(%r10), %xmm1              /* u_{j-1} */
    comisd  %xmm1, %xmm0
    jae     .Lflat_next

    movsd   .LCabsmask(%rip), %xmm13      /* abs mask (scalar) */

    /* d = |p(j+1)-p(j-1)| */
    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   %xmm13, %xmm0
    movapd  %xmm0, %xmm2                  /* d */

    /* beta = d / max(|p(j+2)-p(j-2)|, 1e-99) */
    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   %xmm13, %xmm1
    movsd   .LCe99(%rip), %xmm4
    maxsd   %xmm4, %xmm1
    movapd  %xmm2, %xmm3
    divsd   %xmm1, %xmm3                  /* beta */

    /* z = d / (gamma_j * p_j) */
    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    movapd  %xmm2, %xmm5
    divsd   %xmm4, %xmm5                  /* z */

    /* a = clamp((0.85-beta)/0.10, 0, 1) */
    movsd   .LC085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    movsd   .LC010(%rip), %xmm7
    divsd   %xmm7, %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6
    movsd   .LCone(%rip), %xmm7
    minsd   %xmm7, %xmm6

    /* b = min((0.75-z)/0.50, 1) */
    movsd   .LC075(%rip), %xmm8
    subsd   %xmm5, %xmm8
    movsd   .LC050(%rip), %xmm9
    divsd   %xmm9, %xmm8
    minsd   %xmm7, %xmm8

    maxsd   %xmm8, %xmm6
    minsd   %xmm6, %xmm15

.Lflat_next:
    incq    %r8
    decl    %r9d
    jnz     .Lflat_loop

    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm15
    movsd   .LCone(%rip), %xmm1
    minsd   %xmm1, %xmm15
    movsd   %xmm15, oFLATC(%rbp)

    /* ---- step 2: WENO-Z reconstruction for 7 variables ---- */
    movq    oQ(%rbp), %rax
    leaq    4(%r13), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %r10           /* &q[cell c, var 0] */
    xorl    %r11d, %r11d

.Lrec_var:
    movsd   -112(%r10), %xmm0             /* s0 */
    movsd   -56(%r10),  %xmm1             /* s1 */
    movsd   0(%r10),    %xmm2             /* s2 */
    movsd   56(%r10),   %xmm3             /* s3 */
    movsd   112(%r10),  %xmm4             /* s4 */

    /* ---- b1 ---- */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC1312(%rip), %xmm7
    mulsd   %xmm7, %xmm5

    movapd  %xmm0, %xmm6
    movsd   .LC4(%rip), %xmm7
    movapd  %xmm1, %xmm8
    mulsd   %xmm7, %xmm8
    subsd   %xmm8, %xmm6
    movsd   .LC3(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .LCquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5                  /* b1 in xmm5 */

    /* ---- b2 ---- */
    movapd  %xmm1, %xmm6
    movapd  %xmm2, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .LC1312(%rip), %xmm7
    mulsd   %xmm7, %xmm6

    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   .LCquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm6                  /* b2 in xmm6 */

    /* ---- b3 ---- */
    movapd  %xmm2, %xmm9
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .LC1312(%rip), %xmm7
    mulsd   %xmm7, %xmm9

    movsd   .LC3(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   %xmm7, %xmm8
    movsd   .LC4(%rip), %xmm7
    movapd  %xmm3, %xmm10
    mulsd   %xmm7, %xmm10
    subsd   %xmm10, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   .LCquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm9                  /* b3 in xmm9 */

    /* tau = |b1-b3| */
    movapd  %xmm5, %xmm8
    subsd   %xmm9, %xmm8
    movsd   .LCabsmask(%rip), %xmm7
    andpd   %xmm7, %xmm8                  /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd   .LCe36(%rip), %xmm7
    movsd   .LCone(%rip), %xmm10

    addsd   %xmm7, %xmm5
    movapd  %xmm8, %xmm11
    divsd   %xmm5, %xmm11
    addsd   %xmm10, %xmm11                /* c1 */

    addsd   %xmm7, %xmm6
    movapd  %xmm8, %xmm12
    divsd   %xmm6, %xmm12
    addsd   %xmm10, %xmm12                /* c2 */

    addsd   %xmm7, %xmm9
    movapd  %xmm8, %xmm13
    divsd   %xmm9, %xmm13
    addsd   %xmm10, %xmm13                /* c3 */

    /* ---- right-face polynomials ---- */
    movapd  %xmm0, %xmm5
    addsd   %xmm5, %xmm5                  /* 2 s0 */
    movsd   .LC7(%rip), %xmm7
    movapd  %xmm1, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .LC11(%rip), %xmm7
    movapd  %xmm2, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LCsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, oT0(%rbp)

    xorpd   %xmm5, %xmm5
    subsd   %xmm1, %xmm5                  /* -s1 */
    movsd   .LC5(%rip), %xmm7
    movapd  %xmm2, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LCsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, oT1(%rbp)

    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5                  /* 2 s2 */
    movsd   .LC5(%rip), %xmm7
    movapd  %xmm3, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    movsd   .LCsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, oT2(%rbp)

    /* right weights 0.1c1, 0.6c2, 0.3c3 */
    movsd   .LC01(%rip), %xmm7
    movapd  %xmm11, %xmm5
    mulsd   %xmm7, %xmm5
    movsd   .LC06(%rip), %xmm7
    movapd  %xmm12, %xmm6
    mulsd   %xmm7, %xmm6
    movsd   .LC03(%rip), %xmm7
    movapd  %xmm13, %xmm9
    mulsd   %xmm7, %xmm9

    movapd  %xmm5, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm9, %xmm10                 /* sum */

    movsd   oT0(%rbp), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   oT1(%rbp), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7
    movsd   oT2(%rbp), %xmm8
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    divsd   %xmm10, %xmm7
    movsd   %xmm7, oT3(%rbp)              /* raw right value */

    /* ---- left-face polynomials ---- */
    xorpd   %xmm5, %xmm5
    subsd   %xmm0, %xmm5                  /* -s0 */
    movsd   .LC5(%rip), %xmm7
    movapd  %xmm1, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LCsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, oT0(%rbp)

    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5                  /* 2 s1 */
    movsd   .LC5(%rip), %xmm7
    movapd  %xmm2, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    movsd   .LCsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, oT1(%rbp)

    movsd   .LC11(%rip), %xmm7
    movapd  %xmm2, %xmm5
    mulsd   %xmm7, %xmm5
    movsd   .LC7(%rip), %xmm7
    movapd  %xmm3, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LCsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, oT2(%rbp)

    /* left weights 0.3c1, 0.6c2, 0.1c3 */
    movsd   .LC03(%rip), %xmm7
    movapd  %xmm11, %xmm5
    mulsd   %xmm7, %xmm5
    movsd   .LC06(%rip), %xmm7
    movapd  %xmm12, %xmm6
    mulsd   %xmm7, %xmm6
    movsd   .LC01(%rip), %xmm7
    movapd  %xmm13, %xmm9
    mulsd   %xmm7, %xmm9

    movapd  %xmm5, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm9, %xmm10

    movsd   oT0(%rbp), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   oT1(%rbp), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7
    movsd   oT2(%rbp), %xmm8
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    divsd   %xmm10, %xmm7                 /* raw left value */
    movapd  %xmm7, %xmm1                  /* left  -> xmm1 */
    movsd   oT3(%rbp), %xmm0              /* right -> xmm0 */

    /* ---- mix with cell value s2 (xmm2) ---- */
    movsd   oFLATC(%rbp), %xmm5
    movsd   .LCone(%rip), %xmm6
    subsd   %xmm5, %xmm6                  /* 1-fc */
    movapd  %xmm2, %xmm7
    mulsd   %xmm6, %xmm7                  /* (1-fc)*s2 */

    mulsd   %xmm5, %xmm0
    addsd   %xmm7, %xmm0                  /* right */
    mulsd   %xmm5, %xmm1
    addsd   %xmm7, %xmm1                  /* left  */

    /* ---- monotonicity check ---- */
    movapd  %xmm0, %xmm8
    subsd   %xmm2, %xmm8
    movapd  %xmm2, %xmm9
    subsd   %xmm1, %xmm9
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8
    ja      .Lrec_keep
    movapd  %xmm2, %xmm0
    movapd  %xmm2, %xmm1
.Lrec_keep:

    leaq    oRFV(%rbp), %rax
    movsd   %xmm0, (%rax,%r11,8)
    leaq    oLFV(%rbp), %rax
    movsd   %xmm1, (%rax,%r11,8)

    addq    $8, %r10
    incq    %r11
    cmpq    $7, %r11
    jb      .Lrec_var

    /* ---- floors ---- */
    movsd   oSMALLD(%rbp), %xmm0
    movsd   oRFV+0(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, oRFV+0(%rbp)
    movsd   oLFV+0(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, oLFV+0(%rbp)

    movsd   oSMALLP(%rbp), %xmm0
    movsd   oRFV+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, oRFV+32(%rbp)
    movsd   oLFV+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, oLFV+32(%rbp)

    jmp     *oRET(%rbp)

    .size spark_faceflux, .-spark_faceflux

/* ------------------------- constants ------------------------- */
    .section .rodata
    .align 8
.LCabsmask: .quad 0x7fffffffffffffff
.LCone:     .double 1.0
.LChalf:    .double 0.5
.LCquarter: .double 0.25
.LCsixth:   .double 0.16666666666666666666666666666667
.LC1312:    .double 1.08333333333333333333333333333333
.LC3:       .double 3.0
.LC4:       .double 4.0
.LC5:       .double 5.0
.LC7:       .double 7.0
.LC11:      .double 11.0
.LC01:      .double 0.1
.LC03:      .double 0.3
.LC06:      .double 0.6
.LC085:     .double 0.85
.LC075:     .double 0.75
.LC010:     .double 0.1
.LC050:     .double 0.5
.LCe99:     .double 1e-99
.LCe36:     .double 1e-36

    .section .note.GNU-stack,"",@progbits
