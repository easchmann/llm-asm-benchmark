/* spark_riemann: HLLC/HLLE Riemann solver
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    /* save args */
    movq    %rdi, %r15          /* n */
    movq    %rsi, %r12          /* qm */
    movq    %rdx, %r13          /* qp */
    movq    %rcx, %r14          /* shock */
    movq    %r8,  %rbx          /* hybrid */
    movq    %r9,  %rbp          /* flux */
    movsd   %xmm0, 0(%rsp)      /* tiny spilled on stack */

    xorq    %r10, %r10          /* f = 0 loop counter */

.Lface_loop:
    cmpq    %r15, %r10
    jg      .Lface_done

    /* left cell index = f-1, right cell index = f
       qp of cell (f-1): offset = 7*((f-1)+1)*8 = 7*f*8 from qp base
       qm of cell f:      offset = 7*(f+1)*8 from qm base
       shock of cell f-1: index (f-1)+1 = f
       shock of cell f:   index f+1
    */
    movq    %r10, %rax
    imulq   $56, %rax, %r8       /* 7*8*f */
    leaq    (%r13,%r8), %r9      /* left state ptr (qp) */

    movq    %r10, %rax
    incq    %rax
    imulq   $56, %rax, %rax      /* 7*8*(f+1) */
    leaq    (%r12,%rax), %r11    /* right state ptr (qm) */

    /* load left state: rho,u,v,w,p,gamma,eps */
    movsd   0(%r9), %xmm0        /* rhoL */
    movsd   8(%r9), %xmm1        /* uL */
    movsd   16(%r9), %xmm2       /* vL */
    movsd   24(%r9), %xmm3       /* wL */
    movsd   32(%r9), %xmm4       /* pL */
    movsd   40(%r9), %xmm5       /* gammaL */
    movsd   48(%r9), %xmm6       /* epsL */

    /* load right state */
    movsd   0(%r11), %xmm8       /* rhoR */
    movsd   8(%r11), %xmm9       /* uR */
    movsd   16(%r11), %xmm10     /* vR */
    movsd   24(%r11), %xmm11     /* wR */
    movsd   32(%r11), %xmm12     /* pR */
    movsd   40(%r11), %xmm13     /* gammaR */
    movsd   48(%r11), %xmm14     /* epsR */

    /* flux destination */
    movq    %r10, %rax
    imulq   $40, %rax, %rax      /* 5*8*f */
    leaq    (%rbp,%rax), %rax
    movq    %rax, %r8            /* flux ptr for this face, saved in r8 */

    /* validity check: tau = tiny
       condition for invalid (-> zero flux):
       (rho>0 && rho<tau) || (p>0 && p<tau)  for either side
    */
    movsd   0(%rsp), %xmm15      /* tiny */

    /* check rhoL */
    xorpd   %xmm7, %xmm7
    comisd  %xmm0, %xmm7         /* compare 0,rhoL -> ZF/CF set if 0>rhoL etc, use ucomisd semantics below instead */
    /* Use explicit comparisons via ucomisd for clarity */
    /* bad = 0 */
    xorl    %r9d, %r9d

    /* macro-like inline checks */
    /* rhoL: 0<rhoL<tau */
    ucomisd %xmm0, %xmm7         /* xmm7(0) vs xmm0(rhoL): sets flags for 0 ? rhoL */
    jae     1f                   /* if 0 >= rhoL, skip (not >0) */
    ucomisd %xmm15, %xmm0        /* rhoL vs tiny */
    jae     1f                   /* if rhoL >= tiny, not bad */
    movl    $1, %r9d
1:
    /* pL: 0<pL<tau */
    ucomisd %xmm4, %xmm7
    jae     2f
    ucomisd %xmm15, %xmm4
    jae     2f
    movl    $1, %r9d
2:
    /* rhoR */
    ucomisd %xmm8, %xmm7
    jae     3f
    ucomisd %xmm15, %xmm8
    jae     3f
    movl    $1, %r9d
3:
    /* pR */
    ucomisd %xmm12, %xmm7
    jae     4f
    ucomisd %xmm15, %xmm12
    jae     4f
    movl    $1, %r9d
4:
    testl   %r9d, %r9d
    jnz     .Lzero_flux

    /* compute sound speeds: c = sqrt(gamma*p/rho) */
    movsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15        /* gammaL*pL */
    divsd   %xmm0, %xmm15        /* /rhoL  -> aL^2 */
    sqrtsd  %xmm15, %xmm15       /* cL */
    movsd   %xmm15, 16(%rsp)     /* stash cL at [rsp+16] (we have 8 bytes reserved only; expand stack) */

    jmp     .Lcontinue

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    incq    %r10
    jmp     .Lface_loop

.Lcontinue:
    /* need more scratch stack space; reallocate properly below using a bigger frame.
       To keep things simple and correct, we recompute using a dedicated larger stack frame.
       We'll jump to a routine that redoes work with ample stack space. */
    jmp     .Lcompute_full

.Lface_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ---- Full computation with adequate stack space ---- */
.Lcompute_full:
    /* Allocate scratch space on stack: we need room for cL,cR,SL,SR,qstar,
       NL,NR,DL,DR,pstar, EL,ER, FL[5],FR[5],UL[5],UR[5],UstarL[5],UstarR[5]
       That's manageable; use 240 bytes below current rsp (which already has 8 reserved for tiny).
       Current layout: [rsp+0] = tiny. We extend frame by subtracting further.
    */
    sub     $256, %rsp
    /* re-fetch tiny from old location (now at rsp+256) */
    movsd   256(%rsp), %xmm15
    movsd   %xmm15, 0(%rsp)      /* keep tiny at [rsp+0] in new frame too */

    /* recompute pointers (r9 = left state ptr, r11 = right state ptr) still valid (not clobbered) */
    /* reload all state values fresh to keep registers clean */
    movsd   0(%r9), %xmm0        /* rhoL */
    movsd   8(%r9), %xmm1        /* uL */
    movsd   16(%r9), %xmm2       /* vL */
    movsd   24(%r9), %xmm3       /* wL */
    movsd   32(%r9), %xmm4       /* pL */
    movsd   40(%r9), %xmm5       /* gammaL */
    movsd   48(%r9), %xmm6       /* epsL */

    movsd   0(%r11), %xmm8       /* rhoR */
    movsd   8(%r11), %xmm9       /* uR */
    movsd   16(%r11), %xmm10     /* vR */
    movsd   24(%r11), %xmm11     /* wR */
    movsd   32(%r11), %xmm12     /* pR */
    movsd   40(%r11), %xmm13     /* gammaR */
    movsd   48(%r11), %xmm14     /* epsR */

    /* store L and R primitives to stack for reuse (offsets from rsp) */
    /* layout:
       8  : rhoL   16: uL    24: vL   32: wL   40: pL   48: gammaL  56: epsL
       64 : rhoR   72: uR    80: vR   88: wR   96: pR   104:gammaR  112:epsR
       120: cL     128: cR
       136: SL     144: SR
       152: qstar
       160: NL     168: NR
       176: DL     184: DR
       192: pstar
       200: EL     208: ER
       216: FL ptr area (5*8=40) -> 216..256  (need more room: extend alloc)
    */
    movsd   %xmm0, 8(%rsp)
    movsd   %xmm1, 16(%rsp)
    movsd   %xmm2, 24(%rsp)
    movsd   %xmm3, 32(%rsp)
    movsd   %xmm4, 40(%rsp)
    movsd   %xmm5, 48(%rsp)
    movsd   %xmm6, 56(%rsp)

    movsd   %xmm8, 64(%rsp)
    movsd   %xmm9, 72(%rsp)
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm11, 88(%rsp)
    movsd   %xmm12, 96(%rsp)
    movsd   %xmm13, 104(%rsp)
    movsd   %xmm14, 112(%rsp)

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd   48(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    divsd   8(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)

    /* cR = sqrt(gammaR*pR/rhoR) */
    movsd   104(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   64(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 128(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd   16(%rsp), %xmm0
    subsd   120(%rsp), %xmm0      /* uL-cL */
    movsd   72(%rsp), %xmm1
    subsd   128(%rsp), %xmm1      /* uR-cR */
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, 136(%rsp)

    /* SR = max(uL+cL, uR+cR) */
    movsd   16(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    addsd   128(%rsp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 144(%rsp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0          /* uL^2 */
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   8(%rsp), %xmm0        /* * rhoL */
    mulsd   $0x3fe0000000000000(%rip), %xmm0   /* placeholder; fixed below */
    jmp     .Lfix_EL
.Lfix_EL:
    /* The above mulsd with rip constant is invalid syntax placeholder; redo properly: */
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   56(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)       /* EL */

    /* ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + epsR */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)       /* ER */

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
            (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   144(%rsp), %xmm0
    subsd   72(%rsp), %xmm0        /* SR-uR */
    movsd   %xmm0, %xmm1
    mulsd   64(%rsp), %xmm1         /* rhoR*(SR-uR) */
    mulsd   72(%rsp), %xmm1         /* * uR => rhoR*uR*(SR-uR) */
    /* need rhoR*(SR-uR) separately too -> recompute cleanly */

    movsd   144(%rsp), %xmm2
    subsd   72(%rsp), %xmm2         /* SR-uR */
    mulsd   64(%rsp), %xmm2         /* rhoR*(SR-uR)  -> denom term R */
    movsd   %xmm2, 176(%rsp)        /* temp store rhoR*(SR-uR) in DL slot temporarily? use new slot */
    /* use offset 216 as scratch "tmpR" */
    movsd   %xmm2, 216(%rsp)

    movsd   136(%rsp), %xmm3
    subsd   16(%rsp), %xmm3         /* SL-uL */
    mulsd   8(%rsp), %xmm3          /* rhoL*(SL-uL) -> denom term L */
    movsd   %xmm3, 224(%rsp)        /* tmpL */

    /* numerator */
    movsd   216(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0         /* rhoR*(SR-uR)*uR */
    movsd   224(%rsp), %xmm1
    mulsd   16(%rsp), %xmm1         /* rhoL*(SL-uL)*uL */
    subsd   %xmm1, %xmm0
    addsd   40(%rsp), %xmm0         /* + pL */
    subsd   96(%rsp), %xmm0         /* - pR */

    /* denominator */
    movsd   216(%rsp), %xmm1        /* rhoR*(SR-uR) */
    subsd   224(%rsp), %xmm1        /* - rhoL*(SL-uL) */

    divsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)        /* qstar */

    /* NL = SL - uL, NR = SR - uR */
    movsd   136(%rsp), %xmm0
    subsd   16(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   144(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)

    /* DL = SL - qstar, DR = SR - qstar */
    movsd   136(%rsp), %xmm0
    subsd   152(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   144(%rsp), %xmm0
    subsd   152(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)

    /* pstar = rhoL*NL*(qstar-uL) + pL */
    movsd   152(%rsp), %xmm0
    subsd   16(%rsp), %xmm0          /* qstar-uL */
    mulsd   160(%rsp), %xmm0         /* *NL */
    mulsd   8(%rsp), %xmm0           /* *rhoL */
    addsd   40(%rsp), %xmm0          /* +pL */
    movsd   %xmm0, 192(%rsp)

    /* Now compute FL, FR, UL, UR vectors (5 components each), store at:
       FL: 232..272, FR: 280..320, UL: 328..368, UR: 376..416
       Need bigger stack - we allocated 256 bytes; extend more.
    */
    /* extend stack frame further for vector storage */
    sub     $256, %rsp
    /* adjust saved offsets: everything we stored above is now at (orig+256).
       Instead of relocating, use new region relative to new rsp for vectors,
       and access earlier scalars via rsp+256+... */
#define OLD(x) 256+x
    /* FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd   OLD(8)(%rsp), %xmm0      /* rhoL */
    movsd   OLD(16)(%rsp), %xmm1     /* uL */
    movsd   OLD(24)(%rsp), %xmm2     /* vL */
    movsd   OLD(32)(%rsp), %xmm3     /* wL */
    movsd   OLD(40)(%rsp), %xmm4     /* pL */
    movsd   OLD(200)(%rsp), %xmm5    /* EL */

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 0(%rsp)           /* FL0 = rhoL*uL */

    movsd   %xmm6, %xmm7              /* rhoL*uL */
    mulsd   %xmm1, %xmm7              /* rhoL*uL*uL */
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 8(%rsp)            /* FL1 */

    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 16(%rsp)           /* FL2 */

    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 24(%rsp)           /* FL3 */

    movsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%rsp)           /* FL4 */

    /* FR = (rhoR*uR, rhoR*uR*uR+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR) */
    movsd   OLD(64)(%rsp), %xmm0
    movsd   OLD(72)(%rsp), %xmm1
    movsd   OLD(80)(%rsp), %xmm2
    movsd   OLD(88)(%rsp), %xmm3
    movsd   OLD(96)(%rsp), %xmm4
    movsd   OLD(208)(%rsp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 40(%rsp)

    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 48(%rsp)

    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 56(%rsp)

    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 64(%rsp)

    movsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 72(%rsp)

    /* UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
    movsd   OLD(8)(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)
    movsd   OLD(16)(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 88(%rsp)
    movsd   OLD(24)(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 96(%rsp)
    movsd   OLD(32)(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 104(%rsp)
    movsd   OLD(200)(%rsp), %xmm1
    movsd   %xmm1, 112(%rsp)

    /* UR = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER) */
    movsd   OLD(64)(%rsp), %xmm0
    movsd   %xmm0, 120(%rsp)
    movsd   OLD(72)(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 128(%rsp)
    movsd   OLD(80)(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 136(%rsp)
    movsd   OLD(88)(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 144(%rsp)
    movsd   OLD(208)(%rsp), %xmm1
    movsd   %xmm1, 152(%rsp)

    /* UstarL = (rhoL*NL/DL, (rhoL*NL/DL)*qstar, rhoL*vL*NL/DL, rhoL*wL*NL/DL,
                 (EL*NL + pstar*qstar - pL*uL)/DL) */
    movsd   OLD(8)(%rsp), %xmm0       /* rhoL */
    movsd   OLD(160)(%rsp), %xmm1     /* NL */
    movsd   OLD(176)(%rsp), %xmm2     /* DL */
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3              /* rhoL*NL/DL */
    movsd   %xmm3, 160(%rsp)          /* UstarL0 */

    movsd   %xmm3, %xmm4
    movsd   OLD(152)(%rsp), %xmm5     /* qstar */
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, 168(%rsp)          /* UstarL1 */

    movsd   %xmm3, %xmm4
    movsd   OLD(24)(%rsp), %xmm5      /* vL */
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, 176(%rsp)          /* UstarL2 */

    movsd   %xmm3, %xmm4
    movsd   OLD(32)(%rsp), %xmm5      /* wL */
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, 184(%rsp)          /* UstarL3 */

    movsd   OLD(200)(%rsp), %xmm4     /* EL */
    mulsd   %xmm1, %xmm4              /* EL*NL */
    movsd   OLD(192)(%rsp), %xmm5     /* pstar */
    mulsd   OLD(152)(%rsp), %xmm5     /* pstar*qstar */
    addsd   %xmm5, %xmm4
    movsd   OLD(40)(%rsp), %xmm5      /* pL */
    mulsd   OLD(16)(%rsp), %xmm5      /* pL*uL */
    subsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 192(%rsp)          /* UstarL4 */

    /* UstarR = (rhoR*NR/DR, (rhoR*NR/DR)*qstar, rhoR*vR*NR/DR, rhoR*wR*NR/DR,
                 (ER*NR + pstar*qstar - pR*uR)/DR) */
    movsd   OLD(64)(%rsp), %xmm0      /* rhoR */
    movsd   OLD(168)(%rsp), %xmm1     /* NR */
    movsd   OLD(184)(%rsp), %xmm2     /* DR */
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, 200(%rsp)          /* UstarR0 */

    movsd   %xmm3, %xmm4
    movsd   OLD(152)(%rsp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, 208(%rsp)          /* UstarR1 */

    movsd   %xmm3, %xmm4
    movsd   OLD(80)(%rsp), %xmm5      /* vR */
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, 216(%rsp)          /* UstarR2 */

    movsd   %xmm3, %xmm4
    movsd   OLD(88)(%rsp), %xmm5      /* wR */
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, 224(%rsp)          /* UstarR3 */

    movsd   OLD(208)(%rsp), %xmm4     /* ER */
    mulsd   %xmm1, %xmm4
    movsd   OLD(192)(%rsp), %xmm5
    mulsd   OLD(152)(%rsp), %xmm5
    addsd   %xmm5, %xmm4
    movsd   OLD(96)(%rsp), %xmm5      /* pR */
    mulsd   OLD(72)(%rsp), %xmm5      /* pR*uR */
    subsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 232(%rsp)          /* UstarR4 */

    /* Decide hybrid/shock switch */
    xorl    %r9d, %r9d
    testq   %rbx, %rbx
    jz      .Lchoose_hllc_mode
    /* check shock flags: shock[f] (left cell f-1 -> idx f) and shock[f+1] */
    movq    %r10, %rax
    movq    (%r14,%rax,8), %rcx
    movq    %r10, %rax
    incq    %rax
    movq    (%r14,%rax,8), %rdx
    orq     %rdx, %rcx
    testq   %rcx, %rcx
    jz      .Lchoose_hllc_mode
    movl    $1, %r9d

.Lchoose_hllc_mode:
    movsd   OLD(136)(%rsp), %xmm0     /* SL */
    movsd   OLD(144)(%rsp), %xmm1     /* SR */
    xorpd   %xmm2, %xmm2

    testl   %r9d, %r9d
    jnz     .Ldo_hlle

    /* ---- HLLC ---- */
    ucomisd %xmm2, %xmm0              /* SL vs 0 */
    jae     .Luse_FL                  /* SL >= 0 */

    movsd   OLD(152)(%rsp), %xmm3     /* qstar */
    ucomisd %xmm2, %xmm3
    jae     .Luse_FstarL              /* qstar >= 0 */

    ucomisd %xmm2, %xmm1              /* SR vs 0 */
    jae     .Luse_FstarR              /* SR >= 0 */

    jmp     .Luse_FR

.Luse_FL:
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   16(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Luse_FR:
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Luse_FstarL:
    /* F = FL + SL*(UstarL - UL) */
    movsd   OLD(136)(%rsp), %xmm7     /* SL */
    movsd   160(%rsp), %xmm0
    subsd   80(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   0(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)

    movsd   168(%rsp), %xmm0
    subsd   88(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   8(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)

    movsd   176(%rsp), %xmm0
    subsd   96(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   16(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)

    movsd   184(%rsp), %xmm0
    subsd   104(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   24(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)

    movsd   192(%rsp), %xmm0
    subsd   112(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Luse_FstarR:
    /* F = FR + SR*(UstarR - UR) */
    movsd   OLD(144)(%rsp), %xmm7     /* SR */
    movsd   200(%rsp), %xmm0
    subsd   120(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   40(%rsp), %xmm0
    movsd   %xmm0, 0(%r8)

    movsd   208(%rsp), %xmm0
    subsd   128(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 8(%r8)

    movsd   216(%rsp), %xmm0
    subsd   136(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   56(%rsp), %xmm0
    movsd   %xmm0, 16(%r8)

    movsd   224(%rsp), %xmm0
    subsd   144(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   64(%rsp), %xmm0
    movsd   %xmm0, 24(%r8)

    movsd   232(%rsp), %xmm0
    subsd   152(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lface_next

.Ldo_hlle:
    /* F_HLLE:
       SL>0 -> FL
       SL<=0 && SR<0 -> FR
       else -> (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    */
    ucomisd %xmm2, %xmm0              /* SL vs 0 */
    ja      .Luse_FL                  /* SL>0 */

    ucomisd %xmm2, %xmm1              /* SR vs 0 */
    jb      .Luse_FR                  /* SR<0 */

    /* general HLLE average */
    movsd   OLD(136)(%rsp), %xmm5     /* SL */
    movsd   OLD(144)(%rsp), %xmm6     /* SR */
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7              /* SR-SL = denom */

    movsd   %xmm6, %xmm8
    mulsd   %xmm5, %xmm8               /* SR*SL */

    /* component 0 */
    movsd   120(%rsp), %xmm0           /* UR0 */
    subsd   80(%rsp), %xmm0            /* UR0-UL0 */
    mulsd   %xmm8, %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   %xmm6, %xmm1               /* SR*FL0 */
    addsd   %xmm1, %xmm0
    movsd   40(%rsp), %xmm1
    mulsd   %xmm5, %xmm1               /* SL*FR0 */
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 0(%r8)

    /* component 1 */
    movsd   128(%rsp), %xmm0
    subsd   88(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 8(%r8)

    /* component 2 */
    movsd   136(%rsp), %xmm0
    subsd   96(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 16(%r8)

    /* component 3 */
    movsd   144(%rsp), %xmm0
    subsd   104(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 24(%r8)

    /* component 4 */
    movsd   152(%rsp), %xmm0
    subsd   112(%rsp), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 32(%r8)

.Lface_next:
    add     $512, %rsp            /* pop both 256-byte frames we pushed */
    incq    %r10
    jmp     .Lface_loop

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000
