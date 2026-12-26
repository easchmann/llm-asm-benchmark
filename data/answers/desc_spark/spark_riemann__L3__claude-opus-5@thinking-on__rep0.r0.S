/* spark_riemann: HLLC/HLLE Riemann solver, x86-64 SysV, SSE2
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 *  rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *  xmm0 = tiny, r9 = flux
 */

        .section .rodata
        .align 8
.LChalf:
        .double 0.5

        .text

/* ---- stack frame layout (offsets from %rsp) ----------------------------
 * per-side block of 128 bytes:
 *    F_   +0 .. +32   physical flux (5 doubles)
 *    U_  +40 .. +72   conserved vector (5 doubles)
 *    RHO_ +80  density
 *    VU_  +88  u
 *    P_   +96  pressure
 *    VV_ +104  v
 *    VW_ +112  w
 *    E_  +120  total energy
 * left block at LB = 0, right block at RB = 128
 * SLo = 256, SRo = 264
 */
        .equ F_,    0
        .equ U_,    40
        .equ RHO_,  80
        .equ VU_,   88
        .equ P_,    96
        .equ VV_,   104
        .equ VW_,   112
        .equ E_,    120
        .equ LB,    0
        .equ RB,    128
        .equ SLo,   256
        .equ SRo,   264

/* build one side's derived quantities.
 *   \base : LB or RB
 *   \ptr  : register holding pointer to the 7 doubles of that state
 * on exit: xmm5 = u - a , xmm6 = u + a
 * clobbers xmm0-xmm14 (xmm15 = tiny is preserved)
 */
        .macro STATE base, ptr
        movsd     (\ptr), %xmm8          /* rho   */
        movsd    8(\ptr), %xmm9          /* u     */
        movsd   16(\ptr), %xmm10         /* v     */
        movsd   24(\ptr), %xmm11         /* w     */
        movsd   32(\ptr), %xmm12         /* p     */
        movsd   40(\ptr), %xmm13         /* gamma */
        movsd   48(\ptr), %xmm14         /* eint  */

        /* sound speed a = sqrt(g*p/rho) */
        mulsd   %xmm12, %xmm13
        divsd   %xmm8,  %xmm13
        sqrtsd  %xmm13, %xmm13

        /* E = 0.5*rho*(u*u+v*v+w*w) + eint */
        movapd  %xmm9,  %xmm0
        mulsd   %xmm0,  %xmm0
        movapd  %xmm10, %xmm1
        mulsd   %xmm1,  %xmm1
        addsd   %xmm1,  %xmm0
        movapd  %xmm11, %xmm1
        mulsd   %xmm1,  %xmm1
        addsd   %xmm1,  %xmm0
        mulsd   %xmm8,  %xmm0
        mulsd   .LChalf(%rip), %xmm0
        addsd   %xmm14, %xmm0            /* E */

        movsd   %xmm8,  \base+RHO_(%rsp)
        movsd   %xmm9,  \base+VU_(%rsp)
        movsd   %xmm12, \base+P_(%rsp)
        movsd   %xmm10, \base+VV_(%rsp)
        movsd   %xmm11, \base+VW_(%rsp)
        movsd   %xmm0,  \base+E_(%rsp)

        /* conserved vector */
        movsd   %xmm8,  \base+U_+0(%rsp)
        movapd  %xmm8,  %xmm1
        mulsd   %xmm9,  %xmm1            /* rho*u */
        movsd   %xmm1,  \base+U_+8(%rsp)
        movsd   %xmm1,  \base+F_+0(%rsp)
        movapd  %xmm8,  %xmm2
        mulsd   %xmm10, %xmm2
        movsd   %xmm2,  \base+U_+16(%rsp)
        movapd  %xmm8,  %xmm3
        mulsd   %xmm11, %xmm3
        movsd   %xmm3,  \base+U_+24(%rsp)
        movsd   %xmm0,  \base+U_+32(%rsp)

        /* physical flux */
        movapd  %xmm1,  %xmm4
        mulsd   %xmm9,  %xmm4
        addsd   %xmm12, %xmm4
        movsd   %xmm4,  \base+F_+8(%rsp)
        movapd  %xmm1,  %xmm4
        mulsd   %xmm10, %xmm4
        movsd   %xmm4,  \base+F_+16(%rsp)
        movapd  %xmm1,  %xmm4
        mulsd   %xmm11, %xmm4
        movsd   %xmm4,  \base+F_+24(%rsp)
        movapd  %xmm0,  %xmm4
        addsd   %xmm12, %xmm4
        mulsd   %xmm9,  %xmm4
        movsd   %xmm4,  \base+F_+32(%rsp)

        /* u-a , u+a */
        movapd  %xmm9,  %xmm5
        subsd   %xmm13, %xmm5
        movapd  %xmm9,  %xmm6
        addsd   %xmm13, %xmm6
        .endm

        .globl spark_riemann
        .type  spark_riemann, @function
spark_riemann:
        sub     $328, %rsp                /* keeps %rsp 16-byte aligned */

        movapd  %xmm0, %xmm15             /* tiny */
        lea     56(%rsi), %rsi            /* qm + 7 : right state of face 0 */
        lea     1(%rdi), %r10             /* n+1 faces */

.Lloop:
        /* ---------- positivity / tiny check ---------- */
        xorpd   %xmm1, %xmm1
        movsd     (%rdx), %xmm0           /* rhoL */
        comisd  %xmm1, %xmm0
        jbe     1f
        comisd  %xmm15, %xmm0
        jb      .Lzero
1:
        movsd   32(%rdx), %xmm0           /* pL */
        comisd  %xmm1, %xmm0
        jbe     1f
        comisd  %xmm15, %xmm0
        jb      .Lzero
1:
        movsd     (%rsi), %xmm0           /* rhoR */
        comisd  %xmm1, %xmm0
        jbe     1f
        comisd  %xmm15, %xmm0
        jb      .Lzero
1:
        movsd   32(%rsi), %xmm0           /* pR */
        comisd  %xmm1, %xmm0
        jbe     1f
        comisd  %xmm15, %xmm0
        jb      .Lzero
1:
        /* ---------- both states ---------- */
        STATE   LB, %rdx
        movsd   %xmm5, SLo(%rsp)
        movsd   %xmm6, SRo(%rsp)

        STATE   RB, %rsi
        minsd   SLo(%rsp), %xmm5
        maxsd   SRo(%rsp), %xmm6
        movsd   %xmm5, SLo(%rsp)
        movsd   %xmm6, SRo(%rsp)

        /* ---------- solver selection ---------- */
        test    %r8, %r8
        jz      .Lhllc
        mov      (%rcx), %rax
        or      8(%rcx), %rax
        jz      .Lhllc

/* ================= HLLE ================= */
        xorpd   %xmm1, %xmm1
        movsd   SLo(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        ja      .Luse_left                /* SL > 0 */
        movsd   SRo(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Luse_right               /* SR < 0 */

        movsd   SRo(%rsp), %xmm2          /* SR */
        movsd   SLo(%rsp), %xmm3          /* SL */
        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4              /* SR-SL */
        movapd  %xmm2, %xmm5
        mulsd   %xmm3, %xmm5              /* SR*SL */
        xor     %eax, %eax
.Lhlle_loop:
        movsd   LB+F_(%rsp,%rax,8), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   RB+F_(%rsp,%rax,8), %xmm1
        mulsd   %xmm3, %xmm1
        subsd   %xmm1, %xmm0
        movsd   RB+U_(%rsp,%rax,8), %xmm1
        subsd   LB+U_(%rsp,%rax,8), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%r9,%rax,8)
        inc     %rax
        cmp     $5, %rax
        jb      .Lhlle_loop
        jmp     .Lnext

/* ================= HLLC ================= */
.Lhllc:
        xorpd   %xmm1, %xmm1
        movsd   SLo(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Luse_left                /* SL >= 0 */

        movsd   SLo(%rsp), %xmm7          /* SL */
        movsd   SRo(%rsp), %xmm8          /* SR */

        movapd  %xmm7, %xmm0
        subsd   LB+VU_(%rsp), %xmm0       /* dL = SL-uL */
        movapd  %xmm8, %xmm1
        subsd   RB+VU_(%rsp), %xmm1       /* dR = SR-uR */

        /* numerator */
        movsd   RB+RHO_(%rsp), %xmm2
        mulsd   RB+VU_(%rsp),  %xmm2
        mulsd   %xmm1, %xmm2              /* rhoR*uR*dR */
        movsd   LB+RHO_(%rsp), %xmm3
        mulsd   LB+VU_(%rsp),  %xmm3
        mulsd   %xmm0, %xmm3              /* rhoL*uL*dL */
        subsd   %xmm3, %xmm2
        addsd   LB+P_(%rsp), %xmm2
        subsd   RB+P_(%rsp), %xmm2        /* num */

        /* denominator */
        movsd   RB+RHO_(%rsp), %xmm4
        mulsd   %xmm1, %xmm4              /* rhoR*dR */
        movsd   LB+RHO_(%rsp), %xmm5
        mulsd   %xmm0, %xmm5              /* rhoL*dL */
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm2              /* qs */

        /* ps = rhoL*dL*(qs-uL) + pL */
        movapd  %xmm2, %xmm6
        subsd   LB+VU_(%rsp), %xmm6
        mulsd   %xmm5, %xmm6
        addsd   LB+P_(%rsp), %xmm6        /* ps */

        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm2
        jae     .Lstar_left               /* qs >= 0 */
        comisd  %xmm0, %xmm8
        jb      .Luse_right               /* SR < 0 */
        lea     RB(%rsp), %r11
        movapd  %xmm8, %xmm9              /* S = SR */
        jmp     .Lstar
.Lstar_left:
        lea     LB(%rsp), %r11
        movapd  %xmm7, %xmm9              /* S = SL */
.Lstar:
        /* xmm9 = S, xmm2 = qs, xmm6 = ps, r11 = side block */
        movapd  %xmm9, %xmm0
        subsd   %xmm2, %xmm0              /* S-qs */
        movapd  %xmm9, %xmm1
        subsd   VU_(%r11), %xmm1
        divsd   %xmm0, %xmm1              /* r = (S-u)/(S-qs) */

        movapd  %xmm6, %xmm3
        mulsd   %xmm2, %xmm3              /* ps*qs */
        movsd   P_(%r11), %xmm4
        mulsd   VU_(%r11), %xmm4          /* p*u */
        subsd   %xmm4, %xmm3
        divsd   %xmm0, %xmm3              /* (ps*qs - p*u)/(S-qs) */

        movsd   RHO_(%r11), %xmm10
        mulsd   %xmm1, %xmm10             /* rho*r      */
        movapd  %xmm10, %xmm11
        mulsd   %xmm2, %xmm11             /* rho*r*qs   */
        movsd   RHO_(%r11), %xmm12
        mulsd   VV_(%r11), %xmm12
        mulsd   %xmm1, %xmm12             /* rho*v*r    */
        movsd   RHO_(%r11), %xmm13
        mulsd   VW_(%r11), %xmm13
        mulsd   %xmm1, %xmm13             /* rho*w*r    */
        movsd   E_(%r11), %xmm14
        mulsd   %xmm1, %xmm14
        addsd   %xmm3, %xmm14             /* E*r + ...  */

        subsd   U_+0(%r11), %xmm10
        mulsd   %xmm9, %xmm10
        addsd   F_+0(%r11), %xmm10
        movsd   %xmm10, 0(%r9)
        subsd   U_+8(%r11), %xmm11
        mulsd   %xmm9, %xmm11
        addsd   F_+8(%r11), %xmm11
        movsd   %xmm11, 8(%r9)
        subsd   U_+16(%r11), %xmm12
        mulsd   %xmm9, %xmm12
        addsd   F_+16(%r11), %xmm12
        movsd   %xmm12, 16(%r9)
        subsd   U_+24(%r11), %xmm13
        mulsd   %xmm9, %xmm13
        addsd   F_+24(%r11), %xmm13
        movsd   %xmm13, 24(%r9)
        subsd   U_+32(%r11), %xmm14
        mulsd   %xmm9, %xmm14
        addsd   F_+32(%r11), %xmm14
        movsd   %xmm14, 32(%r9)
        jmp     .Lnext

/* ---------- plain copies ---------- */
.Luse_left:
        mov     LB+F_+0(%rsp), %rax
        mov     %rax, 0(%r9)
        mov     LB+F_+8(%rsp), %rax
        mov     %rax, 8(%r9)
        mov     LB+F_+16(%rsp), %rax
        mov     %rax, 16(%r9)
        mov     LB+F_+24(%rsp), %rax
        mov     %rax, 24(%r9)
        mov     LB+F_+32(%rsp), %rax
        mov     %rax, 32(%r9)
        jmp     .Lnext

.Luse_right:
        mov     RB+F_+0(%rsp), %rax
        mov     %rax, 0(%r9)
        mov     RB+F_+8(%rsp), %rax
        mov     %rax, 8(%r9)
        mov     RB+F_+16(%rsp), %rax
        mov     %rax, 16(%r9)
        mov     RB+F_+24(%rsp), %rax
        mov     %rax, 24(%r9)
        mov     RB+F_+32(%rsp), %rax
        mov     %rax, 32(%r9)
        jmp     .Lnext

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r9)
        movsd   %xmm0, 8(%r9)
        movsd   %xmm0, 16(%r9)
        movsd   %xmm0, 24(%r9)
        movsd   %xmm0, 32(%r9)

.Lnext:
        add     $56, %rdx
        add     $56, %rsi
        add     $8,  %rcx
        add     $40, %r9
        dec     %r10
        jnz     .Lloop

        add     $328, %rsp
        ret
        .size spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
