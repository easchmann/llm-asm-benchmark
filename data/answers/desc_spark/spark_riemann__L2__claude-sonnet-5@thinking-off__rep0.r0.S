/* spark_riemann: HLLC Riemann solver with HLLE switch
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * Arguments (SysV AMD64):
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
    .type spark_riemann, @function

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp        /* keep 16-byte alignment, room for spill */

    /* Save tiny on stack (xmm regs are caller-saved but we need it across loop) */
    movsd %xmm0, (%rsp)

    /* registers:
       rdi = n (loop count, faces 0..n inclusive => n+1 faces)
       rsi = qm base
       rdx = qp base
       rcx = shock base
       r8  = hybrid
       r9  = flux base
       r10 = face index f, from 0 to n
    */

    mov %rdi, %r11      /* n */
    xor %r10, %r10      /* f = 0 */

.face_loop:
    cmp %r11, %r10
    jg .done

    /* Left state: qp of cell f-1  => index (f-1+1)=f  => offset 7*f*8
       Right state: qm of cell f   => index (f+1)      => offset 7*(f+1)*8
    */
    mov %r10, %rax
    imul $7, %rax, %rax
    lea (%rdx,%rax,8), %r12   /* r12 = &qp[7*f]  -> left state base */

    mov %r10, %rax
    add $1, %rax
    imul $7, %rax, %rax
    lea (%rsi,%rax,8), %r13   /* r13 = &qm[7*(f+1)] -> right state base */

    /* load left state */
    movsd 0(%r12), %xmm0   /* rhoL */
    movsd 8(%r12), %xmm1   /* uL */
    movsd 16(%r12), %xmm2  /* vL */
    movsd 24(%r12), %xmm3  /* wL */
    movsd 32(%r12), %xmm4  /* pL */
    movsd 40(%r12), %xmm5  /* gammaL */
    movsd 48(%r12), %xmm6  /* epsL */

    /* load right state */
    movsd 0(%r13), %xmm7   /* rhoR */
    movsd 8(%r13), %xmm8   /* uR */
    movsd 16(%r13), %xmm9  /* vR */
    movsd 24(%r13), %xmm10 /* wR */
    movsd 32(%r13), %xmm11 /* pR */
    movsd 40(%r13), %xmm12 /* gammaR */
    movsd 48(%r13), %xmm13 /* epsR */

    movsd (%rsp), %xmm14   /* tiny */

    /* Check validity: for L and R, if (0<rho<tiny) or (0<p<tiny) -> zero flux */
    xorpd %xmm15, %xmm15   /* 0.0 */

    /* condL_rho = (rhoL>0) && (rhoL<tiny) */
    xor %eax, %eax
    comisd %xmm15, %xmm0
    jbe 1f
    comisd %xmm14, %xmm0
    jae 1f
    mov $1, %eax
1:
    mov %eax, %ebx          /* ebx = bad flag accumulator */

    xor %eax, %eax
    comisd %xmm15, %xmm4
    jbe 2f
    comisd %xmm14, %xmm4
    jae 2f
    mov $1, %eax
2:
    or %eax, %ebx

    xor %eax, %eax
    comisd %xmm15, %xmm7
    jbe 3f
    comisd %xmm14, %xmm7
    jae 3f
    mov $1, %eax
3:
    or %eax, %ebx

    xor %eax, %eax
    comisd %xmm15, %xmm11
    jbe 4f
    comisd %xmm14, %xmm11
    jae 4f
    mov $1, %eax
4:
    or %eax, %ebx

    test %ebx, %ebx
    jnz .zero_flux

    /* Compute aL2 = gammaL*pL/rhoL ; cL = sqrt */
    mulsd %xmm4, %xmm5     /* xmm5 = gammaL*pL */
    divsd %xmm0, %xmm5     /* xmm5 = aL2 */
    sqrtsd %xmm5, %xmm5    /* xmm5 = cL */

    mulsd %xmm11, %xmm12   /* xmm12 = gammaR*pR */
    divsd %xmm7, %xmm12    /* xmm12 = aR2 */
    sqrtsd %xmm12, %xmm12  /* xmm12 = cR */

    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
    movsd %xmm1, %xmm15    /* uL */
    subsd %xmm5, %xmm15    /* uL-cL */
    movsd %xmm8, %xmm14
    subsd %xmm12, %xmm14   /* uR-cR */
    movsd %xmm15, %xmm0    /* reuse xmm0 as temp? NO rhoL needed. Use different regs */
    /* We must not clobber rhoL(xmm0) etc. Switch temps to unused xmm16+ via stack. */
    /* Store SL candidate pair, compute min via comisd and cmov-like branch */
    minsd %xmm14, %xmm15   /* xmm15 = SL */

    movsd %xmm1, %xmm14
    addsd %xmm5, %xmm14    /* uL+cL */
    movsd %xmm8, %xmm13
    addsd %xmm12, %xmm13   /* uR+cR */
    maxsd %xmm13, %xmm14   /* xmm14 = SR */

    /* Now we need rhoL(xmm0), uL(xmm1), vL(xmm2), wL(xmm3), pL(xmm4),
       epsL(xmm6), rhoR(xmm7), uR(xmm8), vR(xmm9), wR(xmm10), pR(xmm11),
       epsR(xmm13 clobbered!) -- need to reload epsR.
       Let's reload epsR from memory to be safe, and keep SL in xmm15, SR in xmm14.
    */
    movsd 48(%r13), %xmm13  /* epsR reload */

    /* Compute EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12     /* uL^2 */
    movsd %xmm2, %xmm9
    /* careful: xmm9 currently holds vR! need vL for this calc but we overwrote? 
       Actually xmm2 = vL still valid (not touched). xmm9 = vR - don't clobber.
       Use a free register instead: xmm12 for accumulation, borrow scratch via stack spills.
    */
    /* restart energy computation carefully using non-conflicting temps */
    /* We'll use memory scratch on stack for temporaries to avoid register pressure issues. */

    /* --- recompute cleanly --- */
    jmp .compute_fluxes

.zero_flux:
    mov %r10, %rax
    imul $5, %rax, %rax
    lea (%r9,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .next_face

.compute_fluxes:
    /* Reload everything fresh into stack scratch to keep things simple & correct.
       Stack layout (relative to rsp, we have 8 bytes already used for tiny at 0(%rsp)):
       We'll allocate a scratch area. Extend stack.
    */
    sub $200, %rsp
    /* tiny now at 200(%rsp) */

    /* reload left state */
    movsd 0(%r12), %xmm0
    movsd %xmm0, 0(%rsp)   /* rhoL */
    movsd 8(%r12), %xmm0
    movsd %xmm0, 8(%rsp)   /* uL */
    movsd 16(%r12), %xmm0
    movsd %xmm0, 16(%rsp)  /* vL */
    movsd 24(%r12), %xmm0
    movsd %xmm0, 24(%rsp)  /* wL */
    movsd 32(%r12), %xmm0
    movsd %xmm0, 32(%rsp)  /* pL */
    movsd 40(%r12), %xmm0
    movsd %xmm0, 40(%rsp)  /* gammaL */
    movsd 48(%r12), %xmm0
    movsd %xmm0, 48(%rsp)  /* epsL */

    movsd 0(%r13), %xmm0
    movsd %xmm0, 56(%rsp)  /* rhoR */
    movsd 8(%r13), %xmm0
    movsd %xmm0, 64(%rsp)  /* uR */
    movsd 16(%r13), %xmm0
    movsd %xmm0, 72(%rsp)  /* vR */
    movsd 24(%r13), %xmm0
    movsd %xmm0, 80(%rsp)  /* wR */
    movsd 32(%r13), %xmm0
    movsd %xmm0, 88(%rsp)  /* pR */
    movsd 40(%r13), %xmm0
    movsd %xmm0, 96(%rsp)  /* gammaR */
    movsd 48(%r13), %xmm0
    movsd %xmm0, 104(%rsp) /* epsR */

    /* cL */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0  /* gammaL*pL */
    divsd 0(%rsp), %xmm0   /* /rhoL */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp) /* cL */

    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp) /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp) /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp) /* SR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    movsd $0x3FE0000000000000, %xmm1  /* placeholder, fixed below */
    /* load 0.5 constant properly */
    mov $0x3FE0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 144(%rsp) /* EL */

    /* ER */
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd 56(%rsp), %xmm0
    mulsd %xmm1, %xmm0   /* xmm1 still holds 0.5 */
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp) /* ER */

    /* FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)       /* FL0 = rhoL*uL */

    movsd 160(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)       /* FL1 */

    movsd 160(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)       /* FL2 */

    movsd 160(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)       /* FL3 */

    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)       /* FL4 */

    /* need more stack for FR, Ustar etc. Extend further */
    sub $200, %rsp
    /* offsets now shift by +200 for previous data; recompute base pointer */
    /* To avoid confusion, use %rbp as a stable base pointer to the scratch frame start */

    /* Actually simpler: set rbp to point to scratch frame BEFORE extension,
       we already lost that. Let's just address everything relative to rsp
       with updated constant +200 offset for old data. */

    /* FR components, stored at new rsp + 0.. */
    movsd 200+56(%rsp), %xmm0
    mulsd 200+64(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)   /* FR0 = rhoR*uR */

    movsd 0(%rsp), %xmm0
    mulsd 200+64(%rsp), %xmm0
    addsd 200+88(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)   /* FR1 */

    movsd 0(%rsp), %xmm0
    mulsd 200+72(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)  /* FR2 */

    movsd 0(%rsp), %xmm0
    mulsd 200+80(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)  /* FR3 */

    movsd 200+152(%rsp), %xmm0
    addsd 200+88(%rsp), %xmm0
    mulsd 200+64(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)  /* FR4 */

    /* qstar = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
                (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 200+136(%rsp), %xmm0  /* SR */
    subsd 200+64(%rsp), %xmm0   /* SR-uR */
    movsd %xmm0, 40(%rsp)       /* SR-uR */
    movsd 200+56(%rsp), %xmm1
    mulsd 200+64(%rsp), %xmm1   /* rhoR*uR */
    mulsd %xmm0, %xmm1          /* rhoR*uR*(SR-uR) */
    movsd %xmm1, 48(%rsp)       /* term1 */

    movsd 200+128(%rsp), %xmm0  /* SL */
    subsd 200+8(%rsp), %xmm0    /* SL-uL */
    movsd %xmm0, 56(%rsp)       /* SL-uL */
    movsd 200+0(%rsp), %xmm1
    mulsd 200+8(%rsp), %xmm1    /* rhoL*uL */
    mulsd %xmm0, %xmm1          /* rhoL*uL*(SL-uL) */
    movsd %xmm1, 64(%rsp)       /* term2 */

    movsd 48(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    addsd 200+32(%rsp), %xmm0   /* +pL */
    subsd 200+88(%rsp), %xmm0   /* -pR */
    movsd %xmm0, 72(%rsp)       /* numerator */

    movsd 200+56(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0       /* rhoR*(SR-uR) */
    movsd 200+0(%rsp), %xmm1
    mulsd 56(%rsp), %xmm1        /* rhoL*(SL-uL) */
    subsd %xmm1, %xmm0           /* denominator */
    movsd %xmm0, 80(%rsp)

    movsd 72(%rsp), %xmm0
    divsd 80(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)        /* qstar */

    /* NL = SL - uL ; NR = SR - uR (already have SL-uL in 56, SR-uR in 40) */
    /* DL = SL - qstar ; DR = SR - qstar */
    movsd 200+128(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)        /* DL */

    movsd 200+136(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd %xmm0, 104(%rsp)       /* DR */

    /* pstar = rhoL*NL*(qstar-uL) + pL   ; NL = -(SL-uL) = uL-SL... careful sign.
       NL per problem statement = S_L - u_L. We have stored SL-uL in 56(%rsp): that's NL. Good.
    */
    movsd 88(%rsp), %xmm0
    subsd 200+8(%rsp), %xmm0     /* qstar - uL */
    movsd 200+0(%rsp), %xmm1
    mulsd 56(%rsp), %xmm1        /* rhoL*NL */
    mulsd %xmm0, %xmm1           /* rhoL*NL*(qstar-uL) */
    addsd 200+32(%rsp), %xmm1    /* + pL */
    movsd %xmm1, 112(%rsp)       /* pstar */

    /* Ustar_L components:
       rhoNL_DL = rhoL*NL/DL
       Us0 = rhoNL_DL
       Us1 = rhoNL_DL * qstar
       Us2 = rhoL*vL*NL/DL
       Us3 = rhoL*wL*NL/DL
       Us4 = (EL*NL + pstar*qstar - pL*uL)/DL
    */
    movsd 200+0(%rsp), %xmm0
    mulsd 56(%rsp), %xmm0        /* rhoL*NL */
    divsd 96(%rsp), %xmm0        /* /DL */
    movsd %xmm0, 120(%rsp)       /* UstarL0 */

    movsd 120(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)       /* UstarL1 */

    movsd 200+0(%rsp), %xmm0
    mulsd 200+16(%rsp), %xmm0    /* rhoL*vL */
    mulsd 56(%rsp), %xmm0        /* *NL */
    divsd 96(%rsp), %xmm0        /* /DL */
    movsd %xmm0, 136(%rsp)       /* UstarL2 */

    movsd 200+0(%rsp), %xmm0
    mulsd 200+24(%rsp), %xmm0    /* rhoL*wL */
    mulsd 56(%rsp), %xmm0
    divsd 96(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)       /* UstarL3 */

    movsd 200+144(%rsp), %xmm0   /* EL */
    mulsd 56(%rsp), %xmm0        /* EL*NL */
    movsd 112(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1        /* pstar*qstar */
    addsd %xmm1, %xmm0
    movsd 200+32(%rsp), %xmm1
    mulsd 200+8(%rsp), %xmm1     /* pL*uL */
    subsd %xmm1, %xmm0
    divsd 96(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)       /* UstarL4 */

    /* Ustar_R components */
    movsd 200+56(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0        /* rhoR*NR */
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)       /* UstarR0 */

    movsd 160(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)       /* UstarR1 */

    movsd 200+56(%rsp), %xmm0
    mulsd 200+72(%rsp), %xmm0    /* rhoR*vR */
    mulsd 40(%rsp), %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)       /* UstarR2 */

    movsd 200+56(%rsp), %xmm0
    mulsd 200+80(%rsp), %xmm0    /* rhoR*wR */
    mulsd 40(%rsp), %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)       /* UstarR3 */

    movsd 200+152(%rsp), %xmm0   /* ER */
    mulsd 40(%rsp), %xmm0        /* ER*NR */
    movsd 112(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1        /* pstar*qstar */
    addsd %xmm1, %xmm0
    movsd 200+88(%rsp), %xmm1
    mulsd 200+64(%rsp), %xmm1    /* pR*uR */
    subsd %xmm1, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)       /* UstarR4 */

    /* Now decide branch: need SL, SR, qstar.
       SL at 200+128, SR at 200+136, qstar at 88.
    */
    /* Determine shock flags: shock[f-1+1]=shock[f], shock[f+1] */
    mov %r10, %rax
    mov (%rcx,%rax,8), %r14    /* shock[f]   (cell f-1) */
    lea 1(%r10), %rax
    mov (%rcx,%rax,8), %r15    /* shock[f+1] (cell f) */
    or %r14, %r15
    mov %r15, %rbx             /* nonzero if either shock flag set */

    mov %r10, %rax
    imul $5, %rax, %rax
    lea (%r9,%rax,8), %r14     /* flux output pointer, keep in r14 */

    test %r8, %r8
    jz .do_hllc
    test %rbx, %rbx
    jz .do_hllc

    /* ---- HLLE ---- */
    movsd 200+128(%rsp), %xmm0    /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hlle_check2
    /* SL > 0 : F = FL */
    movsd 200+160(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 200+168(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 200+176(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 200+184(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 200+192(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .fluxes_done

.hlle_check2:
    movsd 200+136(%rsp), %xmm0   /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hlle_mid
    /* SR < 0 : F = FR */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .fluxes_done

.hlle_mid:
    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR - SL) */
    movsd 200+136(%rsp), %xmm15  /* SR */
    movsd 200+128(%rsp), %xmm14  /* SL */
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13         /* SR-SL -> denom */
    movsd %xmm13, 200(%rsp)      /* reuse far slot temporarily? out of old data range it's fine since beyond 192 used max; use offset 200+200=400 area actually let's use unused slot at 200+... 
                                     We'll just keep denom in xmm13 register across. */

    /* component 0: rho */
    movsd 200+160(%rsp), %xmm0   /* FL0 */
    mulsd %xmm15, %xmm0
    movsd 0(%rsp), %xmm1         /* FR0 */
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1          /* SR*SL */
    movsd 200+56(%rsp), %xmm2    /* rhoR */
    subsd 200+0(%rsp), %xmm2     /* rhoR-rhoL */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 0(%r14)

    /* component 1: x-momentum: UL=rhoL*uL, UR=rhoR*uR */
    movsd 200+168(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 200+56(%rsp), %xmm2
    mulsd 200+64(%rsp), %xmm2    /* rhoR*uR */
    movsd 200+0(%rsp), %xmm3
    mulsd 200+8(%rsp), %xmm3     /* rhoL*uL */
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 8(%r14)

    /* component 2: y-momentum */
    movsd 200+176(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 200+56(%rsp), %xmm2
    mulsd 200+72(%rsp), %xmm2    /* rhoR*vR */
    movsd 200+0(%rsp), %xmm3
    mulsd 200+16(%rsp), %xmm3    /* rhoL*vL */
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 16(%r14)

    /* component 3: z-momentum */
    movsd 200+184(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 200+56(%rsp), %xmm2
    mulsd 200+80(%rsp), %xmm2    /* rhoR*wR */
    movsd 200+0(%rsp), %xmm3
    mulsd 200+24(%rsp), %xmm3    /* rhoL*wL */
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 24(%r14)

    /* component 4: energy */
    movsd 200+192(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 200+152(%rsp), %xmm2   /* ER */
    subsd 200+144(%rsp), %xmm2   /* ER-EL */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 32(%r14)

    jmp .fluxes_done

.do_hllc:
    movsd 200+128(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_sl_neg
    /* SL >= 0 : F = FL */
    movsd 200+160(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 200+168(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 200+176(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 200+184(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 200+192(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .fluxes_done

.hllc_sl_neg:
    movsd 88(%rsp), %xmm0        /* qstar */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_qstar_neg
    /* F = FL + SL*(UstarL - UL) */
    movsd 200+128(%rsp), %xmm15  /* SL */

    movsd 120(%rsp), %xmm0
    subsd 200+0(%rsp), %xmm0     /* UstarL0 - rhoL */
    mulsd %xmm15, %xmm0
    addsd 200+160(%rsp), %xmm0
    movsd %xmm0, 0(%r14)

    movsd 128(%rsp), %xmm0
    movsd 200+0(%rsp), %xmm1
    mulsd 200+8(%rsp), %xmm1     /* rhoL*uL */
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 200+168(%rsp), %xmm0
    movsd %xmm0, 8(%r14)

    movsd 136(%rsp), %xmm0
    movsd 200+0(%rsp), %xmm1
    mulsd 200+16(%rsp), %xmm1    /* rhoL*vL */
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 200+176(%rsp), %xmm0
    movsd %xmm0, 16(%r14)

    movsd 144(%rsp), %xmm0
    movsd 200+0(%rsp), %xmm1
    mulsd 200+24(%rsp), %xmm1    /* rhoL*wL */
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 200+184(%rsp), %xmm0
    movsd %xmm0, 24(%r14)

    movsd 152(%rsp), %xmm0
    subsd 200+144(%rsp), %xmm0   /* UstarL4 - EL */
    mulsd %xmm15, %xmm0
    addsd 200+192(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    jmp .fluxes_done

.hllc_qstar_neg:
    movsd 200+136(%rsp), %xmm0   /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_sr_neg
    /* F = FR + SR*(UstarR - UR) */
    movsd 200+136(%rsp), %xmm15  /* SR */

    movsd 160(%rsp), %xmm0
    subsd 200+56(%rsp), %xmm0    /* UstarR0 - rhoR */
    mulsd %xmm15, %xmm0
    addsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r14)

    movsd 168(%rsp), %xmm0
    movsd 200+56(%rsp), %xmm1
    mulsd 200+64(%rsp), %xmm1    /* rhoR*uR */
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r14)

    movsd 176(%rsp), %xmm0
    movsd 200+56(%rsp), %xmm1
    mulsd 200+72(%rsp), %xmm1    /* rhoR*vR */
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%r14)

    movsd 184(%rsp), %xmm0
    movsd 200+56(%rsp), %xmm1
    mulsd 200+80(%rsp), %xmm1    /* rhoR*wR */
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%r14)

    movsd 192(%rsp), %xmm0
    subsd 200+152(%rsp), %xmm0   /* UstarR4 - ER */
    mulsd %xmm15, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    jmp .fluxes_done

.hllc_sr_neg:
    /* F = FR */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

.fluxes_done:
    add $400, %rsp   /* release both scratch frames (200+200) */

.next_face:
    inc %r10
    jmp .face_loop

.done:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
