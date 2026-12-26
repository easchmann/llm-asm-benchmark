/* spark_riemann: HLLC/HLLE Riemann solver for SPARK-like scheme
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV x86-64 calling convention:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */

    .text
    .section .rodata
    .align 8
.Lconst_half:
    .double 0.5
.Lconst_one:
    .double 1.0

    .text
    .globl spark_riemann
    .type spark_riemann,@function

/* Stack frame layout (after prologue), relative to our working rsp base (call it FB):
 * We keep a fixed block of scratch for the per-face computation.
 * Saved args block (16-byte aligned at bottom, allocated once):
 *   [FB+0]   n
 *   [FB+8]   qm
 *   [FB+16]  qp
 *   [FB+24]  shock
 *   [FB+32]  hybrid
 *   [FB+40]  tiny
 *   [FB+48]  flux
 *   [FB+56]  f (loop counter)
 * Scratch block for per-face data starts at FB+64:
 *   rhoL,uL,vL,wL,pL,gamL   : +64 .. +104  (6 doubles)
 *   rhoR,uR,vR,wR,pR,gamR   : +112 .. +152 (6 doubles)
 *   csL,csR                 : +160,+168
 *   SL,SR                    : +176,+184
 *   EL,ER                    : +192,+200
 *   UL[5]                    : +208 .. +240
 *   UR[5]                    : +248 .. +280
 *   FL[5]                    : +288 .. +320
 *   FR[5]                    : +328 .. +360
 *   qs,ps                    : +368,+376
 *   scratch misc             : +384 .. +416
 * total scratch size: 416 -> round up to 432 (16-aligned including base block of 64)
 * Full frame size = 64 + 432 = 496, round to 496 (multiple of 16) -> use 496
 */

.set FB_N,      0
.set FB_QM,     8
.set FB_QP,     16
.set FB_SHOCK,  24
.set FB_HYBRID, 32
.set FB_TINY,   40
.set FB_FLUX,   48
.set FB_F,      56

.set SC,        64    /* scratch base */
.set L_RHO,     SC+0
.set L_U,       SC+8
.set L_V,       SC+16
.set L_W,       SC+24
.set L_P,       SC+32
.set L_GAM,     SC+40
.set R_RHO,     SC+48
.set R_U,       SC+56
.set R_V,       SC+64
.set R_W,       SC+72
.set R_P,       SC+80
.set R_GAM,     SC+88
.set S_CSL,     SC+96
.set S_CSR,     SC+104
.set S_SL,      SC+112
.set S_SR,      SC+120
.set S_EL,      SC+128
.set S_ER,      SC+136
.set UL0,       SC+144
.set UL1,       SC+152
.set UL2,       SC+160
.set UL3,       SC+168
.set UL4,       SC+176
.set UR0,       SC+184
.set UR1,       SC+192
.set UR2,       SC+200
.set UR3,       SC+208
.set UR4,       SC+216
.set FL0,       SC+224
.set FL1,       SC+232
.set FL2,       SC+240
.set FL3,       SC+248
.set FL4,       SC+256
.set FR0,       SC+264
.set FR1,       SC+272
.set FR2,       SC+280
.set FR3,       SC+288
.set FR4,       SC+296
.set S_QS,      SC+304
.set S_PS,      SC+312
.set S_S,       SC+320   /* chosen wave speed S for HLLC star */
.set FRAME_SZ,  352      /* SC(64) + 320 header, round up */

spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* allocate frame; keep 16-byte alignment: we pushed 6*8=48 bytes + return addr(8) = 56,
       so rsp is currently misaligned by 8 relative to entry (entry rsp was 16-aligned before call,
       after call push makes it 8 off, then our 6 pushes keep it 8 off). Use a size that is
       a multiple of 16 plus 8 to restore 16-alignment for internal calls (we don't call anything,
       but keep it clean). */
    sub $FRAME_SZ, %rsp

    movq %rdi, FB_N(%rsp)
    movq %rsi, FB_QM(%rsp)
    movq %rdx, FB_QP(%rsp)
    movq %rcx, FB_SHOCK(%rsp)
    movq %r8,  FB_HYBRID(%rsp)
    movsd %xmm0, FB_TINY(%rsp)
    movq %r9,  FB_FLUX(%rsp)
    movq $0, FB_F(%rsp)

.Lloop:
    movq FB_F(%rsp), %r12
    movq FB_N(%rsp), %rax
    cmpq %rax, %r12
    jg .Ldone

    movq FB_QM(%rsp), %rsi
    movq FB_QP(%rsp), %rdx

    /* left state ptr = qp + 7*f*8 ; right state ptr = qm + 7*(f+1)*8 */
    movq %r12, %rax
    imulq $7, %rax
    leaq (%rdx,%rax,8), %rbx   /* left ptr */

    leaq 1(%r12), %rax
    imulq $7, %rax
    leaq (%rsi,%rax,8), %r15  /* right ptr */

    /* load left state into scratch */
    movsd 0(%rbx), %xmm0
    movsd %xmm0, L_RHO(%rsp)
    movsd 8(%rbx), %xmm0
    movsd %xmm0, L_U(%rsp)
    movsd 16(%rbx), %xmm0
    movsd %xmm0, L_V(%rsp)
    movsd 24(%rbx), %xmm0
    movsd %xmm0, L_W(%rsp)
    movsd 32(%rbx), %xmm0
    movsd %xmm0, L_P(%rsp)
    movsd 40(%rbx), %xmm0
    movsd %xmm0, L_GAM(%rsp)

    /* load right state */
    movsd 0(%r15), %xmm0
    movsd %xmm0, R_RHO(%rsp)
    movsd 8(%r15), %xmm0
    movsd %xmm0, R_U(%rsp)
    movsd 16(%r15), %xmm0
    movsd %xmm0, R_V(%rsp)
    movsd 24(%r15), %xmm0
    movsd %xmm0, R_W(%rsp)
    movsd 32(%r15), %xmm0
    movsd %xmm0, R_P(%rsp)
    movsd 40(%r15), %xmm0
    movsd %xmm0, R_GAM(%rsp)

    /* flux pointer for this face */
    movq FB_FLUX(%rsp), %r9
    movq %r12, %rax
    imulq $5, %rax
    leaq (%r9,%rax,8), %r14    /* r14 = &flux[5*f]; keep across this iteration */

    /* --- tiny checks --- */
    movsd FB_TINY(%rsp), %xmm15
    xorpd %xmm14, %xmm14
    xorq %r11, %r11

    movsd L_RHO(%rsp), %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_rhoL
    comisd %xmm15, %xmm13
    jae .Lskip_rhoL
    movq $1, %r11
.Lskip_rhoL:
    movsd R_RHO(%rsp), %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_rhoR
    comisd %xmm15, %xmm13
    jae .Lskip_rhoR
    movq $1, %r11
.Lskip_rhoR:
    movsd L_P(%rsp), %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_pL
    comisd %xmm15, %xmm13
    jae .Lskip_pL
    movq $1, %r11
.Lskip_pL:
    movsd R_P(%rsp), %xmm13
    comisd %xmm14, %xmm13
    jbe .Lskip_pR
    comisd %xmm15, %xmm13
    jae .Lskip_pR
    movq $1, %r11
.Lskip_pR:

    cmpq $1, %r11
    je .Lzero_flux

    /* --- sound speeds --- */
    movsd L_GAM(%rsp), %xmm0
    mulsd L_P(%rsp), %xmm0
    divsd L_RHO(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, S_CSL(%rsp)

    movsd R_GAM(%rsp), %xmm0
    mulsd R_P(%rsp), %xmm0
    divsd R_RHO(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, S_CSR(%rsp)

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd L_U(%rsp), %xmm0
    subsd S_CSL(%rsp), %xmm0      /* uL-csL */
    movsd R_U(%rsp), %xmm1
    subsd S_CSR(%rsp), %xmm1      /* uR-csR */
    minsd %xmm1, %xmm0
    movsd %xmm0, S_SL(%rsp)

    movsd L_U(%rsp), %xmm0
    addsd S_CSL(%rsp), %xmm0
    movsd R_U(%rsp), %xmm1
    addsd S_CSR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, S_SR(%rsp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + pL/(gamL-1) */
    movsd L_U(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd L_V(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd L_W(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd L_RHO(%rsp), %xmm0
    movsd .Lconst_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd L_P(%rsp), %xmm2
    movsd L_GAM(%rsp), %xmm3
    movsd .Lconst_one(%rip), %xmm4
    subsd %xmm4, %xmm3            /* gamL-1 */
    divsd %xmm3, %xmm2            /* eintL */
    addsd %xmm2, %xmm0
    movsd %xmm0, S_EL(%rsp)

    movsd R_U(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd R_V(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd R_W(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd R_RHO(%rsp), %xmm0
    movsd .Lconst_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd R_P(%rsp), %xmm2
    movsd R_GAM(%rsp), %xmm3
    movsd .Lconst_one(%rip), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, S_ER(%rsp)

    /* conserved L */
    movsd L_RHO(%rsp), %xmm0
    movsd %xmm0, UL0(%rsp)
    movsd L_U(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UL1(%rsp)
    movsd L_V(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UL2(%rsp)
    movsd L_W(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UL3(%rsp)
    movsd S_EL(%rsp), %xmm1
    movsd %xmm1, UL4(%rsp)

    /* conserved R */
    movsd R_RHO(%rsp), %xmm0
    movsd %xmm0, UR0(%rsp)
    movsd R_U(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UR1(%rsp)
    movsd R_V(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UR2(%rsp)
    movsd R_W(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UR3(%rsp)
    movsd S_ER(%rsp), %xmm1
    movsd %xmm1, UR4(%rsp)

    /* physical flux L */
    movsd L_RHO(%rsp), %xmm0
    movsd L_U(%rsp), %xmm1
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5          /* rhoL*uL */
    movsd %xmm5, FL0(%rsp)
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6          /* rhoL*uL*uL */
    addsd L_P(%rsp), %xmm6
    movsd %xmm6, FL1(%rsp)
    movsd %xmm5, %xmm6
    mulsd L_V(%rsp), %xmm6
    movsd %xmm6, FL2(%rsp)
    movsd %xmm5, %xmm6
    mulsd L_W(%rsp), %xmm6
    movsd %xmm6, FL3(%rsp)
    movsd S_EL(%rsp), %xmm6
    addsd L_P(%rsp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, FL4(%rsp)

    /* physical flux R */
    movsd R_RHO(%rsp), %xmm0
    movsd R_U(%rsp), %xmm1
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, FR0(%rsp)
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd R_P(%rsp), %xmm6
    movsd %xmm6, FR1(%rsp)
    movsd %xmm5, %xmm6
    mulsd R_V(%rsp), %xmm6
    movsd %xmm6, FR2(%rsp)
    movsd %xmm5, %xmm6
    mulsd R_W(%rsp), %xmm6
    movsd %xmm6, FR3(%rsp)
    movsd S_ER(%rsp), %xmm6
    addsd R_P(%rsp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, FR4(%rsp)

    /* decide HLLE vs HLLC */
    movq FB_HYBRID(%rsp), %rax
    testq %rax, %rax
    jz .Lhllc

    movq FB_SHOCK(%rsp), %rcx
    movq %r12, %rax             /* f */
    movq (%rcx,%rax,8), %r8     /* shock[f] = cell f-1 */
    leaq 1(%r12), %rax
    movq (%rcx,%rax,8), %rax
    orq %rax, %r8
    testq %r8, %r8
    jz .Lhllc

    /* ---- HLLE branch ---- */
    movsd S_SL(%rsp), %xmm10
    movsd S_SR(%rsp), %xmm11
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm10
    ja .Lhlle_left
    comisd %xmm9, %xmm11
    jb .Lhlle_right

    movsd %xmm11, %xmm12        /* SR */
    movsd %xmm10, %xmm13        /* SL */
    movsd %xmm12, %xmm14
    subsd %xmm13, %xmm14        /* SR-SL */
    xorq %r13, %r13
.Lhlle_mid_loop:
    movsd FL0(%rsp,%r13,8), %xmm0
    movsd FR0(%rsp,%r13,8), %xmm1
    movsd UL0(%rsp,%r13,8), %xmm2
    movsd UR0(%rsp,%r13,8), %xmm3
    mulsd %xmm12, %xmm0
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    subsd %xmm2, %xmm3
    mulsd %xmm12, %xmm3
    mulsd %xmm13, %xmm3
    addsd %xmm3, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, (%r14,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhlle_mid_loop
    jmp .Lnext

.Lhlle_left:
    xorq %r13, %r13
.Lhlle_left_copy:
    movsd FL0(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%r14,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhlle_left_copy
    jmp .Lnext

.Lhlle_right:
    xorq %r13, %r13
.Lhlle_right_copy:
    movsd FR0(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%r14,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhlle_right_copy
    jmp .Lnext

.Lhllc:
    movsd S_SL(%rsp), %xmm10
    movsd S_SR(%rsp), %xmm11
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm10
    jae .Lhllc_left_copy2

    /* compute qs */
    movsd R_RHO(%rsp), %xmm0
    movsd R_U(%rsp), %xmm1
    movsd %xmm11, %xmm2
    subsd %xmm1, %xmm2          /* SR-uR */
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3          /* rhoR*uR*(SR-uR) */

    movsd L_RHO(%rsp), %xmm4
    movsd L_U(%rsp), %xmm5
    movsd %xmm10, %xmm6
    subsd %xmm5, %xmm6          /* SL-uL */
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7          /* rhoL*uL*(SL-uL) */

    subsd %xmm7, %xmm3
    addsd L_P(%rsp), %xmm3
    subsd R_P(%rsp), %xmm3       /* numerator */

    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13          /* rhoR*(SR-uR) */
    movsd %xmm4, %xmm14
    mulsd %xmm6, %xmm14          /* rhoL*(SL-uL) */
    subsd %xmm14, %xmm13         /* denom */

    movsd %xmm3, %xmm15
    divsd %xmm13, %xmm15         /* qs */
    movsd %xmm15, S_QS(%rsp)

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd %xmm15, %xmm0
    subsd %xmm5, %xmm0           /* qs-uL */
    mulsd %xmm14, %xmm0          /* rhoL*(SL-uL)*(qs-uL) */
    addsd L_P(%rsp), %xmm0
    movsd %xmm0, S_PS(%rsp)

    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    jae .Lhllc_star_left

    comisd %xmm1, %xmm11
    jb .Lhllc_right_copy2
    jmp .Lhllc_star_right

.Lhllc_left_copy2:
    xorq %r13, %r13
.Lhllc_left_loop2:
    movsd FL0(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%r14,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhllc_left_loop2
    jmp .Lnext

.Lhllc_right_copy2:
    xorq %r13, %r13
.Lhllc_right_loop2:
    movsd FR0(%rsp,%r13,8), %xmm0
    movsd %xmm0, (%r14,%r13,8)
    incq %r13
    cmpq $5, %r13
    jl .Lhllc_right_loop2
    jmp .Lnext

.Lhllc_star_left:
    /* S = SL */
    movsd S_SL(%rsp), %xmm7      /* S */
    movsd S_QS(%rsp), %xmm8      /* qs */
    movsd L_U(%rsp), %xmm1       /* u */
    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9           /* S-u */
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10          /* S-qs */
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11         /* r */

    movsd L_RHO(%rsp), %xmm2
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12         /* star0 = rho*r */
    movsd %xmm12, %xmm13
    mulsd %xmm8, %xmm13          /* star1 = rho*r*qs */
    movsd L_V(%rsp), %xmm3
    movsd %xmm2, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm11, %xmm14         /* star2 */
    movsd L_W(%rsp), %xmm4
    movsd %xmm2, %xmm15
    mulsd %xmm4, %xmm15
    mulsd %xmm11, %xmm15         /* star3 */

    movsd S_PS(%rsp), %xmm0
    mulsd %xmm8, %xmm0           /* ps*qs */
    movsd L_P(%rsp), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6           /* p*u */
    subsd %xmm6, %xmm0           /* ps*qs - p*u */
    divsd %xmm10, %xmm0
    movsd S_EL(%rsp), %xmm6
    mulsd %xmm11, %xmm6          /* E*r */
    addsd %xmm6, %xmm0           /* star4 */

    /* flux = FL + S*(star - UL) */
    movsd FL0(%rsp), %xmm1
    subsd UL0(%rsp), %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, (%r14)

    movsd FL1(%rsp), %xmm1
    subsd UL1(%rsp), %xmm13
    mulsd %xmm7, %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 8(%r14)

    movsd FL2(%rsp), %xmm1
    subsd UL2(%rsp), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm14, 16(%r14)

    movsd FL3(%rsp), %xmm1
    subsd UL3(%rsp), %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm1, %xmm15
    movsd %xmm15, 24(%r14)

    movsd FL4(%rsp), %xmm1
    subsd UL4(%rsp), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r14)

    jmp .Lnext

.Lhllc_star_right:
    /* S = SR */
    movsd S_SR(%rsp), %xmm7      /* S */
    movsd S_QS(%rsp), %xmm8      /* qs */
    movsd R_U(%rsp), %xmm1       /* u */
    movsd %xmm7, %xmm9
    subsd %xmm1, %xmm9           /* S-u */
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10          /* S-qs */
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11         /* r */

    movsd R_RHO(%rsp), %xmm2
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12         /* star0 */
    movsd %xmm12, %xmm13
    mulsd %xmm8, %xmm13          /* star1 */
    movsd R_V(%rsp), %xmm3
    movsd %xmm2, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm11, %xmm14         /* star2 */
    movsd R_W(%rsp), %xmm4
    movsd %xmm2, %xmm15
    mulsd %xmm4, %xmm15
    mulsd %xmm11, %xmm15         /* star3 */

    movsd S_PS(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd R_P(%rsp), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm0
    divsd %xmm10, %xmm0
    movsd S_ER(%rsp), %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm6, %xmm0           /* star4 */

    movsd FR0(%rsp), %xmm1
    subsd UR0(%rsp), %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, (%r14)

    movsd FR1(%rsp), %xmm1
    subsd UR1(%rsp), %xmm13
    mulsd %xmm7, %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 8(%r14)

    movsd FR2(%rsp), %xmm1
    subsd UR2(%rsp), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm14, 16(%r14)

    movsd FR3(%rsp), %xmm1
    subsd UR3(%rsp), %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm1, %xmm15
    movsd %xmm15, 24(%r14)

    movsd FR4(%rsp), %xmm1
    subsd UR4(%rsp), %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r14)

    jmp .Lnext

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)

.Lnext:
    movq FB_F(%rsp), %r12
    incq %r12
    movq %r12, FB_F(%rsp)
    jmp .Lloop

.Ldone:
    add $FRAME_SZ, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_riemann, .-spark_riemann
