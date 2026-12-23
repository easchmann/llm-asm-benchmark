/* spark_riemann: HLLC/HLLE Riemann solver
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n
 * rsi = qm
 * rdx = qp
 * rcx = shock
 * r8  = hybrid
 * xmm0 = tiny
 * r9  = flux
 *
 * AT&T syntax, GNU as, x86-64 System V.
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

/* ---- register / stack frame plan -------------------------------------
 *
 * Callee-saved used: rbx, rbp, r12, r13, r14, r15
 *
 *   rbx = face counter f
 *   rbp = n          (last face index)
 *   r12 = qp base pointer for current face (qp + 56*f)
 *   r13 = qm base pointer for current face (qm + 56*(f+1))
 *   r14 = shock pointer (shock + f)   -> shock[f], shock[f+1]
 *   r15 = flux pointer (flux + 40*f)
 *   r10 = hybrid
 *
 * Stack slots (rsp-relative), 8 bytes each:
 *    0  tiny
 *    8  rhoL   16 uL    24 vL    32 wL    40 pL   48 gL   56 reL
 *   64  rhoR   72 uR    80 vR    88 wR    96 pR  104 gR  112 reR
 *  120  SL    128 SR
 *  136  EL    144 ER
 *  152  FL0 160 FL1 168 FL2 176 FL3 184 FL4
 *  192  FR0 200 FR1 208 FR2 216 FR3 224 FR4
 *  232  UL0 240 UL1 248 UL2 256 UL3 264 UL4
 *  272  UR0 280 UR1 288 UR2 296 UR3 304 UR4
 *  312  scratch (qs)
 *  320  scratch (ps)
 *  328  scratch (S)
 *  336  scratch (d)
 *  frame size 352 (keeps 16-byte alignment pattern)
 */

#define TINY     0
#define RHOL     8
#define UL      16
#define VL      24
#define WL      32
#define PL      40
#define GL      48
#define REL     56
#define RHOR    64
#define UR      72
#define VR      80
#define WR      88
#define PR      96
#define GR     104
#define RER    112
#define SSL    120
#define SSR    128
#define EEL    136
#define EER    144
#define FL0    152
#define FR0    192
#define UL0    232
#define UR0    272
#define QS     312
#define PS     320
#define SSS    328
#define DD     336
#define FRAME  352

spark_riemann:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME, %rsp

        movq    %rdi, %rbp              /* n */
        movsd   %xmm0, TINY(%rsp)       /* tiny */
        movq    %r8,  %r10              /* hybrid */

        movq    %rdx, %r12              /* qp + 0   == qp of cell -1 */
        leaq    56(%rsi), %r13          /* qm + 56  == qm of cell 0  */
        movq    %rcx, %r14              /* &shock[0] */
        movq    %r9,  %r15              /* flux */

        xorq    %rbx, %rbx              /* f = 0 */

/* ===================================================================== */
.Lface_loop:

        /* ---- load left state (qp of cell f-1) ---- */
        movsd    0(%r12), %xmm1          /* rhoL */
        movsd    8(%r12), %xmm2          /* uL   */
        movsd   16(%r12), %xmm3          /* vL   */
        movsd   24(%r12), %xmm4          /* wL   */
        movsd   32(%r12), %xmm5          /* pL   */
        movsd   40(%r12), %xmm6          /* gL   */
        movsd   48(%r12), %xmm7          /* reL  */
        movsd   %xmm1, RHOL(%rsp)
        movsd   %xmm2, UL(%rsp)
        movsd   %xmm3, VL(%rsp)
        movsd   %xmm4, WL(%rsp)
        movsd   %xmm5, PL(%rsp)
        movsd   %xmm6, GL(%rsp)
        movsd   %xmm7, REL(%rsp)

        /* ---- load right state (qm of cell f) ---- */
        movsd    0(%r13), %xmm8          /* rhoR */
        movsd    8(%r13), %xmm9          /* uR   */
        movsd   16(%r13), %xmm10         /* vR   */
        movsd   24(%r13), %xmm11         /* wR   */
        movsd   32(%r13), %xmm12         /* pR   */
        movsd   40(%r13), %xmm13         /* gR   */
        movsd   48(%r13), %xmm14         /* reR  */
        movsd   %xmm8,  RHOR(%rsp)
        movsd   %xmm9,  UR(%rsp)
        movsd   %xmm10, VR(%rsp)
        movsd   %xmm11, WR(%rsp)
        movsd   %xmm12, PR(%rsp)
        movsd   %xmm13, GR(%rsp)
        movsd   %xmm14, RER(%rsp)

        /* ---- tiny test:  any of rhoL,rhoR,pL,pR in (0,tiny) ? ---- */
        movsd   TINY(%rsp), %xmm0

        /* rhoL */
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm1            /* rhoL > 0 ? */
        jbe     .Lchk2
        ucomisd %xmm1, %xmm0             /* tiny > rhoL ? */
        ja      .Lzero_flux
.Lchk2:
        /* rhoR */
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm8
        jbe     .Lchk3
        ucomisd %xmm8, %xmm0
        ja      .Lzero_flux
.Lchk3:
        /* pL */
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm5
        jbe     .Lchk4
        ucomisd %xmm5, %xmm0
        ja      .Lzero_flux
.Lchk4:
        /* pR */
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm12
        jbe     .Lno_zero
        ucomisd %xmm12, %xmm0
        ja      .Lzero_flux
.Lno_zero:

        /* ---- sound speeds ---- */
        movsd   %xmm6, %xmm0             /* gL */
        mulsd   %xmm5, %xmm0             /* gL*pL */
        divsd   %xmm1, %xmm0             /* /rhoL */
        sqrtsd  %xmm0, %xmm0             /* cL -> xmm0 */

        movsd   %xmm13, %xmm15           /* gR */
        mulsd   %xmm12, %xmm15           /* gR*pR */
        divsd   %xmm8,  %xmm15           /* /rhoR */
        sqrtsd  %xmm15, %xmm15           /* cR -> xmm15 */

        /* SL = min(uL-cL, uR-cR) */
        movsd   %xmm2,  %xmm6            /* uL  (gL no longer needed) */
        subsd   %xmm0,  %xmm6            /* uL-cL */
        movsd   %xmm9,  %xmm13           /* uR  (gR no longer needed) */
        subsd   %xmm15, %xmm13           /* uR-cR */
        minsd   %xmm13, %xmm6            /* SL */
        movsd   %xmm6, SSL(%rsp)

        /* SR = max(uL+cL, uR+cR) */
        movsd   %xmm2,  %xmm6
        addsd   %xmm0,  %xmm6            /* uL+cL */
        movsd   %xmm9,  %xmm13
        addsd   %xmm15, %xmm13           /* uR+cR */
        maxsd   %xmm13, %xmm6            /* SR */
        movsd   %xmm6, SSR(%rsp)

        /* ---- E, U, F for left side ---- */
        /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + reL */
        movsd   %xmm2, %xmm0
        mulsd   %xmm2, %xmm0             /* uL^2 */
        movsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm4, %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm0             /* q2 */
        mulsd   %xmm1, %xmm0             /* rhoL*q2 */
        mulsd   .Lhalf(%rip), %xmm0
        addsd   %xmm7, %xmm0             /* EL */
        movsd   %xmm0, EEL(%rsp)

        /* UL */
        movsd   %xmm1, UL0+0(%rsp)       /* rhoL */
        movsd   %xmm1, %xmm6
        mulsd   %xmm2, %xmm6             /* rhoL*uL = mL */
        movsd   %xmm6, UL0+8(%rsp)
        movsd   %xmm1, %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, UL0+16(%rsp)     /* rhoL*vL */
        movsd   %xmm1, %xmm13
        mulsd   %xmm4, %xmm13
        movsd   %xmm13, UL0+24(%rsp)     /* rhoL*wL */
        movsd   %xmm0, UL0+32(%rsp)      /* EL */

        /* FL */
        movsd   %xmm6, FL0+0(%rsp)       /* mL */
        movsd   %xmm6, %xmm13
        mulsd   %xmm2, %xmm13            /* mL*uL */
        addsd   %xmm5, %xmm13            /* + pL */
        movsd   %xmm13, FL0+8(%rsp)
        movsd   %xmm6, %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, FL0+16(%rsp)     /* mL*vL */
        movsd   %xmm6, %xmm13
        mulsd   %xmm4, %xmm13
        movsd   %xmm13, FL0+24(%rsp)     /* mL*wL */
        movsd   %xmm0, %xmm13
        addsd   %xmm5, %xmm13            /* EL+pL */
        mulsd   %xmm2, %xmm13            /* *uL */
        movsd   %xmm13, FL0+32(%rsp)

        /* ---- E, U, F for right side ---- */
        movsd   %xmm9, %xmm0
        mulsd   %xmm9, %xmm0
        movsd   %xmm10, %xmm6
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm0
        movsd   %xmm11, %xmm6
        mulsd   %xmm11, %xmm6
        addsd   %xmm6, %xmm0
        mulsd   %xmm8, %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   %xmm14, %xmm0            /* ER */
        movsd   %xmm0, EER(%rsp)

        movsd   %xmm8, UR0+0(%rsp)
        movsd   %xmm8, %xmm6
        mulsd   %xmm9, %xmm6             /* mR */
        movsd   %xmm6, UR0+8(%rsp)
        movsd   %xmm8, %xmm13
        mulsd   %xmm10, %xmm13
        movsd   %xmm13, UR0+16(%rsp)
        movsd   %xmm8, %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, UR0+24(%rsp)
        movsd   %xmm0, UR0+32(%rsp)

        movsd   %xmm6, FR0+0(%rsp)
        movsd   %xmm6, %xmm13
        mulsd   %xmm9, %xmm13
        addsd   %xmm12, %xmm13
        movsd   %xmm13, FR0+8(%rsp)
        movsd   %xmm6, %xmm13
        mulsd   %xmm10, %xmm13
        movsd   %xmm13, FR0+16(%rsp)
        movsd   %xmm6, %xmm13
        mulsd   %xmm11, %xmm13
        movsd   %xmm13, FR0+24(%rsp)
        movsd   %xmm0, %xmm13
        addsd   %xmm12, %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm13, FR0+32(%rsp)

        /* ---- choose solver ---- */
        testq   %r10, %r10
        je      .Lhllc
        cmpq    $0, 0(%r14)              /* shock[f] == shock of cell f-1 */
        jne     .Lhlle
        cmpq    $0, 8(%r14)              /* shock[f+1] == shock of cell f */
        jne     .Lhlle

/* ===================== HLLC ========================================== */
.Lhllc:
        movsd   SSL(%rsp), %xmm0         /* SL */
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm0             /* SL >= 0 ? */
        jae     .Lcopy_FL

        /* qs numerator / denominator */
        movsd   SSR(%rsp), %xmm1         /* SR */
        subsd   %xmm9,  %xmm1            /* SR-uR */
        movsd   %xmm0,  %xmm2
        subsd   UL(%rsp), %xmm2          /* SL-uL   (uL in stack; xmm2 was uL
                                            but has been reused: reload) */
        /* recompute cleanly */
        movsd   SSR(%rsp), %xmm1
        subsd   UR(%rsp), %xmm1          /* a = SR-uR */
        movsd   SSL(%rsp), %xmm2
        subsd   UL(%rsp), %xmm2          /* b = SL-uL */

        movsd   RHOR(%rsp), %xmm3
        mulsd   UR(%rsp), %xmm3          /* rhoR*uR */
        mulsd   %xmm1, %xmm3             /* rhoR*uR*a */
        movsd   RHOL(%rsp), %xmm4
        mulsd   UL(%rsp), %xmm4
        mulsd   %xmm2, %xmm4             /* rhoL*uL*b */
        subsd   %xmm4, %xmm3             /* num */
        addsd   PL(%rsp), %xmm3
        subsd   PR(%rsp), %xmm3          /* num += pL - pR */

        movsd   RHOR(%rsp), %xmm5
        mulsd   %xmm1, %xmm5             /* rhoR*a */
        movsd   RHOL(%rsp), %xmm6
        mulsd   %xmm2, %xmm6             /* rhoL*b */
        subsd   %xmm6, %xmm5             /* den */
        divsd   %xmm5, %xmm3             /* qs */
        movsd   %xmm3, QS(%rsp)

        /* ps = rhoL*(SL-uL)*(qs-uL) + pL   =  rhoL*b*(qs-uL) + pL */
        movsd   %xmm3, %xmm7
        subsd   UL(%rsp), %xmm7          /* qs-uL */
        mulsd   %xmm6, %xmm7             /* rhoL*b*(qs-uL) */
        addsd   PL(%rsp), %xmm7          /* ps */
        movsd   %xmm7, PS(%rsp)

        /* branch on qs / SR */
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm3             /* qs >= 0 ? */
        jae     .Lstar_left
        movsd   SSR(%rsp), %xmm1
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm1             /* SR >= 0 ? */
        jae     .Lstar_right
        jmp     .Lcopy_FR

.Lstar_left:
        /* K = L, S = SL */
        movsd   SSL(%rsp), %xmm1
        movsd   %xmm1, SSS(%rsp)
        leaq    RHOL(%rsp), %rax         /* state base: rho,u,v,w,p,... */
        leaq    EEL(%rsp),  %rdi         /* &E_K */
        leaq    UL0(%rsp),  %rsi         /* &U_K */
        leaq    FL0(%rsp),  %rdx         /* &F_K */
        jmp     .Lstar_common

.Lstar_right:
        movsd   SSR(%rsp), %xmm1
        movsd   %xmm1, SSS(%rsp)
        leaq    RHOR(%rsp), %rax
        leaq    EER(%rsp),  %rdi
        leaq    UR0(%rsp),  %rsi
        leaq    FR0(%rsp),  %rdx

.Lstar_common:
        /* d = S - qs */
        movsd   SSS(%rsp), %xmm1         /* S */
        movsd   QS(%rsp),  %xmm3         /* qs */
        movsd   %xmm1, %xmm2
        subsd   %xmm3, %xmm2             /* d */
        movsd   %xmm2, DD(%rsp)

        /* t = rho_K*(S-u_K)/d */
        movsd    0(%rax), %xmm4          /* rho_K */
        movsd   %xmm1, %xmm5
        subsd    8(%rax), %xmm5          /* S-u_K */
        mulsd   %xmm4, %xmm5             /* rho_K*(S-u_K) */
        divsd   %xmm2, %xmm5             /* t */

        /* Us0 = t */
        movsd   %xmm5, %xmm6
        /* F0 = F_K0 + S*(t - U_K0) */
        movsd   %xmm6, %xmm7
        subsd    0(%rsi), %xmm7
        mulsd   %xmm1, %xmm7
        addsd    0(%rdx), %xmm7
        movsd   %xmm7, 0(%r15)

        /* Us1 = t*qs */
        movsd   %xmm5, %xmm6
        mulsd   %xmm3, %xmm6
        subsd    8(%rsi), %xmm6
        mulsd   %xmm1, %xmm6
        addsd    8(%rdx), %xmm6
        movsd   %xmm6, 8(%r15)

        /* Us2 = rho_K*v_K*(S-u_K)/d = t*v_K */
        movsd   %xmm5, %xmm6
        mulsd   16(%rax), %xmm6
        subsd   16(%rsi), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   16(%rdx), %xmm6
        movsd   %xmm6, 16(%r15)

        /* Us3 = t*w_K */
        movsd   %xmm5, %xmm6
        mulsd   24(%rax), %xmm6
        subsd   24(%rsi), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   24(%rdx), %xmm6
        movsd   %xmm6, 24(%r15)

        /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
        movsd   %xmm1, %xmm6
        subsd    8(%rax), %xmm6          /* S-u_K */
        mulsd    0(%rdi), %xmm6          /* E_K*(S-u_K) */
        movsd   PS(%rsp), %xmm7
        mulsd   %xmm3, %xmm7             /* ps*qs */
        movsd   32(%rax), %xmm8          /* p_K */
        mulsd    8(%rax), %xmm8          /* p_K*u_K */
        subsd   %xmm8, %xmm7             /* ps*qs - p_K*u_K */
        addsd   %xmm7, %xmm6
        divsd   %xmm2, %xmm6             /* /d */
        subsd   32(%rsi), %xmm6          /* - U_K4 */
        mulsd   %xmm1, %xmm6             /* *S */
        addsd   32(%rdx), %xmm6
        movsd   %xmm6, 32(%r15)

        jmp     .Lnext_face

/* ===================== HLLE ========================================== */
.Lhlle:
        movsd   SSL(%rsp), %xmm0
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm0             /* SL > 0 ? */
        ja      .Lcopy_FL

        movsd   SSR(%rsp), %xmm1
        xorpd   %xmm6, %xmm6
        ucomisd %xmm1, %xmm6             /* 0 > SR  <=>  SR < 0 */
        ja      .Lcopy_FR

        /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
        movsd   %xmm1, %xmm2
        subsd   %xmm0, %xmm2             /* SR-SL */
        movsd   %xmm1, %xmm3
        mulsd   %xmm0, %xmm3             /* SR*SL */

        xorl    %eax, %eax
.Lhlle_comp:
        movsd   FL0(%rsp,%rax,8), %xmm4
        mulsd   %xmm1, %xmm4             /* SR*FL */
        movsd   FR0(%rsp,%rax,8), %xmm5
        mulsd   %xmm0, %xmm5             /* SL*FR */
        subsd   %xmm5, %xmm4
        movsd   UR0(%rsp,%rax,8), %xmm6
        subsd   UL0(%rsp,%rax,8), %xmm6  /* UR-UL */
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, (%r15,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      .Lhlle_comp
        jmp     .Lnext_face

/* ===================== simple copies ================================= */
.Lcopy_FL:
        movsd   FL0+0(%rsp),  %xmm0
        movsd   FL0+8(%rsp),  %xmm1
        movsd   FL0+16(%rsp), %xmm2
        movsd   FL0+24(%rsp), %xmm3
        movsd   FL0+32(%rsp), %xmm4
        movsd   %xmm0,  0(%r15)
        movsd   %xmm1,  8(%r15)
        movsd   %xmm2, 16(%r15)
        movsd   %xmm3, 24(%r15)
        movsd   %xmm4, 32(%r15)
        jmp     .Lnext_face

.Lcopy_FR:
        movsd   FR0+0(%rsp),  %xmm0
        movsd   FR0+8(%rsp),  %xmm1
        movsd   FR0+16(%rsp), %xmm2
        movsd   FR0+24(%rsp), %xmm3
        movsd   FR0+32(%rsp), %xmm4
        movsd   %xmm0,  0(%r15)
        movsd   %xmm1,  8(%r15)
        movsd   %xmm2, 16(%r15)
        movsd   %xmm3, 24(%r15)
        movsd   %xmm4, 32(%r15)
        jmp     .Lnext_face

.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0,  0(%r15)
        movsd   %xmm0,  8(%r15)
        movsd   %xmm0, 16(%r15)
        movsd   %xmm0, 24(%r15)
        movsd   %xmm0, 32(%r15)

/* ===================================================================== */
.Lnext_face:
        addq    $56, %r12
        addq    $56, %r13
        addq    $8,  %r14
        addq    $40, %r15
        incq    %rbx
        cmpq    %rbp, %rbx
        jle     .Lface_loop

        addq    $FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
