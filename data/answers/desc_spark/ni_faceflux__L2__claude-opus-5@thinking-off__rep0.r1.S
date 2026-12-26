/* ni_faceflux: face fluxes of a compressible-flow solver (WENO + HLLC/HLL) */
/* call-id: 404558 */

        .text
        .globl ni_faceflux
        .type  ni_faceflux, @function

/* ------------------------------------------------------------------
 * Stack frame (rbp-relative).  Frame size 1280 bytes, allocated after
 * pushing rbx,r12,r13,r14,r15 (5 pushes) so rsp stays 16-byte aligned
 * only if we add 8; we just use a multiple of 16 and never care about
 * alignment for calls because this function calls nothing.
 *
 *   -8    n
 *  -16    q
 *  -24    shock
 *  -32    hybrid
 *  -40    tiny
 *  -48    smalldens
 *  -56    smallpres
 *  -64    cvisc
 *  -72    flux
 *  -80    f (current face)
 *  -88    tau5
 *  -96    fc (flattening factor)
 * -104    zero flag
 * -112    H flag
 * -120    SL
 * -128    SR
 * -136    qstar
 * -144    pstar
 * -152    nu
 * -160    scratch
 *
 * -224 .. -168   VL      (7 doubles)
 * -288 .. -232   VR      (7 doubles)
 * -352 .. -296   PREVP   (7 doubles, Q+ of cell f-1)
 * -416 .. -360   RP      (7 doubles, Q+ of current cell)
 * -480 .. -424   RM      (7 doubles, Q- of current cell)
 * -520 .. -488   FLX     (5 doubles)
 * -560 .. -528   FRX     (5 doubles)
 * -600 .. -568   ULV     (5 doubles)
 * -640 .. -608   URV     (5 doubles)
 * -680 .. -648   USL     (5 doubles)
 * -720 .. -688   USR     (5 doubles)
 * -760 .. -728   OUT     (5 doubles)
 * ------------------------------------------------------------------ */

#define S_N        -8
#define S_Q       -16
#define S_SHOCK   -24
#define S_HYBRID  -32
#define S_TINY    -40
#define S_SDENS   -48
#define S_SPRES   -56
#define S_CVISC   -64
#define S_FLUX    -72
#define S_F       -80
#define S_TAU5    -88
#define S_FC      -96
#define S_ZFLAG  -104
#define S_HFLAG  -112
#define S_SL     -120
#define S_SR     -128
#define S_QSTAR  -136
#define S_PSTAR  -144
#define S_NU     -152

#define S_VL     -224
#define S_VR     -288
#define S_PREVP  -352
#define S_RP     -416
#define S_RM     -480
#define S_FLX    -520
#define S_FRX    -560
#define S_ULV    -600
#define S_URV    -640
#define S_USL    -680
#define S_USR    -720
#define S_OUT    -760

ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1280, %rsp

        /* rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux,
           xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc */
        movq    %rdi, S_N(%rbp)
        movq    %rsi, S_Q(%rbp)
        movq    %rdx, S_SHOCK(%rbp)
        movq    %rcx, S_HYBRID(%rbp)
        movq    %r8,  S_FLUX(%rbp)
        movsd   %xmm0, S_TINY(%rbp)
        movsd   %xmm1, S_SDENS(%rbp)
        movsd   %xmm2, S_SPRES(%rbp)
        movsd   %xmm3, S_CVISC(%rbp)

        /* ---- reconstruct cell -1, keep Q+ in PREVP ---- */
        movq    $-1, %r12
        jmp     .Lrecon_entry0
.Lrecon_ret0:
        leaq    S_RP(%rbp), %rsi
        leaq    S_PREVP(%rbp), %rdi
        movl    $7, %eax
.Lc0:   movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %eax
        jnz     .Lc0

        movq    $0, S_F(%rbp)

/* ================= main loop over faces ================= */
.Lface_loop:
        movq    S_F(%rbp), %rax
        cmpq    S_N(%rbp), %rax
        jg      .Ldone

        /* VL = PREVP */
        leaq    S_PREVP(%rbp), %rsi
        leaq    S_VL(%rbp), %rdi
        movl    $7, %eax
.Lc1:   movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %eax
        jnz     .Lc1

        /* reconstruct cell B = f */
        movq    S_F(%rbp), %r12
        jmp     .Lrecon_entry1
.Lrecon_ret1:
        /* VR = RM ; PREVP = RP */
        leaq    S_RM(%rbp), %rsi
        leaq    S_VR(%rbp), %rdi
        movl    $7, %eax
.Lc2:   movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %eax
        jnz     .Lc2

        leaq    S_RP(%rbp), %rsi
        leaq    S_PREVP(%rbp), %rdi
        movl    $7, %eax
.Lc3:   movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %eax
        jnz     .Lc3

        /* ---- floors ---- */
        movsd   S_SDENS(%rbp), %xmm0
        movsd   S_VL+0(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VL+0(%rbp)
        movsd   S_VR+0(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VR+0(%rbp)
        movsd   S_SPRES(%rbp), %xmm0
        movsd   S_VL+32(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VL+32(%rbp)
        movsd   S_VR+32(%rbp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, S_VR+32(%rbp)

        /* ---- shock flag: cells f-1 and f -> shock[f], shock[f+1] ---- */
        movq    S_SHOCK(%rbp), %rax
        movq    S_F(%rbp), %rcx
        movq    $0, S_HFLAG(%rbp)
        cmpq    $0, (%rax,%rcx,8)
        jne     .Lhset
        cmpq    $0, 8(%rax,%rcx,8)
        je      .Lhdone
.Lhset:
        movq    $1, S_HFLAG(%rbp)
.Lhdone:

        /* ---- zero-flux test: (0 < v < tiny) for rho or p of either side ---- */
        movq    $0, S_ZFLAG(%rbp)
        movsd   S_TINY(%rbp), %xmm7
        pxor    %xmm6, %xmm6

        movsd   S_VL+0(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lz1
        ucomisd %xmm7, %xmm0
        jae     .Lz1
        movq    $1, S_ZFLAG(%rbp)
.Lz1:
        movsd   S_VL+32(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lz2
        ucomisd %xmm7, %xmm0
        jae     .Lz2
        movq    $1, S_ZFLAG(%rbp)
.Lz2:
        movsd   S_VR+0(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lz3
        ucomisd %xmm7, %xmm0
        jae     .Lz3
        movq    $1, S_ZFLAG(%rbp)
.Lz3:
        movsd   S_VR+32(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jbe     .Lz4
        ucomisd %xmm7, %xmm0
        jae     .Lz4
        movq    $1, S_ZFLAG(%rbp)
.Lz4:
        /* OUT = 0 */
        pxor    %xmm0, %xmm0
        movsd   %xmm0, S_OUT+0(%rbp)
        movsd   %xmm0, S_OUT+8(%rbp)
        movsd   %xmm0, S_OUT+16(%rbp)
        movsd   %xmm0, S_OUT+24(%rbp)
        movsd   %xmm0, S_OUT+32(%rbp)

        cmpq    $0, S_ZFLAG(%rbp)
        jne     .Lvisc

        /* ================= Riemann ================= */
        /* cL, cR */
        movsd   S_VL+40(%rbp), %xmm0
        mulsd   S_VL+32(%rbp), %xmm0
        divsd   S_VL+0(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0            /* cL */
        movsd   S_VR+40(%rbp), %xmm1
        mulsd   S_VR+32(%rbp), %xmm1
        divsd   S_VR+0(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1            /* cR */

        /* SL = min(uL-cL, uR-cR) */
        movsd   S_VL+8(%rbp), %xmm2
        subsd   %xmm0, %xmm2
        movsd   S_VR+8(%rbp), %xmm3
        subsd   %xmm1, %xmm3
        minsd   %xmm3, %xmm2
        movsd   %xmm2, S_SL(%rbp)
        /* SR = max(uL+cL, uR+cR) */
        movsd   S_VL+8(%rbp), %xmm2
        addsd   %xmm0, %xmm2
        movsd   S_VR+8(%rbp), %xmm3
        addsd   %xmm1, %xmm3
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, S_SR(%rbp)

        /* ---- U_L, F_L ---- */
        leaq    S_VL(%rbp), %rsi
        leaq    S_ULV(%rbp), %rdi
        leaq    S_FLX(%rbp), %rdx
        jmp     .Luf_entry0
.Luf_ret0:
        leaq    S_VR(%rbp), %rsi
        leaq    S_URV(%rbp), %rdi
        leaq    S_FRX(%rbp), %rdx
        jmp     .Luf_entry1
.Luf_ret1:

        /* ---- hybrid HLL ? ---- */
        cmpq    $0, S_HYBRID(%rbp)
        je      .Lhllc
        cmpq    $0, S_HFLAG(%rbp)
        je      .Lhllc

        /* HLL */
        pxor    %xmm6, %xmm6
        movsd   S_SL(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        ja      .Ltake_FL               /* SL > 0 */
        movsd   S_SR(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jb      .Ltake_FR               /* SR < 0 */
        /* middle */
        movsd   S_SR(%rbp), %xmm3
        movsd   S_SL(%rbp), %xmm4
        movsd   %xmm3, %xmm5
        subsd   %xmm4, %xmm5
        xorl    %ecx, %ecx
.Lhllmid:
        movsd   S_FLX(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0
        movsd   S_FRX(%rbp,%rcx,8), %xmm1
        mulsd   %xmm4, %xmm1
        subsd   %xmm1, %xmm0
        movsd   S_URV(%rbp,%rcx,8), %xmm2
        subsd   S_ULV(%rbp,%rcx,8), %xmm2
        mulsd   %xmm3, %xmm2
        mulsd   %xmm4, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhllmid
        jmp     .Lvisc

.Ltake_FL:
        xorl    %ecx, %ecx
.LtFL:  movsd   S_FLX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .LtFL
        jmp     .Lvisc

.Ltake_FR:
        xorl    %ecx, %ecx
.LtFR:  movsd   S_FRX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .LtFR
        jmp     .Lvisc

/* ---------------- HLLC ---------------- */
.Lhllc:
        /* NL = SL - uL, NR = SR - uR */
        movsd   S_SL(%rbp), %xmm0
        subsd   S_VL+8(%rbp), %xmm0     /* NL */
        movsd   S_SR(%rbp), %xmm1
        subsd   S_VR+8(%rbp), %xmm1     /* NR */

        /* num = rhoR uR NR - rhoL uL NL + pL - pR */
        movsd   S_VR+0(%rbp), %xmm2
        mulsd   S_VR+8(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   S_VL+0(%rbp), %xmm3
        mulsd   S_VL+8(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        subsd   %xmm3, %xmm2
        addsd   S_VL+32(%rbp), %xmm2
        subsd   S_VR+32(%rbp), %xmm2
        /* den = rhoR NR - rhoL NL */
        movsd   S_VR+0(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   S_VL+0(%rbp), %xmm5
        mulsd   %xmm0, %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm2
        movsd   %xmm2, S_QSTAR(%rbp)
        /* pstar = rhoL NL (qstar - uL) + pL */
        subsd   S_VL+8(%rbp), %xmm2
        movsd   S_VL+0(%rbp), %xmm3
        mulsd   %xmm0, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   S_VL+32(%rbp), %xmm3
        movsd   %xmm3, S_PSTAR(%rbp)

        /* U*_L */
        leaq    S_VL(%rbp), %rsi
        leaq    S_USL(%rbp), %rdi
        leaq    S_ULV(%rbp), %rdx
        movsd   S_SL(%rbp), %xmm7
        jmp     .Lust_entry0
.Lust_ret0:
        leaq    S_VR(%rbp), %rsi
        leaq    S_USR(%rbp), %rdi
        leaq    S_URV(%rbp), %rdx
        movsd   S_SR(%rbp), %xmm7
        jmp     .Lust_entry1
.Lust_ret1:

        pxor    %xmm6, %xmm6
        movsd   S_SL(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jae     .Ltake_FL               /* SL >= 0 */
        movsd   S_QSTAR(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jb      .Lhllc_qneg
        /* FL + SL*(U*L - UL) */
        movsd   S_SL(%rbp), %xmm3
        xorl    %ecx, %ecx
.LhllcL:
        movsd   S_USL(%rbp,%rcx,8), %xmm0
        subsd   S_ULV(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   S_FLX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .LhllcL
        jmp     .Lvisc

.Lhllc_qneg:
        pxor    %xmm6, %xmm6
        movsd   S_SR(%rbp), %xmm0
        ucomisd %xmm6, %xmm0
        jb      .Ltake_FR               /* SR < 0 */
        movsd   S_SR(%rbp), %xmm3
        xorl    %ecx, %ecx
.LhllcR:
        movsd   S_USR(%rbp,%rcx,8), %xmm0
        subsd   S_URV(%rbp,%rcx,8), %xmm0
        mulsd   %xmm3, %xmm0
        addsd   S_FRX(%rbp,%rcx,8), %xmm0
        movsd   %xmm0, S_OUT(%rbp,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .LhllcR
        jmp     .Lvisc

/* ================= artificial viscosity + store ================= */
.Lvisc:
        movq    S_Q(%rbp), %rax
        movq    S_F(%rbp), %rcx
        leaq    2(%rcx), %rdx           /* (f-1)+3 */
        imulq   $56, %rdx, %rdx
        addq    %rdx, %rax
        movq    %rax, %rsi              /* cell A */
        leaq    56(%rax), %rdi          /* cell B */

        /* nu = cvisc * max(uA - uB, 0) */
        movsd   8(%rsi), %xmm0
        subsd   8(%rdi), %xmm0
        pxor    %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   S_CVISC(%rbp), %xmm0    /* nu in xmm0 */

        /* mass */
        movsd   (%rsi), %xmm1
        subsd   (%rdi), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   S_OUT+0(%rbp), %xmm1
        movsd   %xmm1, S_OUT+0(%rbp)
        /* x-momentum */
        movsd   (%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        movsd   (%rdi), %xmm2
        mulsd   8(%rdi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   S_OUT+8(%rbp), %xmm1
        movsd   %xmm1, S_OUT+8(%rbp)
        /* energy */
        movsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%rsi), %xmm1
        mulsd   .Lc_half(%rip), %xmm1
        addsd   48(%rsi), %xmm1         /* EA */
        movsd   8(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        movsd   24(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        mulsd   (%rdi), %xmm3
        mulsd   .Lc_half(%rip), %xmm3
        addsd   48(%rdi), %xmm3         /* EB */
        subsd   %xmm3, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   S_OUT+32(%rbp), %xmm1
        movsd   %xmm1, S_OUT+32(%rbp)

        /* store flux[5*f + v] */
        movq    S_FLUX(%rbp), %rax
        movq    S_F(%rbp), %rcx
        imulq   $40, %rcx, %rcx
        addq    %rcx, %rax
        movsd   S_OUT+0(%rbp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   S_OUT+8(%rbp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   S_OUT+16(%rbp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   S_OUT+24(%rbp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   S_OUT+32(%rbp), %xmm0
        movsd   %xmm0, 32(%rax)

        incq    S_F(%rbp)
        jmp     .Lface_loop

.Ldone:
        addq    $1280, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ==================================================================
 * Inline "subroutine" blocks, reached by jmp with a selector in r15.
 * (No call/ret is used anywhere, so no stack traffic at all.)
 * ================================================================== */

/* ---- make U (rdi) and F (rdx) from state (rsi) ---- */
.Luf_entry0:
        movl    $0, %r15d
        jmp     .Luf_body
.Luf_entry1:
        movl    $1, %r15d
.Luf_body:
        movsd   8(%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%rsi), %xmm0
        mulsd   .Lc_half(%rip), %xmm0
        addsd   48(%rsi), %xmm0         /* E */

        movsd   (%rsi), %xmm1           /* rho */
        movsd   %xmm1, 0(%rdi)
        movapd  %xmm1, %xmm2
        mulsd   8(%rsi), %xmm2          /* rho u */
        movsd   %xmm2, 8(%rdi)
        movapd  %xmm1, %xmm3
        mulsd   16(%rsi), %xmm3
        movsd   %xmm3, 16(%rdi)
        movapd  %xmm1, %xmm4
        mulsd   24(%rsi), %xmm4
        movsd   %xmm4, 24(%rdi)
        movsd   %xmm0, 32(%rdi)

        movsd   %xmm2, 0(%rdx)
        movapd  %xmm2, %xmm5
        mulsd   8(%rsi), %xmm5
        addsd   32(%rsi), %xmm5
        movsd   %xmm5, 8(%rdx)
        movapd  %xmm2, %xmm5
        mulsd   16(%rsi), %xmm5
        movsd   %xmm5, 16(%rdx)
        movapd  %xmm2, %xmm5
        mulsd   24(%rsi), %xmm5
        movsd   %xmm5, 24(%rdx)
        movapd  %xmm0, %xmm5
        addsd   32(%rsi), %xmm5
        mulsd   8(%rsi), %xmm5
        movsd   %xmm5, 32(%rdx)

        testl   %r15d, %r15d
        jne     .Luf_ret1
        jmp     .Luf_ret0

/* ---- make U* (rdi) from state (rsi), U (rdx), S in xmm7 ---- */
.Lust_entry0:
        movl    $0, %r15d
        jmp     .Lust_body
.Lust_entry1:
        movl    $1, %r15d
.Lust_body:
        movapd  %xmm7, %xmm0
        subsd   8(%rsi), %xmm0          /* N */
        movapd  %xmm7, %xmm1
        subsd   S_QSTAR(%rbp), %xmm1    /* D */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* N/D */
        movsd   (%rsi), %xmm3
        mulsd   %xmm2, %xmm3            /* rho N/D */
        movsd   %xmm3, 0(%rdi)
        movapd  %xmm3, %xmm4
        mulsd   S_QSTAR(%rbp), %xmm4
        movsd   %xmm4, 8(%rdi)
        movapd  %xmm3, %xmm4
        mulsd   16(%rsi), %xmm4
        movsd   %xmm4, 16(%rdi)
        movapd  %xmm3, %xmm4
        mulsd   24(%rsi), %xmm4
        movsd   %xmm4, 24(%rdi)
        movsd   32(%rdx), %xmm4         /* E */
        mulsd   %xmm0, %xmm4            /* E N */
        movsd   S_PSTAR(%rbp), %xmm5
        mulsd   S_QSTAR(%rbp), %xmm5
        addsd   %xmm5, %xmm4
        movsd   32(%rsi), %xmm5
        mulsd   8(%rsi), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm1, %xmm4
        movsd   %xmm4, 32(%rdi)

        testl   %r15d, %r15d
        jne     .Lust_ret1
        jmp     .Lust_ret0

/* ==================================================================
 * Reconstruction of cell C = r12 -> RP (Q+), RM (Q-)
 * Selector in r14d: 0 -> .Lrecon_ret0, 1 -> .Lrecon_ret1
 * ================================================================== */
.Lrecon_entry0:
        movl    $0, %r14d
        jmp     .Lrecon_body
.Lrecon_entry1:
        movl    $1, %r14d
.Lrecon_body:
        /* rbx = &q[7*(C+3)] */
        movq    S_Q(%rbp), %rax
        leaq    3(%r12), %rcx
        imulq   $56, %rcx, %rcx
        addq    %rcx, %rax
        movq    %rax, %rbx

        /* ---------- flattening ---------- */
        movsd   88(%rbx), %xmm0         /* p_{C+1} = 56+32 */
        subsd   -24(%rbx), %xmm0        /* p_{C-1} = -56+32 */
        andpd   .Lc_absmask(%rip), %xmm0
        movapd  %xmm0, %xmm6            /* dp */

        movsd   144(%rbx), %xmm1        /* p_{C+2} = 112+32 */
        subsd   -80(%rbx), %xmm1        /* p_{C-2} = -112+32 */
        andpd   .Lc_absmask(%rip), %xmm1
        movsd   .Lc_eta(%rip), %xmm2
        maxsd   %xmm2, %xmm1
        movapd  %xmm6, %xmm3
        divsd   %xmm1, %xmm3            /* b */

        movsd   40(%rbx), %xmm4         /* gamma_C */
        mulsd   32(%rbx), %xmm4         /* * p_C */
        movapd  %xmm6, %xmm5
        divsd   %xmm4, %xmm5            /* Z */

        /* a = max(0, min(1, (0.85 - b)*10)) */
        movsd   .Lc_085(%rip), %xmm0
        subsd   %xmm3, %xmm0
        mulsd   .Lc_ten(%rip), %xmm0
        movsd   .Lc_one(%rip), %xmm1
        minsd   %xmm1, %xmm0
        pxor    %xmm2, %xmm2
        maxsd   %xmm2, %xmm0            /* a */

        movsd   64(%rbx), %xmm1         /* u_{C+1} = 56+8 */
        movsd   8(%rbx), %xmm2          /* u_C */
        ucomisd %xmm2, %xmm1
        jae     .Lflat_one
        movsd   .Lc_075(%rip), %xmm3
        subsd   %xmm5, %xmm3
        mulsd   .Lc_two(%rip), %xmm3
        movsd   .Lc_one(%rip), %xmm4
        minsd   %xmm4, %xmm3
        maxsd   %xmm0, %xmm3
        movsd   %xmm3, S_FC(%rbp)
        jmp     .Lflat_done
.Lflat_one:
        movsd   .Lc_one(%rip), %xmm3
        movsd   %xmm3, S_FC(%rbp)
.Lflat_done:

        /* ---------- per-variable WENO ---------- */
        xorl    %r13d, %r13d
.Lvar_loop:
        leaq    (%rbx,%r13,8), %rsi
        movsd   -112(%rsi), %xmm8       /* qm2 */
        movsd   -56(%rsi), %xmm9        /* qm1 */
        movsd   0(%rsi), %xmm10         /* q0  */
        movsd   56(%rsi), %xmm11        /* qp1 */
        movsd   112(%rsi), %xmm12       /* qp2 */

        /* beta1 */
        movapd  %xmm8, %xmm0
        movapd  %xmm9, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm10, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .Lc_13_12(%rip), %xmm0
        movapd  %xmm8, %xmm2
        movapd  %xmm9, %xmm3
        mulsd   .Lc_four(%rip), %xmm3
        subsd   %xmm3, %xmm2
        movapd  %xmm10, %xmm3
        mulsd   .Lc_three(%rip), %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .Lc_quarter(%rip), %xmm2
        addsd   %xmm2, %xmm0
        movapd  %xmm0, %xmm13           /* beta1 */

        /* beta2 */
        movapd  %xmm9, %xmm0
        movapd  %xmm10, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm11, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .Lc_13_12(%rip), %xmm0
        movapd  %xmm9, %xmm2
        subsd   %xmm11, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .Lc_quarter(%rip), %xmm2
        addsd   %xmm2, %xmm0
        movapd  %xmm0, %xmm14           /* beta2 */

        /* beta3 */
        movapd  %xmm10, %xmm0
        movapd  %xmm11, %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   %xmm12, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .Lc_13_12(%rip), %xmm0
        movapd  %xmm10, %xmm2
        mulsd   .Lc_three(%rip), %xmm2
        movapd  %xmm11, %xmm3
        mulsd   .Lc_four(%rip), %xmm3
        subsd   %xmm3, %xmm2
        addsd   %xmm12, %xmm2
        mulsd   %xmm2, %xmm2
        mulsd   .Lc_quarter(%rip), %xmm2
        addsd   %xmm2, %xmm0
        movapd  %xmm0, %xmm15           /* beta3 */

        /* tau5 = |beta1 - beta3| */
        movapd  %xmm13, %xmm0
        subsd   %xmm15, %xmm0
        andpd   .Lc_absmask(%rip), %xmm0
        movsd   %xmm0, S_TAU5(%rbp)

        /* r_k = 1 + tau5/(beta_k + 1e-36) : xmm1, xmm2, xmm3 */
        movsd   .Lc_eps36(%rip), %xmm7

        movapd  %xmm13, %xmm4
        addsd   %xmm7, %xmm4
        movapd  %xmm0, %xmm1
        divsd   %xmm4, %xmm1
        addsd   .Lc_one(%rip), %xmm1    /* r1 */

        movapd  %xmm14, %xmm4
        addsd   %xmm7, %xmm4
        movapd  %xmm0, %xmm2
        divsd   %xmm4, %xmm2
        addsd   .Lc_one(%rip), %xmm2    /* r2 */

        movapd  %xmm15, %xmm4
        addsd   %xmm7, %xmm4
        movapd  %xmm0, %xmm3
        divsd   %xmm4, %xmm3
        addsd   .Lc_one(%rip), %xmm3    /* r3 */

        /* ===== plus side ===== */
        movapd  %xmm1, %xmm4
        mulsd   .Lc_g01(%rip), %xmm4    /* 0.1 r1 */
        movapd  %xmm2, %xmm5
        mulsd   .Lc_g06(%rip), %xmm5    /* 0.6 r2 */
        movapd  %xmm3, %xmm6
        mulsd   .Lc_g03(%rip), %xmm6    /* 0.3 r3 */
        movapd  %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7
        divsd   %xmm7, %xmm4
        divsd   %xmm7, %xmm5
        divsd   %xmm7, %xmm6            /* omega+ */

        /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
        movapd  %xmm8, %xmm0
        mulsd   .Lc_1_3(%rip), %xmm0
        movapd  %xmm9, %xmm7
        mulsd   .Lc_7_6(%rip), %xmm7
        subsd   %xmm7, %xmm0
        movapd  %xmm10, %xmm7
        mulsd   .Lc_11_6(%rip), %xmm7
        addsd   %xmm7, %xmm0
        mulsd   %xmm4, %xmm0

        /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
        movapd  %xmm10, %xmm1
        mulsd   .Lc_5_6(%rip), %xmm1
        movapd  %xmm9, %xmm7
        mulsd   .Lc_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm1
        movapd  %xmm11, %xmm7
        mulsd   .Lc_1_3(%rip), %xmm7
        addsd   %xmm7, %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0

        /* P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2 */
        movapd  %xmm10, %xmm1
        mulsd   .Lc_1_3(%rip), %xmm1
        movapd  %xmm11, %xmm7
        mulsd   .Lc_5_6(%rip), %xmm7
        addsd   %xmm7, %xmm1
        movapd  %xmm12, %xmm7
        mulsd   .Lc_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm1
        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0            /* sum omega+ P */

        /* flatten: f*val + (1-f)*q0 */
        movsd   S_FC(%rbp), %xmm7
        mulsd   %xmm7, %xmm0
        movsd   .Lc_one(%rip), %xmm1
        subsd   %xmm7, %xmm1
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        leaq    S_RP(%rbp), %rax
        movsd   %xmm0, (%rax,%r13,8)

        /* ===== minus side ===== */
        /* recompute r_k fresh (registers were reused) */
        movsd   S_TAU5(%rbp), %xmm0
        movsd   .Lc_eps36(%rip), %xmm7

        movapd  %xmm13, %xmm4
        addsd   %xmm7, %xmm4
        movapd  %xmm0, %xmm1
        divsd   %xmm4, %xmm1
        addsd   .Lc_one(%rip), %xmm1    /* r1 */
        mulsd   .Lc_g03(%rip), %xmm1    /* 0.3 r1 */

        movapd  %xmm14, %xmm4
        addsd   %xmm7, %xmm4
        movapd  %xmm0, %xmm2
        divsd   %xmm4, %xmm2
        addsd   .Lc_one(%rip), %xmm2    /* r2 */
        mulsd   .Lc_g06(%rip), %xmm2    /* 0.6 r2 */

        movapd  %xmm15, %xmm4
        addsd   %xmm7, %xmm4
        movapd  %xmm0, %xmm3
        divsd   %xmm4, %xmm3
        addsd   .Lc_one(%rip), %xmm3    /* r3 */
        mulsd   .Lc_g01(%rip), %xmm3    /* 0.1 r3 */

        movapd  %xmm1, %xmm4
        movapd  %xmm2, %xmm5
        movapd  %xmm3, %xmm6
        movapd  %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7
        divsd   %xmm7, %xmm4
        divsd   %xmm7, %xmm5
        divsd   %xmm7, %xmm6            /* omega- */

        /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
        movapd  %xmm9, %xmm0
        mulsd   .Lc_5_6(%rip), %xmm0
        movapd  %xmm8, %xmm7
        mulsd   .Lc_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm0
        movapd  %xmm10, %xmm7
        mulsd   .Lc_1_3(%rip), %xmm7
        addsd   %xmm7, %xmm0
        mulsd   %xmm4, %xmm0

        /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
        movapd  %xmm9, %xmm1
        mulsd   .Lc_1_3(%rip), %xmm1
        movapd  %xmm10, %xmm7
        mulsd   .Lc_5_6(%rip), %xmm7
        addsd   %xmm7, %xmm1
        movapd  %xmm11, %xmm7
        mulsd   .Lc_1_6(%rip), %xmm7
        subsd   %xmm7, %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0

        /* M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2 */
        movapd  %xmm10, %xmm1
        mulsd   .Lc_11_6(%rip), %xmm1
        movapd  %xmm11, %xmm7
        mulsd   .Lc_7_6(%rip), %xmm7
        subsd   %xmm7, %xmm1
        movapd  %xmm12, %xmm7
        mulsd   .Lc_1_3(%rip), %xmm7
        addsd   %xmm7, %xmm1
        mulsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0            /* sum omega- M */

        movsd   S_FC(%rbp), %xmm7
        mulsd   %xmm7, %xmm0
        movsd   .Lc_one(%rip), %xmm1
        subsd   %xmm7, %xmm1
        mulsd   %xmm10, %xmm1
        addsd   %xmm1, %xmm0
        leaq    S_RM(%rbp), %rcx
        movsd   %xmm0, (%rcx,%r13,8)

        /* monotonicity: if (q+ - q0)*(q0 - q-) <= 0 -> both q0 */
        leaq    S_RP(%rbp), %rax
        movsd   (%rax,%r13,8), %xmm1
        subsd   %xmm10, %xmm1           /* q+ - q0 */
        movapd  %xmm10, %xmm2
        subsd   %xmm0, %xmm2            /* q0 - q- */
        mulsd   %xmm2, %xmm1
        pxor    %xmm3, %xmm3
        ucomisd %xmm3, %xmm1
        ja      .Lmono_ok
        movsd   %xmm10, (%rax,%r13,8)
        movsd   %xmm10, (%rcx,%r13,8)
.Lmono_ok:
        incl    %r13d
        cmpl    $7, %r13d
        jl      .Lvar_loop

        testl   %r14d, %r14d
        jne     .Lrecon_ret1
        jmp     .Lrecon_ret0

        .size ni_faceflux, .-ni_faceflux

/* ---------------- constants ---------------- */
        .section .rodata
        .align 16
.Lc_absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
.Lc_one:      .double 1.0
.Lc_half:     .double 0.5
.Lc_two:      .double 2.0
.Lc_three:    .double 3.0
.Lc_four:     .double 4.0
.Lc_ten:      .double 10.0
.Lc_quarter:  .double 0.25
.Lc_eta:      .double 1e-99
.Lc_eps36:    .double 1e-36
.Lc_085:      .double 0.85
.Lc_075:      .double 0.75
.Lc_g01:      .double 0.1
.Lc_g06:      .double 0.6
.Lc_g03:      .double 0.3
.Lc_1_3:      .double 0.33333333333333333333
.Lc_1_6:      .double 0.16666666666666666667
.Lc_5_6:      .double 0.83333333333333333333
.Lc_7_6:      .double 1.16666666666666666667
.Lc_11_6:     .double 1.83333333333333333333
.Lc_13_12:    .double 1.08333333333333333333

        .section .note.GNU-stack,"",@progbits
