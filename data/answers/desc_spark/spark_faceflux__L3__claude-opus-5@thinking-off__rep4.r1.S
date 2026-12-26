/* spark_faceflux: WENO-Z reconstruction + HLLC/HLLE Riemann solver
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * FP args: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * Stack: 16(%rbp)=flux
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- Frame offsets (all relative to %rbp) ---- */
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
#define oFPTR    -88

#define oLST    -160       /* left state  (7 doubles) */
#define oRST    -224       /* right state (7 doubles) */
#define oRFV    -288       /* right-face recon values (7) */
#define oLFV    -352       /* left-face  recon values (7) */
#define oULV    -400       /* UL (5) */
#define oURV    -448       /* UR (5) */
#define oFLV    -496       /* FL (5) */
#define oFRV    -544       /* FR (5) */
#define oUSV    -592       /* star state (5) */
#define oSL     -600
#define oSR     -608
#define oQS     -616
#define oPS     -624
#define oT0     -632
#define oT1     -640
#define oT2     -648
#define oT3     -656

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $768, %rsp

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

/* ------------------------------------------------------------------
 * Main loop over faces f = 0 .. n
 * ------------------------------------------------------------------ */
    xorq    %r12, %r12              /* f = 0 */

.Lface_loop:
    /* ---- reconstruct cell f-1, keep right-face values into LST ---- */
    leaq    -1(%r12), %r13
    call    .Lreconstruct_cell
    leaq    oRFV(%rbp), %rsi
    leaq    oLST(%rbp), %rdi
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
    leaq    oLFV(%rbp), %rsi
    leaq    oRST(%rbp), %rdi
    movl    $7, %ecx
.Lcp2:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcp2

    /* ---------------- Step 3: Riemann solver ---------------- */
    movq    oFLUX(%rbp), %r14
    leaq    (%r12,%r12,4), %rax     /* 5*f */
    leaq    (%r14,%rax,8), %r14     /* &flux[5*f] */

    /* Check "tiny": any of rhoL,rhoR,pL,pR in (0,tiny) -> zero flux */
    movsd   oTINY(%rbp), %xmm7
    xorpd   %xmm6, %xmm6

    movsd   oLST+0(%rbp), %xmm0     /* rhoL */
    comisd  %xmm6, %xmm0
    jbe     .Lchk2
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk2:
    movsd   oLST+32(%rbp), %xmm0    /* pL */
    comisd  %xmm6, %xmm0
    jbe     .Lchk3
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk3:
    movsd   oRST+0(%rbp), %xmm0     /* rhoR */
    comisd  %xmm6, %xmm0
    jbe     .Lchk4
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk4:
    movsd   oRST+32(%rbp), %xmm0    /* pR */
    comisd  %xmm6, %xmm0
    jbe     .Lchk_ok
    comisd  %xmm7, %xmm0
    jb      .Lzero_flux
.Lchk_ok:

    /* ---- Left side ---- */
    movsd   oLST+40(%rbp), %xmm0    /* gammaL */
    mulsd   oLST+32(%rbp), %xmm0
    divsd   oLST+0(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, %xmm8            /* cL */

    movsd   oLST+8(%rbp), %xmm1     /* u */
    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movsd   oLST+16(%rbp), %xmm2    /* v */
    movapd  %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   oLST+24(%rbp), %xmm3    /* w */
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4            /* u2+v2+w2 */
    mulsd   oLST+0(%rbp), %xmm4
    mulsd   .LChalf(%rip), %xmm4
    addsd   oLST+48(%rbp), %xmm4    /* EL */

    movsd   oLST+0(%rbp), %xmm5     /* rho */
    movsd   %xmm5, oULV+0(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, oULV+8(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, oULV+16(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, oULV+24(%rbp)
    movsd   %xmm4, oULV+32(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            /* rho*u */
    movsd   %xmm6, oFLV+0(%rbp)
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

    /* ---- Right side ---- */
    movsd   oRST+40(%rbp), %xmm0
    mulsd   oRST+32(%rbp), %xmm0
    divsd   oRST+0(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, %xmm9            /* cR */

    movsd   oRST+8(%rbp), %xmm1
    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movsd   oRST+16(%rbp), %xmm2
    movapd  %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   oRST+24(%rbp), %xmm3
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   oRST+0(%rbp), %xmm4
    mulsd   .LChalf(%rip), %xmm4
    addsd   oRST+48(%rbp), %xmm4    /* ER */

    movsd   oRST+0(%rbp), %xmm5
    movsd   %xmm5, oURV+0(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, oURV+8(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, oURV+16(%rbp)
    movapd  %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, oURV+24(%rbp)
    movsd   %xmm4, oURV+32(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, oFRV+0(%rbp)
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

    /* ---- Wave speeds (Davis) ---- */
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

    /* ---- HLLE vs HLLC ---- */
    cmpq    $0, oHYBRID(%rbp)
    je      .Lhllc
    movq    oSHOCK(%rbp), %rax
    movq    (%rax,%r12,8), %rbx     /* shock[(f-1)+1] */
    testq   %rbx, %rbx
    jne     .Lhlle
    movq    8(%rax,%r12,8), %rbx    /* shock[f+1] */
    testq   %rbx, %rbx
    jne     .Lhlle

/* ======================= HLLC ======================= */
.Lhllc:
    xorpd   %xmm6, %xmm6
    movsd   oSL(%rbp), %xmm0
    comisd  %xmm6, %xmm0            /* SL >= 0 ? */
    jb      .Lhllc_notleft
    leaq    oFLV(%rbp), %rsi
    jmp     .Lstore5

.Lhllc_notleft:
    movsd   oSR(%rbp), %xmm0
    subsd   oRST+8(%rbp), %xmm0     /* SR-uR */
    movsd   oSL(%rbp), %xmm1
    subsd   oLST+8(%rbp), %xmm1     /* SL-uL */

    movsd   oRST+0(%rbp), %xmm2
    mulsd   %xmm0, %xmm2            /* rhoR(SR-uR) */
    movsd   oLST+0(%rbp), %xmm3
    mulsd   %xmm1, %xmm3            /* rhoL(SL-uL) */

    movapd  %xmm2, %xmm4
    mulsd   oRST+8(%rbp), %xmm4
    movapd  %xmm3, %xmm5
    mulsd   oLST+8(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    addsd   oLST+32(%rbp), %xmm4
    subsd   oRST+32(%rbp), %xmm4    /* numerator */

    movapd  %xmm2, %xmm5
    subsd   %xmm3, %xmm5            /* denominator */
    divsd   %xmm5, %xmm4
    movsd   %xmm4, oQS(%rbp)

    /* ps = rhoL(SL-uL)(qs-uL) + pL */
    movapd  %xmm4, %xmm6
    subsd   oLST+8(%rbp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   oLST+32(%rbp), %xmm6
    movsd   %xmm6, oPS(%rbp)

    xorpd   %xmm7, %xmm7
    movsd   oQS(%rbp), %xmm0
    comisd  %xmm7, %xmm0            /* qs >= 0 ? */
    jb      .Lhllc_right_side

    leaq    oLST(%rbp), %r15
    leaq    oULV(%rbp), %rbx
    leaq    oFLV(%rbp), %rax
    movq    %rax, oFPTR(%rbp)
    movsd   oSL(%rbp), %xmm10
    jmp     .Lhllc_star

.Lhllc_right_side:
    xorpd   %xmm7, %xmm7
    movsd   oSR(%rbp), %xmm0
    comisd  %xmm7, %xmm0            /* SR >= 0 ? */
    jb      .Lhllc_pure_right
    leaq    oRST(%rbp), %r15
    leaq    oURV(%rbp), %rbx
    leaq    oFRV(%rbp), %rax
    movq    %rax, oFPTR(%rbp)
    movsd   oSR(%rbp), %xmm10
    jmp     .Lhllc_star

.Lhllc_pure_right:
    leaq    oFRV(%rbp), %rsi
    jmp     .Lstore5

.Lhllc_star:
    /* r = (S-u)/(S-qs) */
    movapd  %xmm10, %xmm0
    subsd   8(%r15), %xmm0          /* S-u */
    movapd  %xmm10, %xmm1
    subsd   oQS(%rbp), %xmm1        /* S-qs */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* r */

    movsd   0(%r15), %xmm3          /* rho */
    movapd  %xmm3, %xmm4
    mulsd   %xmm2, %xmm4            /* rho*r */
    movsd   %xmm4, oUSV+0(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   oQS(%rbp), %xmm5
    movsd   %xmm5, oUSV+8(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   16(%r15), %xmm5
    movsd   %xmm5, oUSV+16(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   24(%r15), %xmm5
    movsd   %xmm5, oUSV+24(%rbp)

    movsd   32(%rbx), %xmm5         /* E */
    mulsd   %xmm2, %xmm5            /* E*r */
    movsd   oPS(%rbp), %xmm6
    mulsd   oQS(%rbp), %xmm6        /* ps*qs */
    movsd   32(%r15), %xmm7         /* p */
    mulsd   8(%r15), %xmm7          /* p*u */
    subsd   %xmm7, %xmm6
    divsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, oUSV+32(%rbp)

    /* flux = F + S*(US - U) */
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

/* ======================= HLLE ======================= */
.Lhlle:
    xorpd   %xmm6, %xmm6
    movsd   oSL(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    ja      .Lhlle_left             /* SL > 0 */
    movsd   oSR(%rbp), %xmm0
    comisd  %xmm6, %xmm0
    jb      .Lhlle_right            /* SR < 0 */

    movsd   oSR(%rbp), %xmm10
    movsd   oSL(%rbp), %xmm11
    movapd  %xmm10, %xmm12
    mulsd   %xmm11, %xmm12          /* SR*SL */
    movapd  %xmm10, %xmm13
    subsd   %xmm11, %xmm13          /* SR-SL */
    leaq    oFLV(%rbp), %rsi
    leaq    oFRV(%rbp), %rdi
    leaq    oULV(%rbp), %rax
    leaq    oURV(%rbp), %r8
    xorl    %ecx, %ecx
.Lhlle_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   (%r8,%rcx,8), %xmm2
    subsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lhlle_loop
    jmp     .Lviscosity

.Lhlle_left:
    leaq    oFLV(%rbp), %rsi
    jmp     .Lstore5
.Lhlle_right:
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
    /* fallthrough */

/* ---------------- Step 4: artificial viscosity ---------------- */
.Lviscosity:
    movq    oQ(%rbp), %rax
    leaq    3(%r12), %rcx           /* 7*((f-1)+4) = 7*(f+3) */
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %rbx     /* &q[cell f-1] */
    leaq    56(%rbx), %r15          /* &q[cell f] */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   8(%rbx), %xmm0
    subsd   8(%r15), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   oCVISC(%rbp), %xmm0
    movapd  %xmm0, %xmm15           /* nu */

    /* UA */
    movsd   0(%rbx), %xmm2
    movsd   8(%rbx), %xmm3
    movsd   16(%rbx), %xmm4
    movsd   24(%rbx), %xmm5
    movsd   %xmm2, oULV+0(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, oULV+8(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, oULV+16(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, oULV+24(%rbp)
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movapd  %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    mulsd   .LChalf(%rip), %xmm6
    addsd   48(%rbx), %xmm6
    movsd   %xmm6, oULV+32(%rbp)

    /* UB */
    movsd   0(%r15), %xmm2
    movsd   8(%r15), %xmm3
    movsd   16(%r15), %xmm4
    movsd   24(%r15), %xmm5
    movsd   %xmm2, oURV+0(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, oURV+8(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, oURV+16(%rbp)
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, oURV+24(%rbp)
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movapd  %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    mulsd   .LChalf(%rip), %xmm6
    addsd   48(%r15), %xmm6
    movsd   %xmm6, oURV+32(%rbp)

    leaq    oULV(%rbp), %rsi
    leaq    oURV(%rbp), %rdi
    xorl    %ecx, %ecx
.Lvisc_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    subsd   (%rdi,%rcx,8), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r14,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jb      .Lvisc_loop

    /* next face */
    incq    %r12
    movq    oN(%rbp), %rax
    cmpq    %rax, %r12
    jle     .Lface_loop

    addq    $768, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ==================================================================
 * .Lreconstruct_cell
 *   input: %r13 = cell index c
 *   output: oRFV[0..6], oLFV[0..6]
 *   preserves: r12, r13, r14, r15, rbx, rbp
 * ================================================================== */
.Lreconstruct_cell:
    pushq   %rbx
    pushq   %r14
    pushq   %r15

    /* -------- Step 1: flattening coefficient -------- */
    movsd   .LCone(%rip), %xmm14    /* running min = 1.0 */
    movq    %r13, %r8
    decq    %r8                     /* j = c-1 */
    movl    $3, %r9d

.Lflat_loop:
    movq    oQ(%rbp), %rax
    leaq    4(%r8), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %r10     /* &q[cell j, var 0] */

    /* u(j+1) < u(j-1) ? */
    movsd   64(%r10), %xmm0         /* 56+8 : u_{j+1} */
    movsd   -48(%r10), %xmm1        /* -56+8 : u_{j-1} */
    comisd  %xmm1, %xmm0
    jae     .Lflat_next             /* value = 1, min unchanged */

    /* d = |p(j+1) - p(j-1)| */
    movsd   88(%r10), %xmm0         /* 56+32 */
    subsd   -24(%r10), %xmm0        /* -56+32 */
    andpd   .LCabs(%rip), %xmm0
    movapd  %xmm0, %xmm2            /* d */

    /* denom = max(|p(j+2)-p(j-2)|, 1e-99) */
    movsd   144(%r10), %xmm1        /* 112+32 */
    subsd   -80(%r10), %xmm1        /* -112+32 */
    andpd   .LCabs(%rip), %xmm1
    maxsd   .LCe99(%rip), %xmm1
    movapd  %xmm2, %xmm3
    divsd   %xmm1, %xmm3            /* beta */

    /* z = d / (gamma_j * p_j) */
    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    movapd  %xmm2, %xmm5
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

    maxsd   %xmm8, %xmm6
    minsd   %xmm6, %xmm14

.Lflat_next:
    incq    %r8
    decl    %r9d
    jnz     .Lflat_loop

    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    minsd   .LCone(%rip), %xmm14
    movsd   %xmm14, oFLATC(%rbp)

    /* -------- Step 2: WENO-Z reconstruction, 7 variables -------- */
    movq    oQ(%rbp), %rax
    leaq    4(%r13), %rcx
    imulq   $7, %rcx, %rcx
    leaq    (%rax,%rcx,8), %r10     /* &q[cell c, var 0] */

    xorl    %r11d, %r11d            /* v = 0 */

.Lrec_var:
    movsd   -112(%r10), %xmm0       /* s0 */
    movsd   -56(%r10),  %xmm1       /* s1 */
    movsd   0(%r10),    %xmm2       /* s2 */
    movsd   56(%r10),   %xmm3       /* s3 */
    movsd   112(%r10),  %xmm4       /* s4 */

    /* b1 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC1312(%rip), %xmm5

    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   .LC4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .LC3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LCquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* b1 */

    /* b2 */
    movapd  %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6

    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LCquarter(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* b2 */

    /* b3 */
    movapd  %xmm2, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC1312(%rip), %xmm7

    movapd  %xmm2, %xmm8
    mulsd   .LC3(%rip), %xmm8
    movapd  %xmm3, %xmm9
    mulsd   .LC4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LCquarter(%rip), %xmm8
    addsd   %xmm8, %xmm7            /* b3 */

    /* tau = |b1 - b3| */
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LCabs(%rip), %xmm8

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd   .LCe36(%rip), %xmm9

    movapd  %xmm5, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm8, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .LCone(%rip), %xmm11    /* c1 */

    movapd  %xmm6, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm8, %xmm12
    divsd   %xmm10, %xmm12
    addsd   .LCone(%rip), %xmm12    /* c2 */

    movapd  %xmm7, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm8, %xmm13
    divsd   %xmm10, %xmm13
    addsd   .LCone(%rip), %xmm13    /* c3 */

    /* right face polynomials */
    movapd  %xmm0, %xmm14
    addsd   %xmm14, %xmm14          /* 2 s0 */
    movapd  %xmm1, %xmm15
    mulsd   .LC7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm2, %xmm15
    mulsd   .LC11(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14
    movsd   %xmm14, oT0(%rbp)

    xorpd   %xmm14, %xmm14
    subsd   %xmm1, %xmm14           /* -s1 */
    movapd  %xmm2, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm3, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14
    movsd   %xmm14, oT1(%rbp)

    movapd  %xmm2, %xmm14
    addsd   %xmm14, %xmm14
    movapd  %xmm3, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14
    mulsd   .LCsixth(%rip), %xmm14
    movsd   %xmm14, oT2(%rbp)

    /* right weights: 0.1 c1, 0.6 c2, 0.3 c3 */
    movapd  %xmm11, %xmm14
    mulsd   .LC01(%rip), %xmm14
    movapd  %xmm12, %xmm15
    mulsd   .LC06(%rip), %xmm15
    movapd  %xmm13, %xmm10
    mulsd   .LC03(%rip), %xmm10
    movapd  %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    addsd   %xmm10, %xmm9           /* sum */

    movsd   oT0(%rbp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   oT1(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   oT2(%rbp), %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, oT3(%rbp)        /* raw right value */

    /* reload s0..s4 */
    movsd   -112(%r10), %xmm0
    movsd   -56(%r10),  %xmm1
    movsd   0(%r10),    %xmm2
    movsd   56(%r10),   %xmm3
    movsd   112(%r10),  %xmm4

    /* left face polynomials */
    xorpd   %xmm14, %xmm14
    subsd   %xmm0, %xmm14           /* -s0 */
    movapd  %xmm1, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm2, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14
    movsd   %xmm14, oT0(%rbp)

    movapd  %xmm1, %xmm14
    addsd   %xmm14, %xmm14
    movapd  %xmm2, %xmm15
    mulsd   .LC5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   .LCsixth(%rip), %xmm14
    movsd   %xmm14, oT1(%rbp)

    movapd  %xmm2, %xmm14
    mulsd   .LC11(%rip), %xmm14
    movapd  %xmm3, %xmm15
    mulsd   .LC7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .LCsixth(%rip), %xmm14
    movsd   %xmm14, oT2(%rbp)

    /* left weights: 0.3 c1, 0.6 c2, 0.1 c3 */
    movapd  %xmm11, %xmm14
    mulsd   .LC03(%rip), %xmm14
    movapd  %xmm12, %xmm15
    mulsd   .LC06(%rip), %xmm15
    movapd  %xmm13, %xmm10
    mulsd   .LC01(%rip), %xmm10
    movapd  %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    addsd   %xmm10, %xmm9

    movsd   oT0(%rbp), %xmm5
    mulsd   %xmm14, %xmm5
    movsd   oT1(%rbp), %xmm6
    mulsd   %xmm15, %xmm6
    addsd   %xmm6, %xmm5
    movsd   oT2(%rbp), %xmm6
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm5
    divsd   %xmm9, %xmm5            /* raw left value */

    /* mix with cell value */
    movsd   oFLATC(%rbp), %xmm7
    movsd   .LCone(%rip), %xmm8
    subsd   %xmm7, %xmm8            /* 1-fc */
    movapd  %xmm2, %xmm9
    mulsd   %xmm8, %xmm9            /* (1-fc)*s2 */

    movsd   oT3(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm9, %xmm0            /* right */
    mulsd   %xmm7, %xmm5
    addsd   %xmm9, %xmm5            /* left */

    /* monotonicity: if (right-s2)*(s2-left) <= 0 -> both = s2 */
    movapd  %xmm0, %xmm10
    subsd   %xmm2, %xmm10
    movapd  %xmm2, %xmm11
    subsd   %xmm5, %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lrec_keep
    movapd  %xmm2, %xmm0
    movapd  %xmm2, %xmm5
.Lrec_keep:

    leaq    oRFV(%rbp), %rax
    movsd   %xmm0, (%rax,%r11,8)
    leaq    oLFV(%rbp), %rax
    movsd   %xmm5, (%rax,%r11,8)

    addq    $8, %r10
    incq    %r11
    cmpq    $7, %r11
    jb      .Lrec_var

    /* floors on density (var 0) and pressure (var 4) */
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
.LCsixth:   .double 0.1666666666666666666666666666666667
.LC1312:    .double 1.083333333333333333333333333333333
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
