        .section .rodata
        .align 8
.LC_half:
        .double 0.5

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        /*
         * Arguments:
         *   rdi   = n
         *   rsi   = qm
         *   rdx   = qp
         *   rcx   = shock
         *   r8    = hybrid
         *   xmm0  = tiny
         *   r9    = flux
         *
         * Local stack layout:
         *     0.. 48: left rho,u,v,w,p,E,c
         *    56..104: right rho,u,v,w,p,E,c
         *   112..144: left conserved state
         *   152..184: right conserved state
         *   192..224: left physical flux
         *   232..264: right physical flux
         *   272: SL, 280: SR, 288: qs, 296: ps, 304: S
         */
        subq    $320, %rsp
        movapd  %xmm0, %xmm15           /* preserve tiny */
        addq    $56, %rsi               /* qm state of cell 0 */
        leaq    1(%rdi), %rax           /* n+1 faces */

.Lface_loop:
        /* A positive density or pressure below tiny gives a zero flux. */
        movsd   0(%rdx), %xmm0
        ucomisd %xmm15, %xmm0
        jb      .Lzero_flux
        movsd   32(%rdx), %xmm1
        ucomisd %xmm15, %xmm1
        jb      .Lzero_flux
        movsd   0(%rsi), %xmm0
        ucomisd %xmm15, %xmm0
        jb      .Lzero_flux
        movsd   32(%rsi), %xmm1
        ucomisd %xmm15, %xmm1
        jb      .Lzero_flux

        /* Load the left state. */
        movsd   0(%rdx), %xmm0          /* rho */
        movsd   8(%rdx), %xmm1          /* u */
        movsd   16(%rdx), %xmm2         /* v */
        movsd   24(%rdx), %xmm3         /* w */
        movsd   32(%rdx), %xmm4         /* p */
        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movsd   %xmm4, 32(%rsp)

        /* Left sound speed. */
        movsd   40(%rdx), %xmm5
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 48(%rsp)

        /* Left total energy. */
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   .LC_half(%rip), %xmm5
        addsd   48(%rdx), %xmm5
        movsd   %xmm5, 40(%rsp)

        /* Left conserved state and physical flux. */
        movsd   %xmm0, 112(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6            /* rho*u */
        movsd   %xmm6, 120(%rsp)
        movsd   %xmm6, 192(%rsp)

        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 128(%rsp)        /* rho*v */

        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 136(%rsp)        /* rho*w */
        movsd   %xmm5, 144(%rsp)        /* E */

        movapd  %xmm6, %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm4, %xmm7
        movsd   %xmm7, 200(%rsp)        /* rho*u*u+p */

        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 208(%rsp)        /* rho*u*v */

        movapd  %xmm6, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 216(%rsp)        /* rho*u*w */

        movapd  %xmm5, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 224(%rsp)        /* (E+p)*u */

        /* Load the right state. */
        movsd   0(%rsi), %xmm0
        movsd   8(%rsi), %xmm1
        movsd   16(%rsi), %xmm2
        movsd   24(%rsi), %xmm3
        movsd   32(%rsi), %xmm4
        movsd   %xmm0, 56(%rsp)
        movsd   %xmm1, 64(%rsp)
        movsd   %xmm2, 72(%rsp)
        movsd   %xmm3, 80(%rsp)
        movsd   %xmm4, 88(%rsp)

        /* Right sound speed. */
        movsd   40(%rsi), %xmm5
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 104(%rsp)

        /* Right total energy. */
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   .LC_half(%rip), %xmm5
        addsd   48(%rsi), %xmm5
        movsd   %xmm5, 96(%rsp)

        /* Right conserved state and physical flux. */
        movsd   %xmm0, 152(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 160(%rsp)
        movsd   %xmm6, 232(%rsp)

        movapd  %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 168(%rsp)

        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 176(%rsp)
        movsd   %xmm5, 184(%rsp)

        movapd  %xmm6, %xmm7
        mulsd   %xmm1, %xmm7
        addsd   %xmm4, %xmm7
        movsd   %xmm7, 240(%rsp)

        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 248(%rsp)

        movapd  %xmm6, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 256(%rsp)

        movapd  %xmm5, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 264(%rsp)

        /* Davis wave-speed estimates. */
        movsd   8(%rsp), %xmm0
        subsd   48(%rsp), %xmm0
        movsd   64(%rsp), %xmm1
        subsd   104(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 272(%rsp)        /* SL */

        movsd   8(%rsp), %xmm0
        addsd   48(%rsp), %xmm0
        movsd   64(%rsp), %xmm1
        addsd   104(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 280(%rsp)        /* SR */

        /* Select HLLE when requested and either adjacent cell is shocked. */
        testq   %r8, %r8
        je      .Lhllc
        movq    (%rcx), %r10
        orq     8(%rcx), %r10
        je      .Lhllc

        xorpd   %xmm1, %xmm1
        movsd   272(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        ja      .Lcopy_left             /* SL > 0 */

        movsd   280(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb      .Lcopy_right            /* SR < 0 */

        /*
         * HLLE:
         * (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
         */
        movsd   280(%rsp), %xmm13       /* SR */
        movsd   272(%rsp), %xmm14       /* SL */
        movapd  %xmm13, %xmm12
        subsd   %xmm14, %xmm12          /* SR-SL */
        movapd  %xmm13, %xmm11
        mulsd   %xmm14, %xmm11          /* SR*SL */
        xorl    %r10d, %r10d

.Lhlle_loop:
        movsd   192(%rsp,%r10,1), %xmm0
        mulsd   %xmm13, %xmm0
        movsd   232(%rsp,%r10,1), %xmm1
        mulsd   %xmm14, %xmm1
        subsd   %xmm1, %xmm0

        movsd   152(%rsp,%r10,1), %xmm2
        subsd   112(%rsp,%r10,1), %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, (%r9,%r10,1)

        addq    $8, %r10
        cmpq    $40, %r10
        jne     .Lhlle_loop
        jmp     .Ladvance

.Lhllc:
        xorpd   %xmm1, %xmm1
        movsd   272(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Lcopy_left             /* SL >= 0 */

        /* A = SR-uR and B = SL-uL. */
        movsd   280(%rsp), %xmm0
        subsd   64(%rsp), %xmm0         /* A */
        movsd   272(%rsp), %xmm1
        subsd   8(%rsp), %xmm1          /* B */

        movsd   56(%rsp), %xmm2
        mulsd   %xmm0, %xmm2            /* rhoR*A */
        movsd   0(%rsp), %xmm3
        mulsd   %xmm1, %xmm3            /* rhoL*B */

        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4            /* qs denominator */

        movsd   160(%rsp), %xmm5
        mulsd   %xmm0, %xmm5            /* rhoR*uR*A */
        movsd   120(%rsp), %xmm6
        mulsd   %xmm1, %xmm6            /* rhoL*uL*B */
        subsd   %xmm6, %xmm5
        addsd   32(%rsp), %xmm5
        subsd   88(%rsp), %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 288(%rsp)        /* qs */

        /* ps = rhoL*(SL-uL)*(qs-uL) + pL. */
        movapd  %xmm5, %xmm6
        subsd   8(%rsp), %xmm6
        mulsd   %xmm6, %xmm3
        addsd   32(%rsp), %xmm3
        movsd   %xmm3, 296(%rsp)

        xorpd   %xmm0, %xmm0
        movsd   288(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jae     .Lhllc_left             /* qs >= 0 */

        movsd   280(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jae     .Lhllc_right            /* qs < 0 && SR >= 0 */
        jmp     .Lcopy_right            /* SR < 0 */

.Lhllc_left:
        movq    %rsp, %r10              /* selected state */
        leaq    112(%rsp), %r11         /* selected conserved state */
        leaq    192(%rsp), %rdi         /* selected physical flux */
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 304(%rsp)        /* S = SL */
        jmp     .Lhllc_star

.Lhllc_right:
        leaq    56(%rsp), %r10
        leaq    152(%rsp), %r11
        leaq    232(%rsp), %rdi
        movsd   280(%rsp), %xmm0
        movsd   %xmm0, 304(%rsp)        /* S = SR */

.Lhllc_star:
        movsd   304(%rsp), %xmm14       /* S */
        movsd   288(%rsp), %xmm13       /* qs */

        /* r = (S-u)/(S-qs). */
        movapd  %xmm14, %xmm0
        subsd   8(%r10), %xmm0
        movapd  %xmm14, %xmm1
        subsd   %xmm13, %xmm1
        divsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm12           /* r */

        /* Mass flux. */
        movsd   0(%r10), %xmm0
        mulsd   %xmm12, %xmm0
        subsd   0(%r11), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   0(%rdi), %xmm0
        movsd   %xmm0, 0(%r9)

        /* X-momentum flux. */
        movsd   0(%r10), %xmm0
        mulsd   %xmm12, %xmm0
        mulsd   %xmm13, %xmm0
        subsd   8(%r11), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   8(%rdi), %xmm0
        movsd   %xmm0, 8(%r9)

        /* Y-momentum flux. */
        movsd   0(%r10), %xmm0
        mulsd   16(%r10), %xmm0
        mulsd   %xmm12, %xmm0
        subsd   16(%r11), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   16(%rdi), %xmm0
        movsd   %xmm0, 16(%r9)

        /* Z-momentum flux. */
        movsd   0(%r10), %xmm0
        mulsd   24(%r10), %xmm0
        mulsd   %xmm12, %xmm0
        subsd   24(%r11), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   24(%rdi), %xmm0
        movsd   %xmm0, 24(%r9)

        /*
         * Energy star state:
         * E*r + (ps*qs-p*u)/(S-qs).
         */
        movsd   40(%r10), %xmm0
        mulsd   %xmm12, %xmm0
        movsd   296(%rsp), %xmm1
        mulsd   %xmm13, %xmm1
        movsd   32(%r10), %xmm2
        mulsd   8(%r10), %xmm2
        subsd   %xmm2, %xmm1
        movapd  %xmm14, %xmm2
        subsd   %xmm13, %xmm2
        divsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0

        subsd   32(%r11), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   32(%rdi), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     .Ladvance

.Lcopy_left:
        leaq    192(%rsp), %r10
        jmp     .Lcopy_selected

.Lcopy_right:
        leaq    232(%rsp), %r10

.Lcopy_selected:
        movups  0(%r10), %xmm0
        movups  %xmm0, 0(%r9)
        movups  16(%r10), %xmm0
        movups  %xmm0, 16(%r9)
        movsd   32(%r10), %xmm0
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
        decq    %rax
        jne     .Lface_loop

        addq    $320, %rsp
        ret

        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
