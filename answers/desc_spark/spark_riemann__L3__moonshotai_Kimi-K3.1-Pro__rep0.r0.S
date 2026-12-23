.section .rodata
.p2align 3
.LC_half:
    .double 0.5

.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    /*
     * Arguments:
     *   rdi  = n
     *   rsi  = qm
     *   rdx  = qp
     *   rcx  = shock
     *   r8   = hybrid
     *   xmm0 = tiny
     *   r9   = flux
     *
     * The loop uses:
     *   rdx = right-face state of cell f-1
     *   rsi = left-face state of cell f
     *   rcx = &shock[f]
     *   r9  = &flux[5*f]
     *   rdi = number of faces remaining
     */
    subq    $432, %rsp
    movsd   %xmm0, 0(%rsp)          /* tiny */
    addq    $56, %rsi               /* qm + 7 doubles: cell 0 */
    incq    %rdi                    /* n+1 faces */

.Lface_loop:
    /* Load the left state. */
    movsd   0(%rdx), %xmm0
    movsd   %xmm0, 8(%rsp)          /* rhoL */
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, 16(%rsp)         /* uL */
    movsd   16(%rdx), %xmm0
    movsd   %xmm0, 24(%rsp)         /* vL */
    movsd   24(%rdx), %xmm0
    movsd   %xmm0, 32(%rsp)         /* wL */
    movsd   32(%rdx), %xmm0
    movsd   %xmm0, 40(%rsp)         /* pL */
    movsd   40(%rdx), %xmm0
    movsd   %xmm0, 48(%rsp)         /* gammaL */
    movsd   48(%rdx), %xmm0
    movsd   %xmm0, 56(%rsp)         /* internal energy/volume L */

    /* Load the right state. */
    movsd   0(%rsi), %xmm0
    movsd   %xmm0, 64(%rsp)         /* rhoR */
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, 72(%rsp)         /* uR */
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, 80(%rsp)         /* vR */
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, 88(%rsp)         /* wR */
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, 96(%rsp)         /* pR */
    movsd   40(%rsi), %xmm0
    movsd   %xmm0, 104(%rsp)        /* gammaR */
    movsd   48(%rsi), %xmm0
    movsd   %xmm0, 112(%rsp)        /* internal energy/volume R */

    /* Zero flux if 0 < density or pressure < tiny on either side. */
    xorpd   %xmm1, %xmm1

    movsd   8(%rsp), %xmm0
    comisd  0(%rsp), %xmm0
    jae     .Lcheck_pl
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux

.Lcheck_pl:
    movsd   40(%rsp), %xmm0
    comisd  0(%rsp), %xmm0
    jae     .Lcheck_rr
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux

.Lcheck_rr:
    movsd   64(%rsp), %xmm0
    comisd  0(%rsp), %xmm0
    jae     .Lcheck_pr
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux

.Lcheck_pr:
    movsd   96(%rsp), %xmm0
    comisd  0(%rsp), %xmm0
    jae     .Lstates_ok
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux

.Lstates_ok:
    /* Sound speeds. */
    movsd   48(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    divsd   8(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)        /* cL */

    movsd   104(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   64(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 128(%rsp)        /* cR */

    /* Davis estimates SL and SR. */
    movsd   16(%rsp), %xmm0
    subsd   120(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)        /* SL */

    movsd   16(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    addsd   128(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)        /* SR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2)+internalL. */
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   56(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)        /* EL */
    movsd   %xmm0, 200(%rsp)        /* UL[4] */

    /* ER. */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)        /* ER */
    movsd   %xmm0, 240(%rsp)        /* UR[4] */

    /* Left conserved state. */
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)        /* UL[0] */

    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)        /* UL[1] = rhoL*uL */

    movsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)        /* UL[2] */

    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)        /* UL[3] */

    /* Right conserved state. */
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)        /* UR[0] */

    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)        /* UR[1] = rhoR*uR */

    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)        /* UR[2] */

    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)        /* UR[3] */

    /* Left physical flux. */
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)        /* FL[0] */

    mulsd   16(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)        /* FL[1] */

    movsd   176(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)        /* FL[2] */

    movsd   176(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)        /* FL[3] */

    movsd   152(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)        /* FL[4] */

    /* Right physical flux. */
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)        /* FR[0] */

    mulsd   72(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)        /* FR[1] */

    movsd   216(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)        /* FR[2] */

    movsd   216(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)        /* FR[3] */

    movsd   160(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)        /* FR[4] */

    /* Select HLLE when requested and either adjacent shock flag is set. */
    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %r10
    orq     8(%rcx), %r10
    jnz     .Lhlle

.Lhllc:
    /* SL >= 0: left physical flux. */
    xorpd   %xmm1, %xmm1
    movsd   136(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lleft_flux

    /*
     * Contact speed:
     * A = SR-uR, B = SL-uL.
     * qs = (rhoR*uR*A-rhoL*uL*B+pL-pR)/(rhoR*A-rhoL*B).
     */
    movsd   144(%rsp), %xmm2
    subsd   72(%rsp), %xmm2         /* A */
    movsd   136(%rsp), %xmm3
    subsd   16(%rsp), %xmm3         /* B */

    movsd   64(%rsp), %xmm4
    mulsd   %xmm2, %xmm4            /* rhoR*A */
    movsd   8(%rsp), %xmm5
    mulsd   %xmm3, %xmm5            /* rhoL*B */
    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6            /* denominator */

    movsd   216(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    addsd   40(%rsp), %xmm0
    subsd   96(%rsp), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 328(%rsp)        /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL. */
    movsd   %xmm0, %xmm1
    subsd   16(%rsp), %xmm1
    movsd   8(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   40(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)        /* ps */

    xorpd   %xmm1, %xmm1
    movsd   328(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lstar_left

    movsd   144(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lstar_right
    jmp     .Lright_flux

.Lstar_left:
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)        /* S = SL */
    leaq    8(%rsp), %r10           /* left raw state */
    leaq    168(%rsp), %r11         /* left conserved state */
    leaq    248(%rsp), %rax         /* left physical flux */
    jmp     .Lstar_common

.Lstar_right:
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)        /* S = SR */
    leaq    64(%rsp), %r10          /* right raw state */
    leaq    208(%rsp), %r11         /* right conserved state */
    leaq    288(%rsp), %rax         /* right physical flux */

.Lstar_common:
    /* r = (S-u)/(S-qs). */
    movsd   344(%rsp), %xmm0
    subsd   328(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)        /* S-qs */

    movsd   344(%rsp), %xmm1
    subsd   8(%r10), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 352(%rsp)        /* r */

    /* Star density and star x-momentum. */
    movsd   0(%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 368(%rsp)        /* star[0] = rho*r */

    movsd   %xmm2, %xmm3
    mulsd   328(%rsp), %xmm3
    movsd   %xmm3, 376(%rsp)        /* star[1] = rho*r*qs */

    /* Star transverse momenta. */
    movsd   16(%r11), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 384(%rsp)        /* star[2] = rho*v*r */

    movsd   24(%r11), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 392(%rsp)        /* star[3] = rho*w*r */

    /* Star energy. */
    movsd   32(%r11), %xmm3
    mulsd   %xmm1, %xmm3            /* E*r */

    movsd   336(%rsp), %xmm4
    mulsd   328(%rsp), %xmm4        /* ps*qs */
    movsd   32(%r10), %xmm5
    mulsd   8(%r10), %xmm5          /* pressure*u */
    subsd   %xmm5, %xmm4
    divsd   360(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, 400(%rsp)        /* star[4] */

    /* flux = physical flux + S*(star-conserved), component 0. */
    movsd   0(%rax), %xmm0
    movsd   368(%rsp), %xmm1
    subsd   0(%r11), %xmm1
    mulsd   344(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r9)

    /* Component 1. */
    movsd   8(%rax), %xmm0
    movsd   376(%rsp), %xmm1
    subsd   8(%r11), %xmm1
    mulsd   344(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r9)

    /* Component 2. */
    movsd   16(%rax), %xmm0
    movsd   384(%rsp), %xmm1
    subsd   16(%r11), %xmm1
    mulsd   344(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r9)

    /* Component 3. */
    movsd   24(%rax), %xmm0
    movsd   392(%rsp), %xmm1
    subsd   24(%r11), %xmm1
    mulsd   344(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r9)

    /* Component 4. */
    movsd   32(%rax), %xmm0
    movsd   400(%rsp), %xmm1
    subsd   32(%r11), %xmm1
    mulsd   344(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Ladvance

.Lhlle:
    xorpd   %xmm1, %xmm1

    movsd   136(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    ja      .Lleft_flux             /* SL > 0 */

    movsd   144(%rsp), %xmm0
    comisd  %xmm0, %xmm1
    ja      .Lright_flux            /* SR < 0 */

    movsd   144(%rsp), %xmm7
    subsd   136(%rsp), %xmm7        /* SR-SL */

    /* HLLE component 0. */
    movsd   144(%rsp), %xmm0
    mulsd   248(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   288(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    subsd   168(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 0(%r9)

    /* HLLE component 1. */
    movsd   144(%rsp), %xmm0
    mulsd   256(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   296(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   216(%rsp), %xmm2
    subsd   176(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 8(%r9)

    /* HLLE component 2. */
    movsd   144(%rsp), %xmm0
    mulsd   264(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   304(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   224(%rsp), %xmm2
    subsd   184(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 16(%r9)

    /* HLLE component 3. */
    movsd   144(%rsp), %xmm0
    mulsd   272(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   312(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   232(%rsp), %xmm2
    subsd   192(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 24(%r9)

    /* HLLE component 4. */
    movsd   144(%rsp), %xmm0
    mulsd   280(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   320(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   240(%rsp), %xmm2
    subsd   200(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Ladvance

.Lleft_flux:
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Ladvance

.Lright_flux:
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Ladvance

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movups  %xmm0, 0(%r9)
    movups  %xmm0, 16(%r9)
    movsd   %xmm0, 32(%r9)

.Ladvance:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $8, %rcx
    addq    $40, %r9
    decq    %rdi
    jnz     .Lface_loop

    addq    $432, %rsp
    ret

.size spark_riemann, .-spark_riemann
.section .note.GNU-stack,"",@progbits
