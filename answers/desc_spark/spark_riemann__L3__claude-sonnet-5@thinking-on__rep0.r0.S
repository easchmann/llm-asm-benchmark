/* spark_riemann: HLLC/HLLE Riemann solver, x86-64 SysV, AT&T syntax */

        .section .rodata
        .align 8
half_const:
        .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function

/* stack scratch layout (relative to rsp after prologue) */
.equ O_RHOL,    0
.equ O_UL,      8
.equ O_VL,      16
.equ O_WL,      24
.equ O_PL,      32
.equ O_GAMMAL,  40
.equ O_EL,      48
.equ O_RHOR,    56
.equ O_UR,      64
.equ O_VR,      72
.equ O_WR,      80
.equ O_PR,      88
.equ O_GAMMAR,  96
.equ O_ER,      104
.equ O_ELTOT,   112
.equ O_ERTOT,   120
.equ O_FL0,     128
.equ O_FL1,     136
.equ O_FL2,     144
.equ O_FL3,     152
.equ O_FL4,     160
.equ O_FR0,     168
.equ O_FR1,     176
.equ O_FR2,     184
.equ O_FR3,     192
.equ O_FR4,     200
.equ O_UL0,     208
.equ O_UL1,     216
.equ O_UL2,     224
.equ O_UL3,     232
.equ O_UL4,     240
.equ O_UR0,     248
.equ O_UR1,     256
.equ O_UR2,     264
.equ O_UR3,     272
.equ O_UR4,     280
.equ O_SL,      288
.equ O_SR,      296
.equ O_CSL,     304
.equ O_CSR,     312
.equ O_QS,      320
.equ O_PS,      328
.equ O_SRMUR,   336
.equ O_SLMUL,   344
.equ O_STMP,    352
.equ O_SMQS,    360
.equ O_RFAC,    368
.equ O_TINY,    376
.equ O_USTAR0,  384
.equ FRAME_SIZE,392

/*
 * rdi = n
 * rsi = qm
 * rdx = qp
 * rcx = shock
 * r8  = hybrid
 * xmm0 = tiny
 * r9  = flux
 */
spark_riemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME_SIZE, %rsp

        movq    %rsi, %r12      /* qm */
        movq    %rdx, %r13      /* qp */
        movq    %rcx, %r14      /* shock */
        movq    %r8,  %rbx      /* hybrid */
        movq    %r9,  %r15      /* flux */
        movq    %rdi, %r11      /* n */

        movsd   %xmm0, O_TINY(%rsp)

        xorq    %r10, %r10      /* f = 0 */

.Lloop:
        cmpq    %r11, %r10
        jg      .Ldone

        imulq   $56, %r10, %rax
        leaq    (%r13,%rax), %rsi       /* left state ptr (qp + f*56) */
        leaq    56(%r12,%rax), %rdx     /* right state ptr (qm + f*56 + 56) */

        imulq   $8, %r10, %rax
        leaq    (%r14,%rax), %rcx       /* shock-left addr (shock+f*8) */

        imulq   $40, %r10, %rax
        leaq    (%r15,%rax), %rdi       /* flux dest addr */

        /* load left state */
        movsd   0(%rsi), %xmm0
        movsd   %xmm0, O_RHOL(%rsp)
        movsd   8(%rsi), %xmm0
        movsd   %xmm0, O_UL(%rsp)
        movsd   16(%rsi), %xmm0
        movsd   %xmm0, O_VL(%rsp)
        movsd   24(%rsi), %xmm0
        movsd   %xmm0, O_WL(%rsp)
        movsd   32(%rsi), %xmm0
        movsd   %xmm0, O_PL(%rsp)
        movsd   40(%rsi), %xmm0
        movsd   %xmm0, O_GAMMAL(%rsp)
        movsd   48(%rsi), %xmm0
        movsd   %xmm0, O_EL(%rsp)

        /* load right state */
        movsd   0(%rdx), %xmm0
        movsd   %xmm0, O_RHOR(%rsp)
        movsd   8(%rdx), %xmm0
        movsd   %xmm0, O_UR(%rsp)
        movsd   16(%rdx), %xmm0
        movsd   %xmm0, O_VR(%rsp)
        movsd   24(%rdx), %xmm0
        movsd   %xmm0, O_WR(%rsp)
        movsd   32(%rdx), %xmm0
        movsd   %xmm0, O_PR(%rsp)
        movsd   40(%rdx), %xmm0
        movsd   %xmm0, O_GAMMAR(%rsp)
        movsd   48(%rdx), %xmm0
        movsd   %xmm0, O_ER(%rsp)

        /* tiny checks: any of rhoL,rhoR,pL,pR in (0,tiny) -> zero flux */
        movsd   O_RHOL(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jbe     .Lchk_rhoR
        comisd  O_TINY(%rsp), %xmm0
        jae     .Lchk_rhoR
        jmp     .Lzeroflux
.Lchk_rhoR:
        movsd   O_RHOR(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jbe     .Lchk_pL
        comisd  O_TINY(%rsp), %xmm0
        jae     .Lchk_pL
        jmp     .Lzeroflux
.Lchk_pL:
        movsd   O_PL(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jbe     .Lchk_pR
        comisd  O_TINY(%rsp), %xmm0
        jae     .Lchk_pR
        jmp     .Lzeroflux
.Lchk_pR:
        movsd   O_PR(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jbe     .Lmaincomp
        comisd  O_TINY(%rsp), %xmm0
        jae     .Lmaincomp
        jmp     .Lzeroflux

.Lmaincomp:
        /* csL = sqrt(gammaL*pL/rhoL) */
        movsd   O_GAMMAL(%rsp), %xmm0
        mulsd   O_PL(%rsp), %xmm0
        divsd   O_RHOL(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, O_CSL(%rsp)

        /* csR */
        movsd   O_GAMMAR(%rsp), %xmm0
        mulsd   O_PR(%rsp), %xmm0
        divsd   O_RHOR(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, O_CSR(%rsp)

        /* EL */
        movsd   O_UL(%rsp), %xmm0
        mulsd   O_UL(%rsp), %xmm0
        movsd   O_VL(%rsp), %xmm1
        mulsd   O_VL(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   O_WL(%rsp), %xmm1
        mulsd   O_WL(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   O_RHOL(%rsp), %xmm0
        mulsd   half_const(%rip), %xmm0
        addsd   O_EL(%rsp), %xmm0
        movsd   %xmm0, O_ELTOT(%rsp)

        /* ER */
        movsd   O_UR(%rsp), %xmm0
        mulsd   O_UR(%rsp), %xmm0
        movsd   O_VR(%rsp), %xmm1
        mulsd   O_VR(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   O_WR(%rsp), %xmm1
        mulsd   O_WR(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   O_RHOR(%rsp), %xmm0
        mulsd   half_const(%rip), %xmm0
        addsd   O_ER(%rsp), %xmm0
        movsd   %xmm0, O_ERTOT(%rsp)

        /* UL */
        movsd   O_RHOL(%rsp), %xmm0
        movsd   %xmm0, O_UL0(%rsp)
        mulsd   O_UL(%rsp), %xmm0
        movsd   %xmm0, O_UL1(%rsp)
        movsd   O_RHOL(%rsp), %xmm0
        mulsd   O_VL(%rsp), %xmm0
        movsd   %xmm0, O_UL2(%rsp)
        movsd   O_RHOL(%rsp), %xmm0
        mulsd   O_WL(%rsp), %xmm0
        movsd   %xmm0, O_UL3(%rsp)
        movsd   O_ELTOT(%rsp), %xmm0
        movsd   %xmm0, O_UL4(%rsp)

        /* UR */
        movsd   O_RHOR(%rsp), %xmm0
        movsd   %xmm0, O_UR0(%rsp)
        mulsd   O_UR(%rsp), %xmm0
        movsd   %xmm0, O_UR1(%rsp)
        movsd   O_RHOR(%rsp), %xmm0
        mulsd   O_VR(%rsp), %xmm0
        movsd   %xmm0, O_UR2(%rsp)
        movsd   O_RHOR(%rsp), %xmm0
        mulsd   O_WR(%rsp), %xmm0
        movsd   %xmm0, O_UR3(%rsp)
        movsd   O_ERTOT(%rsp), %xmm0
        movsd   %xmm0, O_UR4(%rsp)

        /* FL */
        movsd   O_UL1(%rsp), %xmm0
        movsd   %xmm0, O_FL0(%rsp)
        movsd   O_UL1(%rsp), %xmm0
        mulsd   O_UL(%rsp), %xmm0
        addsd   O_PL(%rsp), %xmm0
        movsd   %xmm0, O_FL1(%rsp)
        movsd   O_UL1(%rsp), %xmm0
        mulsd   O_VL(%rsp), %xmm0
        movsd   %xmm0, O_FL2(%rsp)
        movsd   O_UL1(%rsp), %xmm0
        mulsd   O_WL(%rsp), %xmm0
        movsd   %xmm0, O_FL3(%rsp)
        movsd   O_ELTOT(%rsp), %xmm0
        addsd   O_PL(%rsp), %xmm0
        mulsd   O_UL(%rsp), %xmm0
        movsd   %xmm0, O_FL4(%rsp)

        /* FR */
        movsd   O_UR1(%rsp), %xmm0
        movsd   %xmm0, O_FR0(%rsp)
        movsd   O_UR1(%rsp), %xmm0
        mulsd   O_UR(%rsp), %xmm0
        addsd   O_PR(%rsp), %xmm0
        movsd   %xmm0, O_FR1(%rsp)
        movsd   O_UR1(%rsp), %xmm0
        mulsd   O_VR(%rsp), %xmm0
        movsd   %xmm0, O_FR2(%rsp)
        movsd   O_UR1(%rsp), %xmm0
        mulsd   O_WR(%rsp), %xmm0
        movsd   %xmm0, O_FR3(%rsp)
        movsd   O_ERTOT(%rsp), %xmm0
        addsd   O_PR(%rsp), %xmm0
        mulsd   O_UR(%rsp), %xmm0
        movsd   %xmm0, O_FR4(%rsp)

        /* SL = min(uL-csL, uR-csR) */
        movsd   O_UL(%rsp), %xmm0
        subsd   O_CSL(%rsp), %xmm0
        movsd   O_UR(%rsp), %xmm1
        subsd   O_CSR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, O_SL(%rsp)

        /* SR = max(uL+csL, uR+csR) */
        movsd   O_UL(%rsp), %xmm0
        addsd   O_CSL(%rsp), %xmm0
        movsd   O_UR(%rsp), %xmm1
        addsd   O_CSR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, O_SR(%rsp)

        testq   %rbx, %rbx
        jz      .Lhllc
        movq    (%rcx), %r8
        orq     8(%rcx), %r8
        jz      .Lhllc

        /* ---- HLLE ---- */
        xorpd   %xmm1, %xmm1
        movsd   O_SL(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        ja      .Lcopy_FL

        xorpd   %xmm1, %xmm1
        movsd   O_SR(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lcopy_FR

        movsd   O_SR(%rsp), %xmm0
        mulsd   O_SL(%rsp), %xmm0
        movsd   %xmm0, O_QS(%rsp)       /* SR*SL */
        movsd   O_SR(%rsp), %xmm0
        subsd   O_SL(%rsp), %xmm0
        movsd   %xmm0, O_PS(%rsp)       /* SR-SL */

        movsd   O_SR(%rsp), %xmm0
        mulsd   O_FL0(%rsp), %xmm0
        movsd   O_SL(%rsp), %xmm1
        mulsd   O_FR0(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   O_UR0(%rsp), %xmm1
        subsd   O_UL0(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   O_PS(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)

        movsd   O_SR(%rsp), %xmm0
        mulsd   O_FL1(%rsp), %xmm0
        movsd   O_SL(%rsp), %xmm1
        mulsd   O_FR1(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   O_UR1(%rsp), %xmm1
        subsd   O_UL1(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   O_PS(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)

        movsd   O_SR(%rsp), %xmm0
        mulsd   O_FL2(%rsp), %xmm0
        movsd   O_SL(%rsp), %xmm1
        mulsd   O_FR2(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   O_UR2(%rsp), %xmm1
        subsd   O_UL2(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   O_PS(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)

        movsd   O_SR(%rsp), %xmm0
        mulsd   O_FL3(%rsp), %xmm0
        movsd   O_SL(%rsp), %xmm1
        mulsd   O_FR3(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   O_UR3(%rsp), %xmm1
        subsd   O_UL3(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   O_PS(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)

        movsd   O_SR(%rsp), %xmm0
        mulsd   O_FL4(%rsp), %xmm0
        movsd   O_SL(%rsp), %xmm1
        mulsd   O_FR4(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   O_UR4(%rsp), %xmm1
        subsd   O_UL4(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        divsd   O_PS(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)

        jmp     .Lcontinue

.Lhllc:
        xorpd   %xmm2, %xmm2
        movsd   O_SL(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jae     .Lcopy_FL

        movsd   O_SR(%rsp), %xmm0
        subsd   O_UR(%rsp), %xmm0
        movsd   %xmm0, O_SRMUR(%rsp)
        movsd   O_SL(%rsp), %xmm0
        subsd   O_UL(%rsp), %xmm0
        movsd   %xmm0, O_SLMUL(%rsp)

        movsd   O_RHOR(%rsp), %xmm0
        mulsd   O_UR(%rsp), %xmm0
        mulsd   O_SRMUR(%rsp), %xmm0
        movsd   O_RHOL(%rsp), %xmm1
        mulsd   O_UL(%rsp), %xmm1
        mulsd   O_SLMUL(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        addsd   O_PL(%rsp), %xmm0
        subsd   O_PR(%rsp), %xmm0

        movsd   O_RHOR(%rsp), %xmm1
        mulsd   O_SRMUR(%rsp), %xmm1
        movsd   O_RHOL(%rsp), %xmm2
        mulsd   O_SLMUL(%rsp), %xmm2
        subsd   %xmm2, %xmm1

        divsd   %xmm1, %xmm0
        movsd   %xmm0, O_QS(%rsp)

        movsd   O_RHOL(%rsp), %xmm0
        mulsd   O_SLMUL(%rsp), %xmm0
        movsd   O_QS(%rsp), %xmm1
        subsd   O_UL(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   O_PL(%rsp), %xmm0
        movsd   %xmm0, O_PS(%rsp)

        xorpd   %xmm2, %xmm2
        movsd   O_QS(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jae     .Lside_left

        xorpd   %xmm2, %xmm2
        movsd   O_SR(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jb      .Lcopy_FR

        jmp     .Lside_right

.Lcopy_FL:
        movsd   O_FL0(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   O_FL1(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   O_FL2(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   O_FL3(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   O_FL4(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        jmp     .Lcontinue

.Lcopy_FR:
        movsd   O_FR0(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   O_FR1(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   O_FR2(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   O_FR3(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   O_FR4(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)
        jmp     .Lcontinue

.Lside_left:
        movsd   O_SL(%rsp), %xmm0
        movsd   %xmm0, O_STMP(%rsp)
        movsd   O_STMP(%rsp), %xmm0
        subsd   O_QS(%rsp), %xmm0
        movsd   %xmm0, O_SMQS(%rsp)
        movsd   O_STMP(%rsp), %xmm0
        subsd   O_UL(%rsp), %xmm0
        divsd   O_SMQS(%rsp), %xmm0
        movsd   %xmm0, O_RFAC(%rsp)

        movsd   O_RHOL(%rsp), %xmm0
        mulsd   O_RFAC(%rsp), %xmm0
        movsd   %xmm0, O_USTAR0(%rsp)

        movsd   O_USTAR0(%rsp), %xmm1
        subsd   O_UL0(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FL0(%rsp), %xmm1
        movsd   %xmm1, 0(%rdi)

        movsd   O_USTAR0(%rsp), %xmm0
        mulsd   O_QS(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        subsd   O_UL1(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FL1(%rsp), %xmm1
        movsd   %xmm1, 8(%rdi)

        movsd   O_VL(%rsp), %xmm0
        mulsd   O_USTAR0(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        subsd   O_UL2(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FL2(%rsp), %xmm1
        movsd   %xmm1, 16(%rdi)

        movsd   O_WL(%rsp), %xmm0
        mulsd   O_USTAR0(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        subsd   O_UL3(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FL3(%rsp), %xmm1
        movsd   %xmm1, 24(%rdi)

        movsd   O_ELTOT(%rsp), %xmm0
        mulsd   O_RFAC(%rsp), %xmm0
        movsd   O_PS(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        movsd   O_PL(%rsp), %xmm2
        mulsd   O_UL(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   O_SMQS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        subsd   O_UL4(%rsp), %xmm0
        mulsd   O_STMP(%rsp), %xmm0
        addsd   O_FL4(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)

        jmp     .Lcontinue

.Lside_right:
        movsd   O_SR(%rsp), %xmm0
        movsd   %xmm0, O_STMP(%rsp)
        movsd   O_STMP(%rsp), %xmm0
        subsd   O_QS(%rsp), %xmm0
        movsd   %xmm0, O_SMQS(%rsp)
        movsd   O_STMP(%rsp), %xmm0
        subsd   O_UR(%rsp), %xmm0
        divsd   O_SMQS(%rsp), %xmm0
        movsd   %xmm0, O_RFAC(%rsp)

        movsd   O_RHOR(%rsp), %xmm0
        mulsd   O_RFAC(%rsp), %xmm0
        movsd   %xmm0, O_USTAR0(%rsp)

        movsd   O_USTAR0(%rsp), %xmm1
        subsd   O_UR0(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FR0(%rsp), %xmm1
        movsd   %xmm1, 0(%rdi)

        movsd   O_USTAR0(%rsp), %xmm0
        mulsd   O_QS(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        subsd   O_UR1(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FR1(%rsp), %xmm1
        movsd   %xmm1, 8(%rdi)

        movsd   O_VR(%rsp), %xmm0
        mulsd   O_USTAR0(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        subsd   O_UR2(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FR2(%rsp), %xmm1
        movsd   %xmm1, 16(%rdi)

        movsd   O_WR(%rsp), %xmm0
        mulsd   O_USTAR0(%rsp), %xmm0
        movsd   %xmm0, %xmm1
        subsd   O_UR3(%rsp), %xmm1
        mulsd   O_STMP(%rsp), %xmm1
        addsd   O_FR3(%rsp), %xmm1
        movsd   %xmm1, 24(%rdi)

        movsd   O_ERTOT(%rsp), %xmm0
        mulsd   O_RFAC(%rsp), %xmm0
        movsd   O_PS(%rsp), %xmm1
        mulsd   O_QS(%rsp), %xmm1
        movsd   O_PR(%rsp), %xmm2
        mulsd   O_UR(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   O_SMQS(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        subsd   O_UR4(%rsp), %xmm0
        mulsd   O_STMP(%rsp), %xmm0
        addsd   O_FR4(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)

        jmp     .Lcontinue

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   %xmm0, 8(%rdi)
        movsd   %xmm0, 16(%rdi)
        movsd   %xmm0, 24(%rdi)
        movsd   %xmm0, 32(%rdi)

.Lcontinue:
        incq    %r10
        jmp     .Lloop

.Ldone:
        addq    $FRAME_SIZE, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size spark_riemann, .-spark_riemann
