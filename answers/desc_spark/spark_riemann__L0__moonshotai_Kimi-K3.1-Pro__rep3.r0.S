        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $384, %rsp

        /* Local stack layout:
           0..39    UL
           40..79   UR
           80..119  FL
           120..159 FR
           160..199 US
           200 rL, 208 uL, 216 pL
           224 rR, 232 uR, 240 pR
           248 SL, 256 SR, 264 qs, 272 ps, 280 S
           296 nL, 304 dL, 312 nR, 320 dR
           344 hybrid, 360 tiny
        */

        movq    %rdi, %r13              /* n */
        xorl    %r12d, %r12d            /* f = 0 */
        movq    %rdx, %r14              /* L = qp */
        leaq    56(%rsi), %r15          /* R = qm + 7 */
        movq    %r9, %rbx               /* F = flux */
        movq    %rcx, %rbp              /* &shock[f] */
        movq    %r8, 344(%rsp)
        movsd   %xmm0, 360(%rsp)
        xorpd   %xmm15, %xmm15          /* 0.0 */

.Lface_loop:
        movsd   0(%r14), %xmm0          /* rL */
        movsd   8(%r14), %xmm1          /* uL */
        movsd   32(%r14), %xmm2         /* pL */
        movsd   0(%r15), %xmm3          /* rR */
        movsd   8(%r15), %xmm4          /* uR */
        movsd   32(%r15), %xmm5         /* pR */

        movsd   %xmm0, 200(%rsp)
        movsd   %xmm1, 208(%rsp)
        movsd   %xmm2, 216(%rsp)
        movsd   %xmm3, 224(%rsp)
        movsd   %xmm4, 232(%rsp)
        movsd   %xmm5, 240(%rsp)

        movsd   360(%rsp), %xmm6        /* tiny */

        comisd  %xmm6, %xmm0
        jae     .Lcheck_rR
        comisd  %xmm15, %xmm0
        ja      .Lzero_flux
.Lcheck_rR:
        comisd  %xmm6, %xmm3
        jae     .Lcheck_pL
        comisd  %xmm15, %xmm3
        ja      .Lzero_flux
.Lcheck_pL:
        comisd  %xmm6, %xmm2
        jae     .Lcheck_pR
        comisd  %xmm15, %xmm2
        ja      .Lzero_flux
.Lcheck_pR:
        comisd  %xmm6, %xmm5
        jae     .Lwave_speeds
        comisd  %xmm15, %xmm5
        ja      .Lzero_flux

.Lwave_speeds:
        /* cL = sqrt(gammaL * pL / rL) */
        movsd   40(%r14), %xmm7
        mulsd   %xmm2, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7

        /* cR = sqrt(gammaR * pR / rR) */
        movsd   40(%r15), %xmm8
        mulsd   %xmm5, %xmm8
        divsd   %xmm3, %xmm8
        sqrtsd  %xmm8, %xmm8

        /* SL = min(uL-cL, uR-cR), using the C ternary ordering. */
        movapd  %xmm1, %xmm9
        subsd   %xmm7, %xmm9
        movapd  %xmm4, %xmm10
        subsd   %xmm8, %xmm10
        comisd  %xmm9, %xmm10
        ja      .Lhave_SL
        movapd  %xmm10, %xmm9
.Lhave_SL:
        movsd   %xmm9, 248(%rsp)

        /* SR = max(uL+cL, uR+cR), using the C ternary ordering. */
        movapd  %xmm1, %xmm11
        addsd   %xmm7, %xmm11
        movapd  %xmm4, %xmm12
        addsd   %xmm8, %xmm12
        comisd  %xmm12, %xmm11
        ja      .Lhave_SR
        movapd  %xmm12, %xmm11
.Lhave_SR:
        movsd   %xmm11, 256(%rsp)

        /* UL and FL */
        movsd   %xmm0, 0(%rsp)

        movapd  %xmm0, %xmm7            /* rL*uL */
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 8(%rsp)
        movsd   %xmm7, 80(%rsp)

        movapd  %xmm0, %xmm8
        mulsd   16(%r14), %xmm8
        movsd   %xmm8, 16(%rsp)

        movapd  %xmm0, %xmm9
        mulsd   24(%r14), %xmm9
        movsd   %xmm9, 24(%rsp)

        movapd  %xmm1, %xmm10           /* u2L */
        mulsd   %xmm1, %xmm10
        movsd   16(%r14), %xmm11
        mulsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        movsd   24(%r14), %xmm11
        mulsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10

        movapd  %xmm0, %xmm11
        mulsd   .LC_half(%rip), %xmm11
        mulsd   %xmm11, %xmm10
        addsd   48(%r14), %xmm10
        movsd   %xmm10, 32(%rsp)

        movapd  %xmm7, %xmm11           /* FL[1] */
        mulsd   %xmm1, %xmm11
        addsd   %xmm2, %xmm11
        movsd   %xmm11, 88(%rsp)

        movapd  %xmm7, %xmm11           /* FL[2] */
        mulsd   16(%r14), %xmm11
        movsd   %xmm11, 96(%rsp)

        movapd  %xmm7, %xmm11           /* FL[3] */
        mulsd   24(%r14), %xmm11
        movsd   %xmm11, 104(%rsp)

        movapd  %xmm10, %xmm11          /* FL[4] */
        addsd   %xmm2, %xmm11
        mulsd   %xmm1, %xmm11
        movsd   %xmm11, 112(%rsp)

        /* UR and FR */
        movsd   %xmm3, 40(%rsp)

        movapd  %xmm3, %xmm7            /* rR*uR */
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, 48(%rsp)
        movsd   %xmm7, 120(%rsp)

        movapd  %xmm3, %xmm8
        mulsd   16(%r15), %xmm8
        movsd   %xmm8, 56(%rsp)

        movapd  %xmm3, %xmm9
        mulsd   24(%r15), %xmm9
        movsd   %xmm9, 64(%rsp)

        movapd  %xmm4, %xmm10           /* u2R */
        mulsd   %xmm4, %xmm10
        movsd   16(%r15), %xmm11
        mulsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        movsd   24(%r15), %xmm11
        mulsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10

        movapd  %xmm3, %xmm11
        mulsd   .LC_half(%rip), %xmm11
        mulsd   %xmm11, %xmm10
        addsd   48(%r15), %xmm10
        movsd   %xmm10, 72(%rsp)

        movapd  %xmm7, %xmm11           /* FR[1] */
        mulsd   %xmm4, %xmm11
        addsd   %xmm5, %xmm11
        movsd   %xmm11, 128(%rsp)

        movapd  %xmm7, %xmm11           /* FR[2] */
        mulsd   16(%r15), %xmm11
        movsd   %xmm11, 136(%rsp)

        movapd  %xmm7, %xmm11           /* FR[3] */
        mulsd   24(%r15), %xmm11
        movsd   %xmm11, 144(%rsp)

        movapd  %xmm10, %xmm11          /* FR[4] */
        addsd   %xmm5, %xmm11
        mulsd   %xmm4, %xmm11
        movsd   %xmm11, 152(%rsp)

        /* Hybrid HLL path, selected only next to a marked shock. */
        cmpq    $0, 344(%rsp)
        je      .Lregular_path
        movq    0(%rbp), %rax
        orq     8(%rbp), %rax
        je      .Lregular_path

        movsd   248(%rsp), %xmm6
        comisd  %xmm15, %xmm6
        ja      .Lcopy_FL               /* SL > 0 */

        movsd   256(%rsp), %xmm7
        comisd  %xmm7, %xmm15
        ja      .Lcopy_FR               /* SR < 0 */

        movsd   256(%rsp), %xmm6        /* SR */
        movsd   248(%rsp), %xmm7        /* SL */
        movapd  %xmm6, %xmm8
        mulsd   %xmm7, %xmm8            /* SR*SL */
        movapd  %xmm6, %xmm9
        subsd   %xmm7, %xmm9            /* SR-SL */

        xorl    %eax, %eax
.Lhll_loop:
        movapd  %xmm6, %xmm0
        mulsd   80(%rsp,%rax), %xmm0
        movapd  %xmm7, %xmm1
        mulsd   120(%rsp,%rax), %xmm1
        subsd   %xmm1, %xmm0

        movsd   40(%rsp,%rax), %xmm2
        subsd   0(%rsp,%rax), %xmm2
        mulsd   %xmm8, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, (%rbx,%rax)

        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhll_loop
        jmp     .Lnext_face

.Lregular_path:
        movsd   248(%rsp), %xmm6
        comisd  %xmm15, %xmm6
        jae     .Lcopy_FL               /* SL >= 0 */

        /* Contact-wave speed qs. */
        movsd   256(%rsp), %xmm0
        subsd   232(%rsp), %xmm0        /* SR-uR */
        movapd  %xmm0, %xmm1
        mulsd   224(%rsp), %xmm1        /* rR*(SR-uR) */
        movsd   120(%rsp), %xmm2        /* rR*uR */
        mulsd   %xmm0, %xmm2

        movsd   248(%rsp), %xmm3
        subsd   208(%rsp), %xmm3        /* SL-uL */
        movapd  %xmm3, %xmm4
        mulsd   200(%rsp), %xmm4        /* rL*(SL-uL) */
        movsd   80(%rsp), %xmm5         /* rL*uL */
        mulsd   %xmm3, %xmm5

        subsd   %xmm5, %xmm2
        addsd   216(%rsp), %xmm2
        subsd   240(%rsp), %xmm2
        subsd   %xmm4, %xmm1
        divsd   %xmm1, %xmm2
        movsd   %xmm2, 264(%rsp)        /* qs */

        movsd   %xmm3, 296(%rsp)        /* nL = SL-uL */
        movsd   248(%rsp), %xmm6
        subsd   %xmm2, %xmm6
        movsd   %xmm6, 304(%rsp)        /* dL = SL-qs */

        movsd   %xmm0, 312(%rsp)        /* nR = SR-uR */
        movsd   256(%rsp), %xmm7
        subsd   %xmm2, %xmm7
        movsd   %xmm7, 320(%rsp)        /* dR = SR-qs */

        /* ps = rL*nL*(qs-uL) + pL */
        movsd   200(%rsp), %xmm4
        mulsd   296(%rsp), %xmm4
        movapd  %xmm2, %xmm5
        subsd   208(%rsp), %xmm5
        mulsd   %xmm5, %xmm4
        addsd   216(%rsp), %xmm4
        movsd   %xmm4, 272(%rsp)

        comisd  %xmm15, %xmm2
        jae     .Lhllc_left             /* qs >= 0 */

        movsd   256(%rsp), %xmm6
        comisd  %xmm15, %xmm6
        jae     .Lhllc_right            /* SR >= 0 */
        jmp     .Lcopy_FR

.Lhllc_left:
        movsd   0(%rsp), %xmm0
        mulsd   296(%rsp), %xmm0
        divsd   304(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
        mulsd   264(%rsp), %xmm0
        movsd   %xmm0, 168(%rsp)

        movsd   16(%rsp), %xmm0
        mulsd   296(%rsp), %xmm0
        divsd   304(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)

        movsd   24(%rsp), %xmm0
        mulsd   296(%rsp), %xmm0
        divsd   304(%rsp), %xmm0
        movsd   %xmm0, 184(%rsp)

        movsd   32(%rsp), %xmm0
        mulsd   296(%rsp), %xmm0
        divsd   304(%rsp), %xmm0

        movsd   272(%rsp), %xmm1
        mulsd   264(%rsp), %xmm1
        movsd   216(%rsp), %xmm2
        mulsd   208(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   304(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 192(%rsp)

        movsd   248(%rsp), %xmm0
        movsd   %xmm0, 280(%rsp)        /* S = SL */
        leaq    0(%rsp), %rax           /* U = UL */
        leaq    80(%rsp), %rdx          /* FF = FL */
        jmp     .Lstar_flux

.Lhllc_right:
        movsd   40(%rsp), %xmm0
        mulsd   312(%rsp), %xmm0
        divsd   320(%rsp), %xmm0
        movsd   %xmm0, 160(%rsp)
        mulsd   264(%rsp), %xmm0
        movsd   %xmm0, 168(%rsp)

        movsd   56(%rsp), %xmm0
        mulsd   312(%rsp), %xmm0
        divsd   320(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)

        movsd   64(%rsp), %xmm0
        mulsd   312(%rsp), %xmm0
        divsd   320(%rsp), %xmm0
        movsd   %xmm0, 184(%rsp)

        movsd   72(%rsp), %xmm0
        mulsd   312(%rsp), %xmm0
        divsd   320(%rsp), %xmm0

        movsd   272(%rsp), %xmm1
        mulsd   264(%rsp), %xmm1
        movsd   240(%rsp), %xmm2
        mulsd   232(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   320(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 192(%rsp)

        movsd   256(%rsp), %xmm0
        movsd   %xmm0, 280(%rsp)        /* S = SR */
        leaq    40(%rsp), %rax          /* U = UR */
        leaq    120(%rsp), %rdx         /* FF = FR */

.Lstar_flux:
        xorl    %ecx, %ecx
.Lstar_loop:
        movsd   (%rdx,%rcx), %xmm0
        movsd   280(%rsp), %xmm1
        movsd   160(%rsp,%rcx), %xmm2
        subsd   (%rax,%rcx), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rbx,%rcx)

        addq    $8, %rcx
        cmpq    $40, %rcx
        jne     .Lstar_loop
        jmp     .Lnext_face

.Lcopy_FL:
        movupd  80(%rsp), %xmm0
        movupd  %xmm0, 0(%rbx)
        movupd  96(%rsp), %xmm0
        movupd  %xmm0, 16(%rbx)
        movsd   112(%rsp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lnext_face

.Lcopy_FR:
        movupd  120(%rsp), %xmm0
        movupd  %xmm0, 0(%rbx)
        movupd  136(%rsp), %xmm0
        movupd  %xmm0, 16(%rbx)
        movsd   152(%rsp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lnext_face

.Lzero_flux:
        movupd  %xmm15, 0(%rbx)
        movupd  %xmm15, 16(%rbx)
        movsd   %xmm15, 32(%rbx)

.Lnext_face:
        addq    $1, %r12
        addq    $56, %r14
        addq    $56, %r15
        addq    $40, %rbx
        addq    $8, %rbp
        cmpq    %r13, %r12
        jle     .Lface_loop

        addq    $384, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .p2align 3
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
