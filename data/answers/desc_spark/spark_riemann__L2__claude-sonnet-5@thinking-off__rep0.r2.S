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

/* Scratch frame layout (relative to our scratch base, i.e. %rsp after sub):
 *   0   rhoL
 *   8   uL
 *   16  vL
 *   24  wL
 *   32  pL
 *   40  gammaL
 *   48  epsL
 *   56  rhoR
 *   64  uR
 *   72  vR
 *   80  wR
 *   88  pR
 *   96  gammaR
 *   104 epsR
 *   112 cL
 *   120 cR
 *   128 SL
 *   136 SR
 *   144 EL
 *   152 ER
 *   160 FL0
 *   168 FL1
 *   176 FL2
 *   184 FL3
 *   192 FL4
 *   200 FR0
 *   208 FR1
 *   216 FR2
 *   224 FR3
 *   232 FR4
 *   240 qstar
 *   248 NL (SL-uL)
 *   256 NR (SR-uR)
 *   264 DL (SL-qstar)
 *   272 DR (SR-qstar)
 *   280 pstar
 *   288 UstarL0
 *   296 UstarL1
 *   304 UstarL2
 *   312 UstarL3
 *   320 UstarL4
 *   328 UstarR0
 *   336 UstarR1
 *   344 UstarR2
 *   352 UstarR3
 *   360 UstarR4
 *   368 tiny
 * total 376, round up to 384
 */

.set SB_SIZE, 384

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    /* 6 pushes = 48 bytes, plus 8-byte return addr = 56; need total frame
       (56 + extra) % 16 == 0 for the sub below to keep 16-alignment at
       call sites, but since we never call anything, alignment of our own
       stack operations is not critical to correctness. We still keep
       consistent bookkeeping. */
    sub $8, %rsp        /* 56 + 8 = 64 -> 16-aligned */

    movsd %xmm0, (%rsp)  /* save tiny temporarily at current %rsp */

    mov %rdi, %r11      /* n */
    xor %r10, %r10      /* f = 0 */

    /* Before allocating the scratch area, copy tiny into r_bp area by
       pushing it after the sub, so the offset inside the scratch frame
       is stable. We'll just re-load from the old location using a
       fixed offset relative to the NEW rsp. */
    sub $SB_SIZE, %rsp
    /* tiny, which was stored at old %rsp (i.e. new %rsp + SB_SIZE), is
       now accessible at SB_SIZE(%rsp). */
    movsd SB_SIZE(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)   /* keep a copy inside scratch area too (unused offset-safe) */

.face_loop:
    cmp %r11, %r10
    jg .done

    /* Left state: qp of cell f-1  => index f  => offset 7*f*8
       Right state: qm of cell f   => index (f+1) => offset 7*(f+1)*8
    */
    mov %r10, %rax
    imul $7, %rax, %rax
    lea (%rdx,%rax,8), %r12   /* r12 = &qp[7*f]  -> left state base */

    mov %r10, %rax
    add $1, %rax
    imul $7, %rax, %rax
    lea (%rsi,%rax,8), %r13   /* r13 = &qm[7*(f+1)] -> right state base */

    /* load tiny for validity check */
    movsd 368(%rsp), %xmm15

    /* load left/right scalars needed for validity check */
    movsd 0(%r12), %xmm0    /* rhoL */
    movsd 32(%r12), %xmm1   /* pL */
    movsd 0(%r13), %xmm2    /* rhoR */
    movsd 32(%r13), %xmm3   /* pR */

    xorpd %xmm4, %xmm4      /* 0.0 */
    xor %ebx, %ebx          /* bad flag */

    /* bad if (0 < val < tiny) */
    xor %eax, %eax
    comisd %xmm4, %xmm0
    jbe 1f
    comisd %xmm15, %xmm0
    jae 1f
    mov $1, %eax
1:  or %eax, %ebx

    xor %eax, %eax
    comisd %xmm4, %xmm1
    jbe 2f
    comisd %xmm15, %xmm1
    jae 2f
    mov $1, %eax
2:  or %eax, %ebx

    xor %eax, %eax
    comisd %xmm4, %xmm2
    jbe 3f
    comisd %xmm15, %xmm2
    jae 3f
    mov $1, %eax
3:  or %eax, %ebx

    xor %eax, %eax
    comisd %xmm4, %xmm3
    jbe 4f
    comisd %xmm15, %xmm3
    jae 4f
    mov $1, %eax
4:  or %eax, %ebx

    test %ebx, %ebx
    jnz .zero_flux

    /* store left state */
    movsd 0(%r12), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 8(%r12), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 16(%r12), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 24(%r12), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 32(%r12), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 40(%r12), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 48(%r12), %xmm0
    movsd %xmm0, 48(%rsp)

    /* store right state */
    movsd 0(%r13), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 8(%r13), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 16(%r13), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 24(%r13), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 32(%r13), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 40(%r13), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 48(%r13), %xmm0
    movsd %xmm0, 104(%rsp)

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)

    /* cR */
    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)

    /* SR = max(uL+cL, uR+cR) */
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)

    /* half constant */
    mov $0x3FE0000000000000, %rax   /* 0.5 as double bits */
    movq %rax, %xmm2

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
    mulsd %xmm2, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)   /* EL */

    /* ER */
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    mulsd %xmm2, %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)   /* ER */

    /* FL0 = rhoL*uL */
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)

    /* FL1 = FL0*uL + pL */
    movsd 160(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)

    /* FL2 = FL0*vL */
    movsd 160(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)

    /* FL3 = FL0*wL */
    movsd 160(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)

    /* FL4 = (EL+pL)*uL */
    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)

    /* FR0 = rhoR*uR */
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)

    /* FR1 = FR0*uR + pR */
    movsd 200(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)

    /* FR2 = FR0*vR */
    movsd 200(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)

    /* FR3 = FR0*wR */
    movsd 200(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)

    /* FR4 = (ER+pR)*uR */
    movsd 152(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)

    /* NL = SL - uL ; NR = SR - uR */
    movsd 128(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)   /* NL */

    movsd 136(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)   /* NR */

    /* qstar = (rhoR*uR*NR - rhoL*uL*NL + pL - pR) / (rhoR*NR - rhoL*NL)
       (since S_R - u_R = NR and S_L - u_L = NL) */
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0     /* rhoR*uR */
    mulsd 256(%rsp), %xmm0    /* * NR */
    movsd %xmm0, 288(%rsp)    /* temp term1 */

    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1      /* rhoL*uL */
    mulsd 248(%rsp), %xmm1    /* * NL */

    movsd 288(%rsp), %xmm0
    subsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0     /* +pL */
    subsd 88(%rsp), %xmm0     /* -pR */
    movsd %xmm0, 288(%rsp)    /* numerator */

    movsd 56(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0    /* rhoR*NR */
    movsd 0(%rsp), %xmm1
    mulsd 248(%rsp), %xmm1    /* rhoL*NL */
    subsd %xmm1, %xmm0        /* denom */

    movsd 288(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 240(%rsp)    /* qstar */

    /* DL = SL - qstar ; DR = SR - qstar */
    movsd 128(%rsp), %xmm0
    subsd 240(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)    /* DL */

    movsd 136(%rsp), %xmm0
    subsd 240(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)    /* DR */

    /* pstar = rhoL*NL*(qstar-uL) + pL */
    movsd 240(%rsp), %xmm0
    subsd 8(%rsp), %xmm0      /* qstar - uL */
    movsd 0(%rsp), %xmm1
    mulsd 248(%rsp), %xmm1    /* rhoL*NL */
    mulsd %xmm0, %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)    /* pstar */

    /* UstarL0 = rhoL*NL/DL */
    movsd 0(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)

    /* UstarL1 = UstarL0*qstar */
    movsd 288(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)

    /* UstarL2 = rhoL*vL*NL/DL */
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)

    /* UstarL3 = rhoL*wL*NL/DL */
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)

    /* UstarL4 = (EL*NL + pstar*qstar - pL*uL)/DL */
    movsd 144(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd 240(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)

    /* UstarR0 = rhoR*NR/DR */
    movsd 56(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)

    /* UstarR1 = UstarR0*qstar */
    movsd 328(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)

    /* UstarR2 = rhoR*vR*NR/DR */
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)

    /* UstarR3 = rhoR*wR*NR/DR */
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)

    /* UstarR4 = (ER*NR + pstar*qstar - pR*uR)/DR */
    movsd 152(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd 240(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)

    /* shock flags: shock[f] (cell f-1) and shock[f+1] (cell f) */
    mov %r10, %rax
    mov (%rcx,%rax,8), %r14
    lea 1(%r10), %rax
    mov (%rcx,%rax,8), %r15
    or %r14, %r15              /* nonzero if either set */

    mov %r10, %rax
    imul $5, %rax, %rax
    lea (%r9,%rax,8), %r14      /* flux output pointer */

    test %r8, %r8
    jz .do_hllc
    test %r15, %r15
    jz .do_hllc

    /* ---- HLLE ---- */
    xorpd %xmm2, %xmm2
    movsd 128(%rsp), %xmm0      /* SL */
    comisd %xmm2, %xmm0
    jbe .hlle_check2
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .next_face

.hlle_check2:
    xorpd %xmm2, %xmm2
    movsd 136(%rsp), %xmm0      /* SR */
    comisd %xmm2, %xmm0
    jae .hlle_mid
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .next_face

.hlle_mid:
    movsd 136(%rsp), %xmm15     /* SR */
    movsd 128(%rsp), %xmm14     /* SL */
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13        /* SR-SL */

    /* component 0: (SR*FL0 - SL*FR0 + SR*SL*(rhoR-rhoL)) / (SR-SL) */
    movsd 160(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 200(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 56(%rsp), %xmm2
    subsd 0(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 0(%r14)

    /* component 1: U1 = rho*u */
    movsd 168(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 208(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 8(%r14)

    /* component 2: U2 = rho*v */
    movsd 176(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 216(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    movsd 0(%rsp), %xmm3
    mulsd 16(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 16(%r14)

    /* component 3: U3 = rho*w */
    movsd 184(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 224(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    movsd 0(%rsp), %xmm3
    mulsd 24(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 24(%r14)

    /* component 4: U4 = E */
    movsd 192(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 232(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm14, %xmm1
    movsd 152(%rsp), %xmm2
    subsd 144(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 32(%r14)

    jmp .next_face

.do_hllc:
    xorpd %xmm2, %xmm2
    movsd 128(%rsp), %xmm0      /* SL */
    comisd %xmm2, %xmm0
    jl .hllc_sl_neg
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .next_face

.hllc_sl_neg:
    xorpd %xmm2, %xmm2
    movsd 240(%rsp), %xmm0      /* qstar */
    comisd %xmm2, %xmm0
    jl .hllc_qstar_neg

    /* F = FL + SL*(UstarL - UL) */
    movsd 128(%rsp), %xmm15     /* SL */

    movsd 288(%rsp), %xmm0
    subsd 0(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r14)

    movsd 296(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r14)

    movsd 304(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r14)

    movsd 312(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r14)

    movsd 320(%rsp), %xmm0
    subsd 144(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    jmp .next_face

.hllc_qstar_neg:
    xorpd %xmm2, %xmm2
    movsd 136(%rsp), %xmm0      /* SR */
    comisd %xmm2, %xmm0
    jl .hllc_sr_neg

    /* F = FR + SR*(UstarR - UR) */
    movsd 136(%rsp), %xmm15     /* SR */

    movsd 328(%rsp), %xmm0
    subsd 56(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r14)

    movsd 336(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r14)

    movsd 344(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r14)

    movsd 352(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r14)

    movsd 360(%rsp), %xmm0
    subsd 152(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    jmp .next_face

.hllc_sr_neg:
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .next_face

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

.next_face:
    inc %r10
    jmp .face_loop

.done:
    add $SB_SIZE, %rsp
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
