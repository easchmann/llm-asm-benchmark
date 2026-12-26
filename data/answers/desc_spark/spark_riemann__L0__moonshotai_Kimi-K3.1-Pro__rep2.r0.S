    .section .rodata
    .align 8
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
     * Local stack layout:
     *     0  rL             8  uL            16  pL
     *    24  rR            32  uR            40  pR
     *    48  SL            56  SR            64  qs
     *    72  ps            80  S             88  nL/nR
     *    96  dL/dR        104  U pointer    112  FF pointer
     *   128  UL[5]        168  UR[5]
     *   208  FL[5]        248  FR[5]
     *   288  US[5]        328  tiny
     */
    subq    $360, %rsp
    movsd   %xmm0, 328(%rsp)

    movq    %rdx, %r10              /* L = qp */
    leaq    56(%rsi), %r11          /* R = qm + 7 */
    leaq    1(%rdi), %rdi           /* n + 1 faces */

.Lface_loop:
    movsd   0(%r10), %xmm1          /* rL */
    movsd   %xmm1, 0(%rsp)
    movsd   8(%r10), %xmm2          /* uL */
    movsd   %xmm2, 8(%rsp)
    movsd   32(%r10), %xmm3         /* pL */
    movsd   %xmm3, 16(%rsp)
    movsd   0(%r11), %xmm4          /* rR */
    movsd   %xmm4, 24(%rsp)
    movsd   8(%r11), %xmm5          /* uR */
    movsd   %xmm5, 32(%rsp)
    movsd   32(%r11), %xmm6         /* pR */
    movsd   %xmm6, 40(%rsp)

    /* Vacuum/tiny-state test. */
    pxor    %xmm15, %xmm15
    movsd   328(%rsp), %xmm0

    ucomisd %xmm0, %xmm1            /* rL < tiny */
    jp      .Lcheck_rR
    jae     .Lcheck_rR
    ucomisd %xmm15, %xmm1           /* rL > 0 */
    ja      .Lzero_flux

.Lcheck_rR:
    ucomisd %xmm0, %xmm4            /* rR < tiny */
    jp      .Lcheck_pL
    jae     .Lcheck_pL
    ucomisd %xmm15, %xmm4           /* rR > 0 */
    ja      .Lzero_flux

.Lcheck_pL:
    ucomisd %xmm0, %xmm3            /* pL < tiny */
    jp      .Lcheck_pR
    jae     .Lcheck_pR
    ucomisd %xmm15, %xmm3           /* pL > 0 */
    ja      .Lzero_flux

.Lcheck_pR:
    ucomisd %xmm0, %xmm6            /* pR < tiny */
    jp      .Lstates_ok
    jae     .Lstates_ok
    ucomisd %xmm15, %xmm6           /* pR > 0 */
    ja      .Lzero_flux

.Lstates_ok:
    /* cL = sqrt(gammaL * pL / rL). */
    movsd   40(%r10), %xmm7
    mulsd   %xmm3, %xmm7
    divsd   %xmm1, %xmm7
    sqrtsd  %xmm7, %xmm7

    /* cR = sqrt(gammaR * pR / rR). */
    movsd   40(%r11), %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm4, %xmm8
    sqrtsd  %xmm8, %xmm8

    /* SL = uL-cL < uR-cR ? uL-cL : uR-cR. */
    movsd   %xmm2, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm5, %xmm10
    subsd   %xmm8, %xmm10
    minsd   %xmm10, %xmm9
    movsd   %xmm9, 48(%rsp)

    /* SR = uL+cL > uR+cR ? uL+cL : uR+cR. */
    movsd   %xmm2, %xmm11
    addsd   %xmm7, %xmm11
    movsd   %xmm5, %xmm12
    addsd   %xmm8, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, 56(%rsp)

    /* UL and the left conserved state. */
    movsd   %xmm1, 128(%rsp)        /* UL[0] = rL */

    movsd   %xmm1, %xmm13
    mulsd   %xmm2, %xmm13           /* rL*uL */
    movsd   %xmm13, 136(%rsp)       /* UL[1] */
    movsd   %xmm13, 208(%rsp)       /* FL[0] */

    movsd   %xmm1, %xmm7
    mulsd   16(%r10), %xmm7
    movsd   %xmm7, 144(%rsp)        /* UL[2] */

    movsd   %xmm1, %xmm7
    mulsd   24(%r10), %xmm7
    movsd   %xmm7, 152(%rsp)        /* UL[3] */

    /* u2L = ux*ux + uy*uy + uz*uz. */
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   16(%r10), %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   24(%r10), %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7

    movsd   .LC_half(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    mulsd   %xmm7, %xmm8
    addsd   48(%r10), %xmm8
    movsd   %xmm8, 160(%rsp)        /* UL[4] */

    /* FL. */
    movsd   %xmm13, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    movsd   %xmm7, 216(%rsp)        /* FL[1] */

    movsd   %xmm13, %xmm7
    mulsd   16(%r10), %xmm7
    movsd   %xmm7, 224(%rsp)        /* FL[2] */

    movsd   %xmm13, %xmm7
    mulsd   24(%r10), %xmm7
    movsd   %xmm7, 232(%rsp)        /* FL[3] */

    movsd   160(%rsp), %xmm7
    addsd   %xmm3, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 240(%rsp)        /* FL[4] */

    /* UR and the right conserved state. */
    movsd   %xmm4, 168(%rsp)        /* UR[0] = rR */

    movsd   %xmm4, %xmm14
    mulsd   %xmm5, %xmm14           /* rR*uR */
    movsd   %xmm14, 176(%rsp)       /* UR[1] */
    movsd   %xmm14, 248(%rsp)       /* FR[0] */

    movsd   %xmm4, %xmm7
    mulsd   16(%r11), %xmm7
    movsd   %xmm7, 184(%rsp)        /* UR[2] */

    movsd   %xmm4, %xmm7
    mulsd   24(%r11), %xmm7
    movsd   %xmm7, 192(%rsp)        /* UR[3] */

    /* u2R = ux*ux + uy*uy + uz*uz. */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   16(%r11), %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   24(%r11), %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7

    movsd   .LC_half(%rip), %xmm8
    mulsd   %xmm4, %xmm8
    mulsd   %xmm7, %xmm8
    addsd   48(%r11), %xmm8
    movsd   %xmm8, 200(%rsp)        /* UR[4] */

    /* FR. */
    movsd   %xmm14, %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 256(%rsp)        /* FR[1] */

    movsd   %xmm14, %xmm7
    mulsd   16(%r11), %xmm7
    movsd   %xmm7, 264(%rsp)        /* FR[2] */

    movsd   %xmm14, %xmm7
    mulsd   24(%r11), %xmm7
    movsd   %xmm7, 272(%rsp)        /* FR[3] */

    movsd   200(%rsp), %xmm7
    addsd   %xmm6, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm7, 280(%rsp)        /* FR[4] */

    /* Select hybrid HLL when either adjacent cell is a shock. */
    testq   %r8, %r8
    je      .Lregular_path
    movq    (%rcx), %rax
    orq     8(%rcx), %rax
    je      .Lregular_path

    pxor    %xmm15, %xmm15
    movsd   48(%rsp), %xmm0
    ucomisd %xmm15, %xmm0
    ja      .Lcopy_FL               /* SL > 0 */

    movsd   56(%rsp), %xmm1
    ucomisd %xmm15, %xmm1
    jp      .Lhll_flux
    jb      .Lcopy_FR               /* SR < 0 */

.Lhll_flux:
    movsd   56(%rsp), %xmm0         /* SR */
    movsd   48(%rsp), %xmm1         /* SL */
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2            /* SR*SL */
    movsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3            /* SR-SL */

    xorl    %eax, %eax
.Lhll_loop:
    movsd   %xmm0, %xmm4
    mulsd   208(%rsp,%rax,1), %xmm4 /* SR*FL[v] */

    movsd   %xmm1, %xmm5
    mulsd   248(%rsp,%rax,1), %xmm5 /* SL*FR[v] */
    subsd   %xmm5, %xmm4

    movsd   168(%rsp,%rax,1), %xmm5
    subsd   128(%rsp,%rax,1), %xmm5 /* UR[v]-UL[v] */
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, (%r9,%rax,1)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhll_loop
    jmp     .Lnext_face

.Lregular_path:
    pxor    %xmm15, %xmm15
    movsd   48(%rsp), %xmm0
    ucomisd %xmm15, %xmm0
    jae     .Lcopy_FL               /* SL >= 0 */

    /* A = SR-uR, B = SL-uL. */
    movsd   56(%rsp), %xmm0
    subsd   32(%rsp), %xmm0         /* A */
    movsd   48(%rsp), %xmm1
    subsd   8(%rsp), %xmm1          /* B */

    /* Numerator of qs. */
    movsd   24(%rsp), %xmm2
    mulsd   32(%rsp), %xmm2
    mulsd   %xmm0, %xmm2            /* rR*uR*A */

    movsd   0(%rsp), %xmm3
    mulsd   8(%rsp), %xmm3
    mulsd   %xmm1, %xmm3            /* rL*uL*B */

    subsd   %xmm3, %xmm2
    addsd   16(%rsp), %xmm2
    subsd   40(%rsp), %xmm2

    /* Denominator of qs. */
    movsd   24(%rsp), %xmm4
    mulsd   %xmm0, %xmm4            /* rR*A */
    movsd   0(%rsp), %xmm5
    mulsd   %xmm1, %xmm5            /* rL*B */
    subsd   %xmm5, %xmm4

    divsd   %xmm4, %xmm2
    movsd   %xmm2, 64(%rsp)         /* qs */

    /* ps = rL*nL*(qs-uL) + pL, with nL = B. */
    movsd   %xmm2, %xmm3
    subsd   8(%rsp), %xmm3
    movsd   0(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm3, %xmm4
    addsd   16(%rsp), %xmm4
    movsd   %xmm4, 72(%rsp)         /* ps */

    pxor    %xmm15, %xmm15
    ucomisd %xmm15, %xmm2
    jae     .Lleft_star             /* qs >= 0 */

    movsd   56(%rsp), %xmm0
    ucomisd %xmm15, %xmm0
    jae     .Lright_star            /* SR >= 0 */
    jmp     .Lcopy_FR

.Lleft_star:
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)         /* S = SL */
    leaq    128(%rsp), %rax
    movq    %rax, 104(%rsp)         /* U = UL */
    leaq    208(%rsp), %rax
    movq    %rax, 112(%rsp)         /* FF = FL */

    movsd   48(%rsp), %xmm1
    subsd   8(%rsp), %xmm1          /* nL = SL-uL */
    movsd   %xmm1, 88(%rsp)
    movsd   48(%rsp), %xmm3
    subsd   64(%rsp), %xmm3         /* dL = SL-qs */
    movsd   %xmm3, 96(%rsp)

    movsd   128(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, 288(%rsp)        /* US[0] */
    mulsd   64(%rsp), %xmm4
    movsd   %xmm4, 296(%rsp)        /* US[1] = US[0]*qs */

    movsd   144(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, 304(%rsp)        /* US[2] */

    movsd   152(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, 312(%rsp)        /* US[3] */

    movsd   160(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4            /* UL[4]*nL/dL */

    movsd   72(%rsp), %xmm5
    mulsd   64(%rsp), %xmm5         /* ps*qs */
    movsd   16(%rsp), %xmm6
    mulsd   8(%rsp), %xmm6          /* pL*uL */
    subsd   %xmm6, %xmm5
    divsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 320(%rsp)        /* US[4] */
    jmp     .Lhllc_output

.Lright_star:
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 80(%rsp)         /* S = SR */
    leaq    168(%rsp), %rax
    movq    %rax, 104(%rsp)         /* U = UR */
    leaq    248(%rsp), %rax
    movq    %rax, 112(%rsp)         /* FF = FR */

    movsd   56(%rsp), %xmm1
    subsd   32(%rsp), %xmm1         /* nR = SR-uR */
    movsd   %xmm1, 88(%rsp)
    movsd   56(%rsp), %xmm3
    subsd   64(%rsp), %xmm3         /* dR = SR-qs */
    movsd   %xmm3, 96(%rsp)

    movsd   168(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, 288(%rsp)        /* US[0] */
    mulsd   64(%rsp), %xmm4
    movsd   %xmm4, 296(%rsp)        /* US[1] */

    movsd   184(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, 304(%rsp)        /* US[2] */

    movsd   192(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, 312(%rsp)        /* US[3] */

    movsd   200(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4            /* UR[4]*nR/dR */

    movsd   72(%rsp), %xmm5
    mulsd   64(%rsp), %xmm5         /* ps*qs */
    movsd   40(%rsp), %xmm6
    mulsd   32(%rsp), %xmm6         /* pR*uR */
    subsd   %xmm6, %xmm5
    divsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 320(%rsp)        /* US[4] */

.Lhllc_output:
    movq    104(%rsp), %rax         /* U */
    movq    112(%rsp), %rdx         /* FF */
    movsd   80(%rsp), %xmm0         /* S */
    xorl    %esi, %esi

.Lhllc_loop:
    movsd   (%rdx,%rsi,1), %xmm2    /* FF[v] */
    movsd   288(%rsp,%rsi,1), %xmm1
    subsd   (%rax,%rsi,1), %xmm1    /* US[v]-U[v] */
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rsi,1)

    addq    $8, %rsi
    cmpq    $40, %rsi
    jne     .Lhllc_loop
    jmp     .Lnext_face

.Lcopy_FL:
    leaq    208(%rsp), %rax
    jmp     .Lcopy_five

.Lcopy_FR:
    leaq    248(%rsp), %rax

.Lcopy_five:
    xorl    %edx, %edx
.Lcopy_loop:
    movsd   (%rax,%rdx,1), %xmm0
    movsd   %xmm0, (%r9,%rdx,1)
    addq    $8, %rdx
    cmpq    $40, %rdx
    jne     .Lcopy_loop
    jmp     .Lnext_face

.Lzero_flux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext_face:
    addq    $56, %r10
    addq    $56, %r11
    addq    $40, %r9
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lface_loop

    addq    $360, %rsp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
