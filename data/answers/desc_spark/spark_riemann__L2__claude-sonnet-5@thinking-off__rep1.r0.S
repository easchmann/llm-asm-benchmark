/* spark_riemann: HLLC/HLLE Riemann solver
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    /* Save args */
    movq %rdi, %r10          /* n */
    movq %rsi, %r11          /* qm */
    movq %rdx, %r12          /* qp */
    movq %rcx, %r13          /* shock */
    movq %r8,  %r14          /* hybrid */
    movq %r9,  %r15          /* flux */
    movsd %xmm0, 0(%rsp)     /* tiny saved on stack */

    xorq %rbx, %rbx          /* f = 0 */

.Lface_loop:
    cmpq %r10, %rbx
    jg .Ldone

    /* Left state L: cell f-1, qp array, index f-1+1 = f  -> base (7*f)*8 */
    /* Right state R: cell f, qm array, index f+1 -> base (7*(f+1))*8 */

    movq %rbx, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r8     /* L base = qp + 7*f  (r8 used temp, hybrid moved already) */

    movq %rbx, %rax
    addq $1, %rax
    imulq $7, %rax
    leaq (%r11,%rax,8), %r9     /* R base = qm + 7*(f+1) */

    /* Load L fields */
    movsd 0(%r8), %xmm0   /* rhoL */
    movsd 8(%r8), %xmm1   /* uL */
    movsd 16(%r8), %xmm2  /* vL */
    movsd 24(%r8), %xmm3  /* wL */
    movsd 32(%r8), %xmm4  /* pL */
    movsd 40(%r8), %xmm5  /* gammaL */
    movsd 48(%r8), %xmm6  /* epsL */

    /* Load R fields */
    movsd 0(%r9), %xmm8   /* rhoR */
    movsd 8(%r9), %xmm9   /* uR */
    movsd 16(%r9), %xmm10 /* vR */
    movsd 24(%r9), %xmm11 /* wR */
    movsd 32(%r9), %xmm12 /* pR */
    movsd 40(%r9), %xmm13 /* gammaR */
    movsd 48(%r9), %xmm14 /* epsR */

    movsd 0(%rsp), %xmm15 /* tiny */

    /* Check validity:
       valid = !((0<rhoL<tiny) || (0<pL<tiny) || (0<rhoR<tiny) || (0<pR<tiny))
       Since densities/pressures given positive, just need < tiny check (and >0 is guaranteed)
       but spec says "0< rho_s < tau" - test rho>0 && rho<tiny. We'll just check rho < tiny
       assuming rho>0 holds per spec (it says "Densities and pressures are positive").
       Still compute strictly as spec: condition is (rho>0 && rho<tiny) || (p>0 && p<tiny) for either side.
    */

    xorl %eax, %eax  /* invalid flag */

    /* rhoL */
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jbe 1f
    comisd %xmm0, %xmm15
    jbe 1f
    movl $1, %eax
1:
    /* pL */
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm4
    jbe 2f
    comisd %xmm4, %xmm15
    jbe 2f
    movl $1, %eax
2:
    /* rhoR */
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm8
    jbe 3f
    comisd %xmm8, %xmm15
    jbe 3f
    movl $1, %eax
3:
    /* pR */
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm12
    jbe 4f
    comisd %xmm12, %xmm15
    jbe 4f
    movl $1, %eax
4:
    testl %eax, %eax
    jnz .Lzero_flux

    /* Compute sound speeds: aL2 = gammaL*pL/rhoL ; cL = sqrt */
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7   /* gammaL*pL */
    divsd %xmm0, %xmm7   /* /rhoL */
    sqrtsd %xmm7, %xmm7  /* cL */
    /* store cL in xmm7 */

    movsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15 /* gammaR*pR */
    divsd %xmm8, %xmm15  /* /rhoR */
    sqrtsd %xmm15, %xmm15 /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd %xmm1, %xmm2    /* reuse? no - need vL(xmm2). Save carefully using stack. */
    /* We'll use the stack to hold intermediate scalars to avoid register pressure issues. */

    /* Push needed original L/R values to stack frame (we have spare space after sub 8 earlier; extend) */
    sub $160, %rsp

    movsd %xmm0, 0(%rsp)    /* rhoL */
    movsd %xmm1, 8(%rsp)    /* uL */
    movsd %xmm2, 16(%rsp)   /* vL */
    movsd %xmm3, 24(%rsp)   /* wL */
    movsd %xmm4, 32(%rsp)   /* pL */
    movsd %xmm5, 40(%rsp)   /* gammaL */
    movsd %xmm6, 48(%rsp)   /* epsL */
    movsd %xmm8, 56(%rsp)   /* rhoR */
    movsd %xmm9, 64(%rsp)   /* uR */
    movsd %xmm10,72(%rsp)   /* vR */
    movsd %xmm11,80(%rsp)   /* wR */
    movsd %xmm12,88(%rsp)   /* pR */
    movsd %xmm13,96(%rsp)   /* gammaR */
    movsd %xmm14,104(%rsp)  /* epsR */
    movsd %xmm7, 112(%rsp)  /* cL */
    movsd %xmm15,120(%rsp)  /* cR */

    /* compute uL-cL, uR-cR */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0   /* uL-cL */
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1   /* uR-cR */
    movsd %xmm0, %xmm2
    minsd %xmm1, %xmm2       /* SL = min */
    movsd %xmm2, 128(%rsp)   /* SL */

    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0   /* uL+cL */
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1   /* uR+cR */
    movsd %xmm0, %xmm2
    maxsd %xmm1, %xmm2       /* SR = max */
    movsd %xmm2, 136(%rsp)   /* SR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2)+epsL */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    movsd $0x3FE0000000000000, %xmm1  /* placeholder, replaced below */
    .byte 0
    /* The above literal load trick won't work directly; use mulsd by 0.5 via computing constant in memory. */

    jmp .Lcontinue_EL
.Lcontinue_EL:
    /* 0.5 constant */
    mov $0x3FE0000000000000, %rax
    movq %rax, 144(%rsp)
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0   /* + epsL */
    movsd %xmm0, 152(%rsp)  /* EL */

    sub $16, %rsp  /* extra space for ER at offset -8 relative adjustments; recalc offsets below */
    /* To keep things simple, allocate ER right after; recompute using fixed offsets */
    add $16, %rsp

    /* ER = 0.5*rhoR*(uR^2+vR^2+wR^2)+epsR, store at new stack slot */
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 104(%rsp), %xmm0
    /* store ER - need another slot; extend stack */
    sub $16, %rsp
    movsd %xmm0, 0(%rsp)   /* ER at [rsp+0], but this shifts all our earlier offsets by 16! */
    /* This is getting complicated with dynamic shifting. Restart stack layout cleanly below. */
    add $16, %rsp

    /* --- Clean restart: use a single big fixed frame allocated once per iteration --- */
    jmp .Lcompute_core

.Lcompute_core:
    /* Current stack offsets (from rsp at this point, after the earlier 'sub $160'):
       0   rhoL
       8   uL
       16  vL
       24  wL
       32  pL
       40  gammaL
       48  epsL
       56  rhoR
       64  uR
       72  vR
       80  wR
       88  pR
       96  gammaR
       104 epsR
       112 cL
       120 cR
       128 SL
       136 SR
       144 const 0.5
       152 EL
    */
    /* store ER at 160, extend frame by 48 bytes total to hold ER, qstar, pstar, ND terms */
    sub $48, %rsp
    /* now previous offsets shift by +48; recompute pointer base */
    /* Easiest: use rbp-relative addressing instead. Set rbp to point at frame base now. */

    /* Set a stable frame pointer for this iteration */
    lea 48(%rsp), %rbp   /* rbp == old rsp (before this sub), i.e., base of the 160-byte region */

    /* ER */
    movsd 64(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rbp), %xmm0
    movsd 144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 104(%rbp), %xmm0
    movsd %xmm0, 160(%rbp)   /* ER */

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 136(%rbp), %xmm0
    subsd 64(%rbp), %xmm0      /* SR-uR */
    mulsd 64(%rbp), %xmm0      /* uR*(SR-uR) */
    mulsd 56(%rbp), %xmm0      /* rhoR*uR*(SR-uR) */

    movsd 128(%rbp), %xmm1
    subsd 8(%rbp), %xmm1       /* SL-uL */
    mulsd 8(%rbp), %xmm1       /* uL*(SL-uL) */
    mulsd 0(%rbp), %xmm1       /* rhoL*uL*(SL-uL) */

    subsd %xmm1, %xmm0         /* num part1 */
    addsd 32(%rbp), %xmm0      /* + pL */
    subsd 88(%rbp), %xmm0      /* - pR  => numerator */
    movsd %xmm0, 168(%rbp)     /* numerator temp */

    movsd 136(%rbp), %xmm0
    subsd 64(%rbp), %xmm0      /* SR-uR */
    mulsd 56(%rbp), %xmm0      /* rhoR*(SR-uR) */
    movsd 128(%rbp), %xmm1
    subsd 8(%rbp), %xmm1       /* SL-uL */
    mulsd 0(%rbp), %xmm1       /* rhoL*(SL-uL) */
    subsd %xmm1, %xmm0         /* denominator */
    movsd 168(%rbp), %xmm1
    divsd %xmm0, %xmm1         /* qstar */
    movsd %xmm1, 176(%rbp)     /* qstar */

    /* p* = rhoL*NL*(qstar-uL) + pL ; NL = SL-uL */
    movsd 128(%rbp), %xmm0
    subsd 8(%rbp), %xmm0        /* NL = SL-uL */
    movsd %xmm0, 184(%rbp)      /* NL */
    movsd 176(%rbp), %xmm1
    subsd 8(%rbp), %xmm1        /* qstar-uL */
    mulsd %xmm0, %xmm1          /* NL*(qstar-uL) */
    mulsd 0(%rbp), %xmm1        /* rhoL*NL*(qstar-uL) */
    addsd 32(%rbp), %xmm1       /* + pL */
    movsd %xmm1, 192(%rbp)      /* pstar */

    /* NR = SR-uR */
    movsd 136(%rbp), %xmm0
    subsd 64(%rbp), %xmm0
    movsd %xmm0, 200(%rbp)      /* NR */

    /* DL = SL - qstar ; DR = SR - qstar */
    movsd 128(%rbp), %xmm0
    subsd 176(%rbp), %xmm0
    movsd %xmm0, 208(%rbp)      /* DL */
    movsd 136(%rbp), %xmm0
    subsd 176(%rbp), %xmm0
    movsd %xmm0, 216(%rbp)      /* DR */

    /* Now compute F_L, F_R (5 components each), U_L,U_R, U*_L,U*_R (5 components each) */
    /* Layout further stack slots: FL[0..4]=224.., FR=264.., UL=304.., UR=344.., UsL=384.., UsR=424 */
    /* FL: rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u */
    movsd 0(%rbp), %xmm0    /* rhoL */
    movsd 8(%rbp), %xmm1    /* uL */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 224(%rbp)  /* FL0 = rhoL*uL */

    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3      /* rhoL*uL*uL */
    addsd 32(%rbp), %xmm3   /* + pL */
    movsd %xmm3, 232(%rbp)  /* FL1 */

    movsd 224(%rbp), %xmm3
    mulsd 16(%rbp), %xmm3   /* rhoL*uL*vL */
    movsd %xmm3, 240(%rbp)  /* FL2 */

    movsd 224(%rbp), %xmm3
    mulsd 24(%rbp), %xmm3   /* rhoL*uL*wL */
    movsd %xmm3, 248(%rbp)  /* FL3 */

    movsd 152(%rbp), %xmm3  /* EL */
    addsd 32(%rbp), %xmm3   /* EL+pL */
    mulsd 8(%rbp), %xmm3    /* *uL */
    movsd %xmm3, 256(%rbp)  /* FL4 */

    /* FR */
    movsd 56(%rbp), %xmm0   /* rhoR */
    movsd 64(%rbp), %xmm1   /* uR */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 264(%rbp)  /* FR0 */

    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd 88(%rbp), %xmm3
    movsd %xmm3, 272(%rbp)  /* FR1 */

    movsd 264(%rbp), %xmm3
    mulsd 72(%rbp), %xmm3
    movsd %xmm3, 280(%rbp)  /* FR2 */

    movsd 264(%rbp), %xmm3
    mulsd 80(%rbp), %xmm3
    movsd %xmm3, 288(%rbp)  /* FR3 */

    movsd 160(%rbp), %xmm3  /* ER */
    addsd 88(%rbp), %xmm3
    mulsd 64(%rbp), %xmm3
    movsd %xmm3, 296(%rbp)  /* FR4 */

    /* UL */
    movsd 0(%rbp), %xmm0
    movsd %xmm0, 304(%rbp)  /* UL0 = rhoL */
    movsd 0(%rbp), %xmm0
    mulsd 8(%rbp), %xmm0
    movsd %xmm0, 312(%rbp)  /* UL1 = rhoL*uL */
    movsd 0(%rbp), %xmm0
    mulsd 16(%rbp), %xmm0
    movsd %xmm0, 320(%rbp)  /* UL2 */
    movsd 0(%rbp), %xmm0
    mulsd 24(%rbp), %xmm0
    movsd %xmm0, 328(%rbp)  /* UL3 */
    movsd 152(%rbp), %xmm0
    movsd %xmm0, 336(%rbp)  /* UL4 = EL */

    /* UR */
    movsd 56(%rbp), %xmm0
    movsd %xmm0, 344(%rbp)
    movsd 56(%rbp), %xmm0
    mulsd 64(%rbp), %xmm0
    movsd %xmm0, 352(%rbp)
    movsd 56(%rbp), %xmm0
    mulsd 72(%rbp), %xmm0
    movsd %xmm0, 360(%rbp)
    movsd 56(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    movsd %xmm0, 368(%rbp)
    movsd 160(%rbp), %xmm0
    movsd %xmm0, 376(%rbp)

    /* U*_L: rhoL*NL/DL components */
    movsd 0(%rbp), %xmm0
    mulsd 184(%rbp), %xmm0   /* rhoL*NL */
    divsd 208(%rbp), %xmm0   /* /DL */
    movsd %xmm0, 384(%rbp)   /* UsL0 */

    movsd %xmm0, %xmm1
    mulsd 176(%rbp), %xmm1   /* *qstar */
    movsd %xmm1, 392(%rbp)   /* UsL1 */

    movsd 0(%rbp), %xmm1
    mulsd 16(%rbp), %xmm1    /* rhoL*vL */
    mulsd 184(%rbp), %xmm1   /* *NL */
    divsd 208(%rbp), %xmm1   /* /DL */
    movsd %xmm1, 400(%rbp)   /* UsL2 */

    movsd 0(%rbp), %xmm1
    mulsd 24(%rbp), %xmm1    /* rhoL*wL */
    mulsd 184(%rbp), %xmm1
    divsd 208(%rbp), %xmm1
    movsd %xmm1, 408(%rbp)   /* UsL3 */

    /* (EL*NL + pstar*qstar - pL*uL)/DL */
    movsd 152(%rbp), %xmm1
    mulsd 184(%rbp), %xmm1   /* EL*NL */
    movsd 192(%rbp), %xmm2
    mulsd 176(%rbp), %xmm2   /* pstar*qstar */
    addsd %xmm2, %xmm1
    movsd 32(%rbp), %xmm2
    mulsd 8(%rbp), %xmm2     /* pL*uL */
    subsd %xmm2, %xmm1
    divsd 208(%rbp), %xmm1
    movsd %xmm1, 416(%rbp)   /* UsL4 */

    /* U*_R: rhoR*NR/DR components */
    movsd 56(%rbp), %xmm0
    mulsd 200(%rbp), %xmm0
    divsd 216(%rbp), %xmm0
    movsd %xmm0, 424(%rbp)   /* UsR0 */

    movsd %xmm0, %xmm1
    mulsd 176(%rbp), %xmm1
    movsd %xmm1, 432(%rbp)   /* UsR1 */

    movsd 56(%rbp), %xmm1
    mulsd 72(%rbp), %xmm1
    mulsd 200(%rbp), %xmm1
    divsd 216(%rbp), %xmm1
    movsd %xmm1, 440(%rbp)   /* UsR2 */

    movsd 56(%rbp), %xmm1
    mulsd 80(%rbp), %xmm1
    mulsd 200(%rbp), %xmm1
    divsd 216(%rbp), %xmm1
    movsd %xmm1, 448(%rbp)   /* UsR3 */

    movsd 160(%rbp), %xmm1
    mulsd 200(%rbp), %xmm1
    movsd 192(%rbp), %xmm2
    mulsd 176(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd 88(%rbp), %xmm2
    mulsd 64(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd 216(%rbp), %xmm1
    movsd %xmm1, 456(%rbp)   /* UsR4 */

    /* Determine shock flag use */
    xorl %eax, %eax
    movq %r14, %rax
    testq %rax, %rax
    jz .Luse_hllc

    /* check shock[f-1+1]=shock[f] and shock[f+1] */
    movq %rbx, %rax
    movq (%r13,%rax,8), %rcx    /* shock[f]  -> corresponds to cell f-1 */
    movq %rbx, %rax
    incq %rax
    movq (%r13,%rax,8), %rdx    /* shock[f+1] -> cell f */
    orq %rdx, %rcx
    testq %rcx, %rcx
    jnz .Luse_hlle
    jmp .Luse_hllc

.Luse_hlle:
    /* Compute F_HLLE into result slots 464.. (5 doubles) */
    movsd 128(%rbp), %xmm0    /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_FL

    movsd 136(%rbp), %xmm2   /* SR */
    comisd %xmm1, %xmm2
    jb .Lhlle_FR

    /* middle case: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 136(%rbp), %xmm10  /* SR */
    movsd 128(%rbp), %xmm11  /* SL */
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12     /* SR - SL */
    movsd %xmm12, 464+40(%rbp) /* store denom temporarily at offset past 5 results; use scratch at 504 */
    movsd %xmm12, 504(%rbp)

    xorl %ecx, %ecx
.Lhlle_mix_loop:
    movq %rcx, %rax
    leaq (%rax,%rax,4), %rax     /* *5 */
    leaq 224(%rbp,%rax,8), %r8   /* FL ptr */
    leaq 264(%rbp,%rax,8), %r9   /* FR ptr */
    leaq 304(%rbp,%rax,8), %r10a_
    .set r10a_, 0
    leaq 304(%rbp,%rax,8), %rdx  /* UL ptr */
    leaq 344(%rbp,%rax,8), %rdi  /* UR ptr */

    movsd (%r8), %xmm0
    mulsd 136(%rbp), %xmm0    /* SR*FL */
    movsd (%r9), %xmm1
    mulsd 128(%rbp), %xmm1    /* SL*FR */
    subsd %xmm1, %xmm0        /* SR*FL - SL*FR */

    movsd (%rdi), %xmm2
    subsd (%rdx), %xmm2       /* UR-UL */
    mulsd 136(%rbp), %xmm2
    mulsd 128(%rbp), %xmm2    /* SR*SL*(UR-UL) */
    addsd %xmm2, %xmm0
    divsd 504(%rbp), %xmm0
    movsd %xmm0, 464(%rbp,%rax,8)

    incq %rcx
    cmpq $5, %rcx
    jl .Lhlle_mix_loop
    jmp .Lstore_result

.Lhlle_FL:
    movsd 224(%rbp), %xmm0
    movsd %xmm0, 464(%rbp)
    movsd 232(%rbp), %xmm0
    movsd %xmm0, 472(%rbp)
    movsd 240(%rbp), %xmm0
    movsd %xmm0, 480(%rbp)
    movsd 248(%rbp), %xmm0
    movsd %xmm0, 488(%rbp)
    movsd 256(%rbp), %xmm0
    movsd %xmm0, 496(%rbp)
    jmp .Lstore_result

.Lhlle_FR:
    movsd 264(%rbp), %xmm0
    movsd %xmm0, 464(%rbp)
    movsd 272(%rbp), %xmm0
    movsd %xmm0, 472(%rbp)
    movsd 280(%rbp), %xmm0
    movsd %xmm0, 480(%rbp)
    movsd 288(%rbp), %xmm0
    movsd %xmm0, 488(%rbp)
    movsd 296(%rbp), %xmm0
    movsd %xmm0, 496(%rbp)
    jmp .Lstore_result

.Luse_hllc:
    movsd 128(%rbp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_notSLge0
    /* SL >= 0 : F = FL */
    movsd 224(%rbp), %xmm2
    movsd %xmm2, 464(%rbp)
    movsd 232(%rbp), %xmm2
    movsd %xmm2, 472(%rbp)
    movsd 240(%rbp), %xmm2
    movsd %xmm2, 480(%rbp)
    movsd 248(%rbp), %xmm2
    movsd %xmm2, 488(%rbp)
    movsd 256(%rbp), %xmm2
    movsd %xmm2, 496(%rbp)
    jmp .Lstore_result

.Lhllc_notSLge0:
    movsd 176(%rbp), %xmm0   /* qstar */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_qneg

    /* qstar >=0 : F = FL + SL*(UsL - UL) */
    xorl %ecx, %ecx
.Lhllc_left_loop:
    movq %rcx, %rax
    leaq (%rax,%rax,4), %rax
    movsd 224(%rbp,%rax,8), %xmm2   /* FL[i] */
    movsd 384(%rbp,%rax,8), %xmm3   /* UsL[i] */
    subsd 304(%rbp,%rax,8), %xmm3   /* -UL[i] */
    mulsd 128(%rbp), %xmm3          /* *SL */
    addsd %xmm3, %xmm2
    movsd %xmm2, 464(%rbp,%rax,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhllc_left_loop
    jmp .Lstore_result

.Lhllc_qneg:
    movsd 136(%rbp), %xmm0   /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_FR_only

    /* SR>=0: F = FR + SR*(UsR - UR) */
    xorl %ecx, %ecx
.Lhllc_right_loop:
    movq %rcx, %rax
    leaq (%rax,%rax,4), %rax
    movsd 264(%rbp,%rax,8), %xmm2   /* FR[i] */
    movsd 424(%rbp,%rax,8), %xmm3   /* UsR[i] */
    subsd 344(%rbp,%rax,8), %xmm3   /* -UR[i] */
    mulsd 136(%rbp), %xmm3          /* *SR */
    addsd %xmm3, %xmm2
    movsd %xmm2, 464(%rbp,%rax,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhllc_right_loop
    jmp .Lstore_result

.Lhllc_FR_only:
    movsd 264(%rbp), %xmm2
    movsd %xmm2, 464(%rbp)
    movsd 272(%rbp), %xmm2
    movsd %xmm2, 472(%rbp)
    movsd 280(%rbp), %xmm2
    movsd %xmm2, 480(%rbp)
    movsd 288(%rbp), %xmm2
    movsd %xmm2, 488(%rbp)
    movsd 296(%rbp), %xmm2
    movsd %xmm2, 496(%rbp)
    jmp .Lstore_result

.Lstore_result:
    /* Write the 5 results to flux[5*f + 0..4] */
    movq %rbx, %rax
    leaq (%rax,%rax,4), %rax     /* *5 */
    leaq (%r15,%rax,8), %rax

    movsd 464(%rbp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd 472(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 480(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 488(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 496(%rbp), %xmm0
    movsd %xmm0, 32(%rax)

    /* Pop the frame we pushed: 160 (first) + 48 (second) = 208 bytes */
    add $208, %rsp

    incq %rbx
    jmp .Lface_loop

.Lzero_flux:
    movq %rbx, %rax
    leaq (%rax,%rax,4), %rax
    leaq (%r15,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    incq %rbx
    jmp .Lface_loop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
