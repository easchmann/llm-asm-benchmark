/* spark_faceflux: WENO-Z reconstruction + HLLC/HLLE Riemann solver
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * FP args: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * Stack: 8(%rsp)=flux  (at entry)
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- Stack frame layout (relative to %rbp) ----
 *  Saved: rbx, r12, r13, r14, r15, rbp
 *
 *  -8   n
 *  -16  q
 *  -24  shock
 *  -32  hybrid
 *  -40  flux
 *  -48  tiny
 *  -56  smalldens
 *  -64  smallpres
 *  -72  cvisc
 *  -80  scratch (flat coefficient of current cell)
 *  -88  scratch
 *  -96  scratch
 *
 *  Left state (right-face state of cell f-1): 7 doubles
 *  -160 .. -104   : L[0..6]
 *  Right state (left-face state of cell f): 7 doubles
 *  -224 .. -168   : R[0..6]
 *  Temp for reconstruct outputs:
 *  -288 .. -232   : RF[0..6]   (right face values of a cell)
 *  -352 .. -296   : LF[0..6]   (left face values of a cell)
 *
 *  Conserved / flux temporaries
 *  -400 .. -360   : UL[0..4]
 *  -448 .. -408   : UR[0..4]
 *  -496 .. -456   : FL[0..4]
 *  -544 .. -504   : FR[0..4]
 *  -592 .. -552   : US[0..4]  star state
 *
 *  Scalars:
 *  -600 SL
 *  -608 SR
 *  -616 qs
 *  -624 ps
 *  Total frame: 640 bytes
 */

#define N        -8(%rbp)
#define Q       -16(%rbp)
#define SHOCK   -24(%rbp)
#define HYBRID  -32(%rbp)
#define FLUX    -40(%rbp)
#define TINY    -48(%rbp)
#define SMALLD  -56(%rbp)
#define SMALLP  -64(%rbp)
#define CVISC   -72(%rbp)
#define FLATC   -80(%rbp)

#define LST     -160(%rbp)
#define RST     -224(%rbp)
#define RFV     -288(%rbp)
#define LFV     -352(%rbp)
#define ULV     -400(%rbp)
#define URV     -448(%rbp)
#define FLV     -496(%rbp)
#define FRV     -544(%rbp)
#define USV     -592(%rbp)
#define SLv     -600(%rbp)
#define SRv     -608(%rbp)
#define QSv     -616(%rbp)
#define PSv     -624(%rbp)

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $704, %rsp

    movq    %rdi, N
    movq    %rsi, Q
    movq    %rdx, SHOCK
    movq    %rcx, HYBRID
    movq    16(%rbp), %rax          /* flux (ret addr at 8, saved rbp at 0) */
    movq    %rax, FLUX
    movsd   %xmm0, TINY
    movsd   %xmm1, SMALLD
    movsd   %xmm2, SMALLP
    movsd   %xmm3, CVISC

/* ------------------------------------------------------------------
 * Main loop over faces f = 0 .. n
 * For each face we need:
 *   L = right-face reconstruction of cell f-1
 *   R = left-face  reconstruction of cell f
 * We recompute both each time (simple, no extra storage).
 * ------------------------------------------------------------------ */
    xorq    %r12, %r12              /* f = 0 */

.Lface_loop:
    /* ---- reconstruct cell f-1, keep right-face values into LST ---- */
    leaq    -1(%r12), %r13
    call    .Lreconstruct_cell      /* uses %r13 as cell index; fills RFV, LFV */
    /* copy RFV -> LST */
    leaq    RFV, %rsi
    leaq    LST, %rdi
    movl    $7, %ecx
.Lcp1:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcp1

    /* ---- reconstruct cell f, keep left-face values into RST ---- */
    movq    %r12, %r13
    call    .Lreconstruct_cell
    leaq    LFV, %rsi
    leaq    RST, %rdi
    movl    $7, %ecx
.Lcp2:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcp2

    /* ---------------- Step 3: Riemann solver ---------------- */
    /* flux pointer for this face */
    movq    FLUX, %r14
    leaq    (%r12,%r12,4), %rax     /* 5*f */
    leaq    (%r14,%rax,8), %r14     /* &flux[5*f] */

    /* Check the "tiny" condition: any of rhoL,rhoR,pL,pR in (0,tiny) */
    movsd   TINY, %xmm7
    xorpd   %xmm6, %xmm6

    movsd   LST+0, %xmm0            /* rhoL */
    comisd  %xmm6, %xmm0
    jbe     .Lchk2
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk2:
    movsd   LST+32, %xmm0           /* pL */
    comisd  %xmm6, %xmm0
    jbe     .Lchk3
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk3:
    movsd   RST+0, %xmm0            /* rhoR */
    comisd  %xmm6, %xmm0
    jbe     .Lchk4
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk4:
    movsd   RST+32, %xmm0           /* pR */
    comisd  %xmm6, %xmm0
    jbe     .Lchk_ok
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk_ok:

    /* ---- Build left conserved & physical flux, sound speed ---- */
    /* cL = sqrt(gamma*p/rho) */
    movsd   LST+40, %xmm0           /* gammaL */
    mulsd   LST+32, %xmm0           /* *pL */
    divsd   LST+0, %xmm0            /* /rhoL */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, %xmm8            /* xmm8 = cL */

    /* EL = 0.5*rho*(u^2+v^2+w^2) + eint */
    movsd   LST+8, %xmm1            /* u */
    movsd   %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movsd   LST+16, %xmm2           /* v */
    movsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   LST+24, %xmm3           /* w */
    movsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4            /* u2+v2+w2 */
    mulsd   LST+0, %xmm4
    mulsd   .LChalf(%rip), %xmm4
    addsd   LST+48, %xmm4           /* EL */

    /* UL */
    movsd   LST+0, %xmm5            /* rho */
    movsd   %xmm5, ULV+0
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, ULV+8            /* rho*u */
    movsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, ULV+16
    movsd   %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, ULV+24
    movsd   %xmm4, ULV+32           /* EL */

    /* FL */
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            /* rho*u */
    movsd   %xmm6, FLV+0
    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   LST+32, %xmm7
    movsd   %xmm7, FLV+8            /* rho u u + p */
    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, FLV+16
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, FLV+24
    movsd   %xmm4, %xmm7
    addsd   LST+32, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, FLV+32           /* (E+p)u */

    /* ---- Right side ---- */
    movsd   RST+40, %xmm0
    mulsd   RST+32, %xmm0
    divsd   RST+0, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, %xmm9            /* cR */

    movsd   RST+8, %xmm1
    movsd   %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movsd   RST+16, %xmm2
    movsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   RST+24, %xmm3
    movsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   RST+0, %xmm4
    mulsd   .LChalf(%rip), %xmm4
    addsd   RST+48, %xmm4           /* ER */

    movsd   RST+0, %xmm5
    movsd   %xmm5, URV+0
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, URV+8
    movsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, URV+16
    movsd   %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, URV+24
    movsd   %xmm4, URV+32

    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, FRV+0
    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   RST+32, %xmm7
    movsd   %xmm7, FRV+8
    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, FRV+16
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, FRV+24
    movsd   %xmm4, %xmm7
    addsd   RST+32, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, FRV+32

    /* ---- Wave speeds (Davis) ---- */
    /* SL = min(uL-cL, uR-cR) */
    movsd   LST+8, %xmm0
    subsd   %xmm8, %xmm0
    movsd   RST+8, %xmm1
    subsd   %xmm9, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SLv
    /* SR = max(uL+cL, uR+cR) */
    movsd   LST+8, %xmm0
    addsd   %xmm8, %xmm0
    movsd   RST+8, %xmm1
    addsd   %xmm9, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SRv

    /* ---- Decide HLLE vs HLLC ---- */
    cmpq    $0, HYBRID
    je      .Lhllc
    movq    SHOCK, %rax
    /* shock[f-1+1] = shock[f] and shock[f+1] */
    movq    (%rax,%r12,8), %rbx
    testq   %rbx, %rbx
    jne     .Lhlle
    movq    8(%rax,%r12,8), %rbx
    testq   %rbx, %rbx
    jne     .Lhlle

/* ======================= HLLC ======================= */
.Lhllc:
    xorpd   %xmm6, %xmm6
    movsd   SLv, %xmm0
    comisd  %xmm6, %xmm0            /* SL >= 0 ? */
    jb      .Lhllc_notleft
    /* flux = FL */
    leaq    FLV, %rsi
    jmp     .Lstore5

.Lhllc_notleft:
    /* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
     *      / (rhoR (SR-uR) - rhoL (SL-uL))  */
    movsd   SRv, %xmm0
    subsd   RST+8, %xmm0            /* SR-uR */
    movsd   SLv, %xmm1
    subsd   LST+8, %xmm1            /* SL-uL */

    movsd   RST+0, %xmm2
    mulsd   %xmm0, %xmm2            /* rhoR(SR-uR) */
    movsd   LST+0, %xmm3
    mulsd   %xmm1, %xmm3            /* rhoL(SL-uL) */

    movsd   %xmm2, %xmm4
    mulsd   RST+8, %xmm4            /* rhoR uR (SR-uR) */
    movsd   %xmm3, %xmm5
    mulsd   LST+8, %xmm5            /* rhoL uL (SL-uL) */
    subsd   %xmm5, %xmm4
    addsd   LST+32, %xmm4
    subsd   RST+32, %xmm4           /* numerator */

    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5            /* denominator */
    divsd   %xmm5, %xmm4
    movsd   %xmm4, QSv              /* qs */

    /* ps = rhoL(SL-uL)(qs-uL) + pL  =  xmm3 * (qs-uL) + pL */
    movsd   %xmm4, %xmm6
    subsd   LST+8, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   LST+32, %xmm6
    movsd   %xmm6, PSv

    xorpd   %xmm7, %xmm7
    movsd   QSv, %xmm0
    comisd  %xmm7, %xmm0            /* qs >= 0 ? */
    jb      .Lhllc_right_side

    /* left star: S=SL, use L */
    leaq    LST, %r15
    leaq    ULV, %rbx
    leaq    FLV, %rax
    movq    %rax, -688(%rbp)
    movsd   SLv, %xmm10             /* S */
    jmp     .Lhllc_star

.Lhllc_right_side:
    xorpd   %xmm7, %xmm7
    movsd   SRv, %xmm0
    comisd  %xmm7, %xmm0            /* SR >= 0 ? */
    jb      .Lhllc_pure_right
    leaq    RST, %r15
    leaq    URV, %rbx
    leaq    FRV, %rax
    movq    %rax, -688(%rbp)
    movsd   SRv, %xmm10
    jmp     .Lhllc_star

.Lhllc_pure_right:
    leaq    FRV, %rsi
    jmp     .Lstore5

.Lhllc_star:
    /* r = (S-u)/(S-qs) */
    movsd   %xmm10, %xmm0
    subsd   8(%r15), %xmm0          /* S-u */
    movsd   %xmm10, %xmm1
    subsd   QSv, %xmm1              /* S-qs */
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* r */

    movsd   0(%r15), %xmm3          /* rho */
    movsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4            /* rho*r */
    movsd   %xmm4, USV+0
    movsd   %xmm4, %xmm5
    mulsd   QSv, %xmm5
    movsd   %xmm5, USV+8            /* rho r qs */
    movsd   %xmm4, %xmm5
    mulsd   16(%r15), %xmm5
    movsd   %xmm5, USV+16           /* rho r v  (= v*rho*r) */
    movsd   %xmm4, %xmm5
    mulsd   24(%r15), %xmm5
    movsd   %xmm5, USV+24

    /* E: conserved energy of this side is at offset 32 in its U array */
    movsd   32(%rbx), %xmm5         /* E */
    mulsd   %xmm2, %xmm5            /* E*r */
    movsd   PSv, %xmm6
    mulsd   QSv, %xmm6              /* ps*qs */
    movsd   32(%r15), %xmm7         /* p */
    mulsd   8(%r15), %xmm7          /* p*u */
    subsd   %xmm7, %xmm6
    divsd   %xmm1, %xmm6            /* /(S-qs) */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, USV+32

    /* flux = F + S*(US - U) */
    movq    -688(%rbp), %rsi        /* F pointer */
    xorl    %ecx, %ecx
.Lstar_loop:
    movsd   USV(,%rcx,8), %xmm0
    subsd   (%rbx,%rcx,8), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   (%rsi,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lstar_loop
    jmp     .Lviscosity

/* ======================= HLLE ======================= */
.Lhlle:
    xorpd   %xmm6, %xmm6
    movsd   SLv, %xmm0
    comisd  %xmm6, %xmm0
    ja      .Lhlle_left             /* SL > 0 */
    movsd   SRv, %xmm0
    comisd  %xmm6, %xmm0
    jb      .Lhlle_right            /* SR < 0 */

    /* (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
    movsd   SRv, %xmm10
    movsd   SLv, %xmm11
    movsd   %xmm10, %xmm12
    mulsd   %xmm11, %xmm12          /* SR*SL */
    movsd   %xmm10, %xmm13
    subsd   %xmm11, %xmm13          /* SR-SL */
    xorl    %ecx, %ecx
.Lhlle_loop:
    movsd   FLV(,%rcx,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   FRV(,%rcx,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   URV(,%rcx,8), %xmm2
    subsd   ULV(,%rcx,8), %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lhlle_loop
    jmp     .Lviscosity

.Lhlle_left:
    leaq    FLV, %rsi
    jmp     .Lstore5
.Lhlle_right:
    leaq    FRV, %rsi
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
    /* fallthrough */

/* ---------------- Step 4: artificial viscosity ---------------- */
.Lviscosity:
    /* cells A = f-1, B = f, raw q values */
    movq    Q, %rax
    /* A index: 7*((f-1)+4) = 7*(f+3) */
    leaq    3(%r12), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %rbx     /* &q[A] */
    leaq    56(%rbx), %r15          /* &q[B] */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   8(%rbx), %xmm0
    subsd   8(%r15), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   CVISC, %xmm0
    movsd   %xmm0, %xmm15           /* nu */

    /* UA */
    movsd   0(%rbx), %xmm2          /* rhoA */
    movsd   8(%rbx), %xmm3
    movsd   16(%rbx), %xmm4
    movsd   24(%rbx), %xmm5
    movsd   %xmm2, ULV+0
    movsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, ULV+8
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, ULV+16
    movsd   %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, ULV+24
    movsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    mulsd   .LChalf(%rip), %xmm6
    addsd   48(%rbx), %xmm6
    movsd   %xmm6, ULV+32

    /* UB */
    movsd   0(%r15), %xmm2
    movsd   8(%r15), %xmm3
    movsd   16(%r15), %xmm4
    movsd   24(%r15), %xmm5
    movsd   %xmm2, URV+0
    movsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, URV+8
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, URV+16
    movsd   %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, URV+24
    movsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    mulsd   .LChalf(%rip), %xmm6
    addsd   48(%r15), %xmm6
    movsd   %xmm6, URV+32

    xorl    %ecx, %ecx
.Lvisc_loop:
    movsd   ULV(,%rcx,8), %xmm0
    subsd   URV(,%rcx,8), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r14,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lvisc_loop

    /* next face */
    incq    %r12
    movq    N, %rax
    cmpq    %rax, %r12
    jbe     .Lface_loop

    addq    $704, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ==================================================================
 * .Lreconstruct_cell  (internal, called with `call`)
 *   input: %r13 = cell index c  (-1 <= c <= n)
 *   output: RFV[0..6] right-face state, LFV[0..6] left-face state
 *   clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-xmm14
 *   preserves: r12, r13, r14, r15, rbx
 * ================================================================== */
.Lreconstruct_cell:
    pushq   %rbx
    pushq   %r14
    pushq   %r15

    /* -------- Step 1: flattening coefficient for cell c -------- */
    /* loop j = c-1, c, c+1 ; take minimum */
    movsd   .LCone(%rip), %xmm14    /* running min, start 1.0 */
    movq    %r13, %r8
    decq    %r8                     /* j = c-1 */
    movl    $3, %r9d

.Lflat_loop:
    /* base pointer for cell j: &q[7*(j+4)] */
    movq    Q, %rax
    leaq    4(%r8), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %r10     /* &q[j] */

    /* u(j+1) < u(j-1) ? */
    movsd   56+8(%r10), %xmm0       /* u_{j+1} */
    movsd   -56+8(%r10), %xmm1      /* u_{j-1} */
    comisd  %xmm1, %xmm0
    jae     .Lflat_one              /* not (u+ < u-)  -> value 1 */

    /* d = |p(j+1) - p(j-1)| */
    movsd   56+32(%r10), %xmm0
    subsd   -56+32(%r10), %xmm0
    andpd   .LCabs(%rip), %xmm0     /* d */
    movsd   %xmm0, %xmm2            /* keep d */

    /* denom = |p(j+2)-p(j-2)|, at least 1e-99 */
    movsd   112+32(%r10), %xmm1
    subsd   -112+32(%r10), %xmm1
    andpd   .LCabs(%rip), %xmm1
    maxsd   .LCe99(%rip), %xmm1
    movsd   %xmm2, %xmm3
    divsd   %xmm1, %xmm3            /* beta */

    /* z = d / (gamma_j * p_j) */
    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    movsd   %xmm2, %xmm5
    divsd   %xmm4, %xmm5            /* z */

    /* a = clamp((0.85 - beta)/0.10, 0, 1) */
    movsd   .LC085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   .LC010(%rip), %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6
    minsd   .LCone(%rip), %xmm6

    /* b = min((0.75 - z)/0.50, 1) */
    movsd   .LC075(%rip), %xmm8
    subsd   %xmm5, %xmm8
    divsd   .LC050(%rip), %xmm8
    minsd   .LCone(%rip), %xmm8

    maxsd   %xmm8, %xmm6            /* value = max(a,b) */
    minsd   %xmm6, %xmm14           /* running min */
    jmp     .Lflat_next

.Lflat_one:
    /* value = 1.0 ; min unchanged (min starts at 1) */

.Lflat_next:
    incq    %r8
    decl    %r9d
    jnz     .Lflat_loop

    /* clamp coefficient to [0,1] (safety) */
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    minsd   .LCone(%rip), %xmm14
    movsd   %xmm14, FLATC

    /* -------- Step 2: WENO-Z reconstruction, 7 variables -------- */
    movq    Q, %rax
    leaq    4(%r13), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %r10     /* &q[cell c, var 0] */

    xorl    %r11d, %r11d            /* v = 0 */

.Lrec_var:
    /* s0..s4 = q[c-2..c+2][v] */
    movsd   -112(%r10), %xmm0       /* s0 */
    movsd   -56(%r10),  %xmm1       /* s1 */
    movsd   0(%r10),    %xmm2       /* s2 */
    movsd   56(%r10),   %xmm3       /* s3 */
    movsd   112(%r10),  %xmm4       /* s4 */

    /* ---- b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 ---- */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6            /* 2 s1 */
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5            /* s0-2s1+s2 */
    mulsd   %xmm5, %xmm5
    mulsd   .LC1312(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .LC4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LC3(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* s0-4s1+3s2 */
    mulsd   %xmm6, %xmm6
    mulsd   .LCquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b1 -> xmm5 */

    /* ---- b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 ---- */
    movsd   %xmm1, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LCquarter(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* b2 -> xmm6 */

    /* ---- b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 ---- */
    movsd   %xmm2, %xmm7
    movsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC1312(%rip), %xmm7

    movsd   %xmm2, %xmm8
    mulsd   .LC3(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .LC4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8            /* 3s2-4s3+s4 */
    mulsd   %xmm8, %xmm8
    mulsd   .LCquarter(%rip), %xmm8
    addsd   %xmm8, %xmm7            /* b3 -> xmm7 */

    /* tau = |b1 - b3| */
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LCabs(%rip), %xmm8     /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd   .LCe36(%rip), %xmm9

    movsd   %xmm5, %xmm10
    addsd   %xmm9, %xmm10
    movsd   %xmm8, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .LCone(%rip), %xmm11    /* c1 */

    movsd   %xmm6, %xmm10
    addsd   %xmm9, %xmm10
    movsd   %xmm8, %xmm12
    divsd   %xmm10, %xmm12
    addsd   .LCone(%rip), %xmm12    /* c2 */

    movsd   %xmm7, %xmm10
    addsd   %xmm9, %xmm10
    movsd   %xmm8, %xmm13
    divsd   %xmm10, %xmm13
    addsd   .LCone(%rip), %xmm13    /* c3 */

    /* ---- candidate polynomials ---- */
    /* right face: p1=(2s0-7s1+11s2)/6, p2=(-s1+5s2+2s3)/6, p3=(2s2+5s3-s4)/6 */
    movsd   %xmm0, %xmm14
    addsd   %xmm14, %xmm14          /* 2 s0 */
    movsd   %xmm1, %xmm15
    mulsd   .LC7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   .LC11(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* pr1 */
    movsd   %xmm14, -632(%rbp)

    xorpd   %xmm14, %xmm14
    subsd   %xmm1, %xmm14           /* -s1 */
    movsd   %xmm2, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* pr2 */
    movsd   %xmm14, -640(%rbp)

    movsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* pr3 */
    movsd   %xmm14, -648(%rbp)

    /* weights right: w1 = 0.1 c1, w2 = 0.6 c2, w3 = 0.3 c3 */
    movsd   %xmm11, %xmm14
    mulsd   .LC01(%rip), %xmm14
    movsd   %xmm12, %xmm15
    mulsd   .LC06(%rip), %xmm15
    movsd   %xmm13, %xmm10
    mulsd   .LC03(%rip), %xmm10
    movsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    addsd   %xmm10, %xmm9           /* sum */

    movsd   -632(%rbp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -640(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -648(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, -656(%rbp)       /* right value (raw) */

    /* reload s0..s4 (xmm0..xmm4 were clobbered) */
    movsd   -112(%r10), %xmm0
    movsd   -56(%r10),  %xmm1
    movsd   0(%r10),    %xmm2
    movsd   56(%r10),   %xmm3
    movsd   112(%r10),  %xmm4

    /* left face: q1=(-s0+5s1+2s2)/6, q2=(2s1+5s2-s3)/6, q3=(11s2-7s3+2s4)/6 */
    xorpd   %xmm14, %xmm14
    subsd   %xmm0, %xmm14           /* -s0 */
    movsd   %xmm1, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* pl1 */
    movsd   %xmm14, -632(%rbp)

    movsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* pl2 */
    movsd   %xmm14, -640(%rbp)

    movsd   %xmm2, %xmm14
    mulsd   .LC11(%rip), %xmm14
    movsd   %xmm3, %xmm15
    mulsd   .LC7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* pl3 */
    movsd   %xmm14, -648(%rbp)

    /* weights left: 0.3 c1, 0.6 c2, 0.1 c3 */
    movsd   %xmm11, %xmm14
    mulsd   .LC03(%rip), %xmm14
    movsd   %xmm12, %xmm15
    mulsd   .LC06(%rip), %xmm15
    movsd   %xmm13, %xmm10
    mulsd   .LC01(%rip), %xmm10
    movsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    addsd   %xmm10, %xmm9

    movsd   -632(%rbp), %xmm5
    mulsd   %xmm14, %xmm5
    movsd   -640(%rbp), %xmm6
    mulsd   %xmm15, %xmm6
    addsd   %xmm6, %xmm5
    movsd   -648(%rbp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5
    divsd   %xmm9, %xmm5            /* left value (raw) */

    /* ---- mix with cell value: val = fc*val + (1-fc)*s2 ---- */
    movsd   FLATC, %xmm7            /* fc */
    movsd   .LCone(%rip), %xmm8
    subsd   %xmm7, %xmm8            /* 1-fc */
    movsd   %xmm2, %xmm9
    mulsd   %xmm8, %xmm9            /* (1-fc)*s2 */

    movsd   -656(%rbp), %xmm0       /* right raw */
    mulsd   %xmm7, %xmm0
    addsd   %xmm9, %xmm0            /* right */
    mulsd   %xmm7, %xmm5
    addsd   %xmm9, %xmm5            /* left */

    /* ---- monotonicity: if (right-s2)*(s2-left) <= 0 -> both = s2 ---- */
    movsd   %xmm0, %xmm10
    subsd   %xmm2, %xmm10
    movsd   %xmm2, %xmm11
    subsd   %xmm5, %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lrec_keep
    movsd   %xmm2, %xmm0
    movsd   %xmm2, %xmm5
.Lrec_keep:

    /* store */
    movsd   %xmm0, RFV(,%r11,8)
    movsd   %xmm5, LFV(,%r11,8)

    addq    $8, %r10                /* next variable */
    incq    %r11
    cmpq    $7, %r11
    jb      .Lrec_var

    /* ---- floors on density (var 0) and pressure (var 4) ---- */
    movsd   SMALLD, %xmm0
    movsd   RFV+0, %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, RFV+0
    movsd   LFV+0, %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, LFV+0

    movsd   SMALLP, %xmm0
    movsd   RFV+32, %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, RFV+32
    movsd   LFV+32, %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, LFV+32

    popq    %r15
    popq    %r14
    popq    %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

/* ---------------- constants ---------------- */
    .section .rodata
    .align 16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
    .align 8
.LCone:     .double 1.0
.LChalf:    .double 0.5
.LCquarter: .double 0.25
.LCsixth:   .double 0.16666666666666666666666666666666666
.LC1312:    .double 1.0833333333333333333333333333333333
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
