        .equ L_TINY,      -48
        .equ L_SMALLDENS, -56
        .equ L_SMALLPRES, -64
        .equ L_CVISC,     -72
        .equ L_STATES,    -80
        .equ L_FLAT,      -96
        .equ L_B1,        -104
        .equ L_B2,        -112
        .equ L_B3,        -120
        .equ L_SUMR,      -128
        .equ L_SUML,      -136
        .equ L_SL,        -152
        .equ L_SR,        -160
        .equ L_EL,        -168
        .equ L_ER,        -176
        .equ L_QS,        -184
        .equ L_PS,        -192
        .equ L_S,         -200
        .equ L_D,         -208
        .equ L_SDIFF,     -216
        .equ L_UL,        -256
        .equ L_FL,        -304
        .equ L_UR,        -352
        .equ L_FR,        -400
        .equ L_EK,        -408
        .equ L_RHOSTAR,   -416
        .equ L_NU,        -424

        .text
        .globl spark_faceflux
        .type spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $512, %rsp

        movq    %rdi, %r15              /* n */
        movq    %rsi, %r12              /* q */
        movq    %rdx, %r13              /* shock */
        movq    %rcx, %rbx              /* hybrid */
        movq    %r8, %r14               /* flux */
        movsd   %xmm0, L_TINY(%rbp)
        movsd   %xmm1, L_SMALLDENS(%rbp)
        movsd   %xmm2, L_SMALLPRES(%rbp)
        movsd   %xmm3, L_CVISC(%rbp)

        /*
         * Temporary states for cells c=-1..n, 112 bytes per cell:
         *   right state: offsets 0..48
         *   left state:  offsets 56..104
         */
        leaq    2(%r15), %rax
        imulq   $112, %rax, %rax
        subq    %rax, %rsp
        movq    %rsp, L_STATES(%rbp)

        leaq    2(%r15), %rdx           /* number of cells to reconstruct */
        leaq    168(%r12), %r9          /* q cell -1 */
        movq    %rsp, %r10              /* current temporary state */

.Lcell_loop:
        /* Compute the flattening coefficient for this cell. */
        movsd   .LC_one(%rip), %xmm15   /* m = 1 */
        leaq    -56(%r9), %rax          /* q cell j=c-1 */
        movl    $3, %ecx

.Lflat_j_loop:
        movsd   88(%rax), %xmm0         /* p[j+1] */
        subsd   -24(%rax), %xmm0        /* p[j-1] */
        andpd   .LC_abs_mask(%rip), %xmm0

        movsd   144(%rax), %xmm1        /* p[j+2] */
        subsd   -80(%rax), %xmm1        /* p[j-2] */
        andpd   .LC_abs_mask(%rip), %xmm1
        maxsd   .LC_1em99(%rip), %xmm1

        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* beta */

        movsd   .LC_0_85(%rip), %xmm3
        subsd   %xmm2, %xmm3
        divsd   .LC_0_1(%rip), %xmm3
        minsd   .LC_one(%rip), %xmm3
        xorpd   %xmm4, %xmm4
        maxsd   %xmm4, %xmm3

        movsd   40(%rax), %xmm4         /* gamma[j] */
        mulsd   32(%rax), %xmm4         /* gamma[j]*p[j] */
        movsd   %xmm0, %xmm5
        divsd   %xmm4, %xmm5            /* z */

        movsd   64(%rax), %xmm6         /* u[j+1] */
        ucomisd -48(%rax), %xmm6        /* u[j-1] */
        jb      .Lflat_converging
        movsd   .LC_one(%rip), %xmm3
        jmp     .Lflat_take_min

.Lflat_converging:
        movsd   .LC_0_75(%rip), %xmm6
        subsd   %xmm5, %xmm6
        divsd   .LC_0_5(%rip), %xmm6
        minsd   .LC_one(%rip), %xmm6
        maxsd   %xmm6, %xmm3

.Lflat_take_min:
        minsd   %xmm3, %xmm15
        addq    $56, %rax
        decq    %rcx
        jnz     .Lflat_j_loop

        movsd   %xmm15, L_FLAT(%rbp)

        /* Reconstruct variables k=0..6. */
        xorl    %eax, %eax              /* byte offset of variable k */
        movl    $7, %ecx

.Lweno_var_loop:
        movsd   -112(%r9,%rax), %xmm0   /* s0 */
        movsd   -56(%r9,%rax), %xmm1    /* s1 */
        movsd   0(%r9,%rax), %xmm2      /* s2 */
        movsd   56(%r9,%rax), %xmm3     /* s3 */
        movsd   112(%r9,%rax), %xmm4    /* s4 */

        /* b1 */
        movsd   %xmm0, %xmm5
        movsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_13_12(%rip), %xmm5

        movsd   %xmm0, %xmm6
        movsd   %xmm1, %xmm7
        mulsd   .LC_four(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movsd   %xmm2, %xmm7
        mulsd   .LC_three(%rip), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_quarter(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, L_B1(%rbp)

        /* b2 */
        movsd   %xmm1, %xmm5
        movsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_13_12(%rip), %xmm5

        movsd   %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_quarter(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, L_B2(%rbp)

        /* b3 */
        movsd   %xmm2, %xmm5
        movsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_13_12(%rip), %xmm5

        movsd   %xmm2, %xmm6
        mulsd   .LC_three(%rip), %xmm6
        movsd   %xmm3, %xmm7
        mulsd   .LC_four(%rip), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_quarter(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, L_B3(%rbp)

        /* tau and the three smoothness modifiers. */
        movsd   L_B1(%rbp), %xmm8
        subsd   L_B3(%rbp), %xmm8
        andpd   .LC_abs_mask(%rip), %xmm8

        movsd   L_B1(%rbp), %xmm9
        addsd   .LC_1em36(%rip), %xmm9
        movsd   %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   .LC_one(%rip), %xmm10
        movsd   %xmm10, L_B1(%rbp)      /* c1 */

        movsd   L_B2(%rbp), %xmm9
        addsd   .LC_1em36(%rip), %xmm9
        movsd   %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   .LC_one(%rip), %xmm10
        movsd   %xmm10, L_B2(%rbp)      /* c2 */

        movsd   L_B3(%rbp), %xmm9
        addsd   .LC_1em36(%rip), %xmm9
        movsd   %xmm8, %xmm10
        divsd   %xmm9, %xmm10
        addsd   .LC_one(%rip), %xmm10
        movsd   %xmm10, L_B3(%rbp)      /* c3 */

        /* Right weight denominator: .1*c1 + .6*c2 + .3*c3. */
        movsd   L_B1(%rbp), %xmm9
        mulsd   .LC_0_1(%rip), %xmm9
        movsd   L_B2(%rbp), %xmm10
        mulsd   .LC_0_6(%rip), %xmm10
        movsd   L_B3(%rbp), %xmm11
        mulsd   .LC_0_3(%rip), %xmm11
        addsd   %xmm10, %xmm9
        addsd   %xmm11, %xmm9
        movsd   %xmm9, L_SUMR(%rbp)

        /* Left weight denominator: .3*c1 + .6*c2 + .1*c3. */
        movsd   L_B1(%rbp), %xmm9
        mulsd   .LC_0_3(%rip), %xmm9
        movsd   L_B2(%rbp), %xmm10
        mulsd   .LC_0_6(%rip), %xmm10
        movsd   L_B3(%rbp), %xmm11
        mulsd   .LC_0_1(%rip), %xmm11
        addsd   %xmm10, %xmm9
        addsd   %xmm11, %xmm9
        movsd   %xmm9, L_SUML(%rbp)

        /* Right polynomial 1: (2*s0-7*s1+11*s2)/6. */
        movsd   %xmm0, %xmm10
        addsd   %xmm10, %xmm10
        movsd   %xmm1, %xmm11
        mulsd   .LC_seven(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm2, %xmm11
        mulsd   .LC_eleven(%rip), %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC_six(%rip), %xmm10

        movsd   L_B1(%rbp), %xmm9
        mulsd   .LC_0_1(%rip), %xmm9
        divsd   L_SUMR(%rbp), %xmm9
        mulsd   %xmm10, %xmm9
        movsd   %xmm9, %xmm13

        /* Right polynomial 2: (-s1+5*s2+2*s3)/6. */
        movsd   %xmm2, %xmm10
        mulsd   .LC_five(%rip), %xmm10
        movsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm1, %xmm10
        divsd   .LC_six(%rip), %xmm10

        movsd   L_B2(%rbp), %xmm9
        mulsd   .LC_0_6(%rip), %xmm9
        divsd   L_SUMR(%rbp), %xmm9
        mulsd   %xmm10, %xmm9
        addsd   %xmm9, %xmm13

        /* Right polynomial 3: (2*s2+5*s3-s4)/6. */
        movsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .LC_five(%rip), %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm4, %xmm10
        divsd   .LC_six(%rip), %xmm10

        movsd   L_B3(%rbp), %xmm9
        mulsd   .LC_0_3(%rip), %xmm9
        divsd   L_SUMR(%rbp), %xmm9
        mulsd   %xmm10, %xmm9
        addsd   %xmm9, %xmm13

        /* Left polynomial 1: (-s0+5*s1+2*s2)/6. */
        movsd   %xmm1, %xmm10
        mulsd   .LC_five(%rip), %xmm10
        movsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm0, %xmm10
        divsd   .LC_six(%rip), %xmm10

        movsd   L_B1(%rbp), %xmm9
        mulsd   .LC_0_3(%rip), %xmm9
        divsd   L_SUML(%rbp), %xmm9
        mulsd   %xmm10, %xmm9
        movsd   %xmm9, %xmm14

        /* Left polynomial 2: (2*s1+5*s2-s3)/6. */
        movsd   %xmm1, %xmm10
        addsd   %xmm10, %xmm10
        movsd   %xmm2, %xmm11
        mulsd   .LC_five(%rip), %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm3, %xmm10
        divsd   .LC_six(%rip), %xmm10

        movsd   L_B2(%rbp), %xmm9
        mulsd   .LC_0_6(%rip), %xmm9
        divsd   L_SUML(%rbp), %xmm9
        mulsd   %xmm10, %xmm9
        addsd   %xmm9, %xmm14

        /* Left polynomial 3: (11*s2-7*s3+2*s4)/6. */
        movsd   %xmm2, %xmm10
        mulsd   .LC_eleven(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .LC_seven(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC_six(%rip), %xmm10

        movsd   L_B3(%rbp), %xmm9
        mulsd   .LC_0_1(%rip), %xmm9
        divsd   L_SUML(%rbp), %xmm9
        mulsd   %xmm10, %xmm9
        addsd   %xmm9, %xmm14

        /* Flatten both reconstructed states. */
        movsd   L_FLAT(%rbp), %xmm15
        movsd   .LC_one(%rip), %xmm12
        subsd   %xmm15, %xmm12

        mulsd   %xmm15, %xmm13
        movsd   %xmm2, %xmm10
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm13

        mulsd   %xmm15, %xmm14
        movsd   %xmm2, %xmm11
        mulsd   %xmm12, %xmm11
        addsd   %xmm11, %xmm14

        /* Monotonicity test. */
        movsd   %xmm13, %xmm10
        subsd   %xmm2, %xmm10
        movsd   %xmm2, %xmm11
        subsd   %xmm14, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm11, %xmm11
        ucomisd %xmm11, %xmm10
        jbe     .Lreset_lr
        jmp     .Lmono_done

.Lreset_lr:
        movsd   %xmm2, %xmm13
        movsd   %xmm2, %xmm14

.Lmono_done:
        testq   %rax, %rax
        jnz     .Lcheck_pressure_clamp
        maxsd   L_SMALLDENS(%rbp), %xmm13
        maxsd   L_SMALLDENS(%rbp), %xmm14
        jmp     .Lstore_face_state

.Lcheck_pressure_clamp:
        cmpq    $32, %rax
        jne     .Lstore_face_state
        maxsd   L_SMALLPRES(%rbp), %xmm13
        maxsd   L_SMALLPRES(%rbp), %xmm14

.Lstore_face_state:
        movsd   %xmm13, 0(%r10,%rax)
        movsd   %xmm14, 56(%r10,%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lweno_var_loop

        addq    $56, %r9
        addq    $112, %r10
        decq    %rdx
        jnz     .Lcell_loop

        /* Initialize the face loop. */
        movq    L_STATES(%rbp), %r9     /* right[-1] */
        leaq    168(%r9), %r10          /* left[0] */
        leaq    168(%r12), %rdi         /* original q cell -1 */
        leaq    224(%r12), %rsi         /* original q cell 0 */
        movq    %r13, %r11              /* current shock pointer */
        leaq    1(%r15), %r8            /* n+1 faces */

.Lface_loop:
        /* Zero-flux test for abnormally small positive states. */
        movsd   0(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Ltiny_rhor
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux

.Ltiny_rhor:
        movsd   0(%r10), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Ltiny_pl
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux

.Ltiny_pl:
        movsd   32(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Ltiny_pr
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux

.Ltiny_pr:
        movsd   32(%r10), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Ltiny_done
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux

.Ltiny_done:
        /* Sound speeds and signal speeds. */
        movsd   40(%r9), %xmm0
        mulsd   32(%r9), %xmm0
        divsd   0(%r9), %xmm0
        sqrtsd  %xmm0, %xmm0            /* cL */

        movsd   8(%r9), %xmm1           /* uL */
        movsd   %xmm1, %xmm2
        subsd   %xmm0, %xmm2            /* uL-cL */
        movsd   %xmm1, %xmm3
        addsd   %xmm0, %xmm3            /* uL+cL */

        movsd   40(%r10), %xmm4
        mulsd   32(%r10), %xmm4
        divsd   0(%r10), %xmm4
        sqrtsd  %xmm4, %xmm4            /* cR */

        movsd   8(%r10), %xmm5          /* uR */
        movsd   %xmm5, %xmm6
        subsd   %xmm4, %xmm6            /* uR-cR */
        minsd   %xmm6, %xmm2
        movsd   %xmm2, L_SL(%rbp)

        movsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6            /* uR+cR */
        maxsd   %xmm6, %xmm3
        movsd   %xmm3, L_SR(%rbp)

        /* Construct E, U and F for the left state. */
        movsd   0(%r9), %xmm0           /* rho */
        movsd   8(%r9), %xmm1           /* u */
        movsd   16(%r9), %xmm2          /* v */
        movsd   24(%r9), %xmm3          /* w */
        movsd   32(%r9), %xmm4          /* p */
        movsd   48(%r9), %xmm5          /* re */

        movsd   %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   %xmm5, %xmm6            /* EL */

        movsd   %xmm6, L_EL(%rbp)
        movsd   %xmm0, L_UL(%rbp)
        movsd   %xmm6, L_UL+32(%rbp)

        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7            /* rho*u */
        movsd   %xmm0, %xmm8
        mulsd   %xmm2, %xmm8            /* rho*v */
        movsd   %xmm0, %xmm9
        mulsd   %xmm3, %xmm9            /* rho*w */

        movsd   %xmm7, L_UL+8(%rbp)
        movsd   %xmm8, L_UL+16(%rbp)
        movsd   %xmm9, L_UL+24(%rbp)

        movsd   %xmm7, L_FL(%rbp)
        movsd   %xmm7, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, L_FL+8(%rbp)

        movsd   %xmm7, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, L_FL+16(%rbp)

        movsd   %xmm7, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, L_FL+24(%rbp)

        movsd   %xmm6, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, L_FL+32(%rbp)

        /* Construct E, U and F for the right state. */
        movsd   0(%r10), %xmm0
        movsd   8(%r10), %xmm1
        movsd   16(%r10), %xmm2
        movsd   24(%r10), %xmm3
        movsd   32(%r10), %xmm4
        movsd   48(%r10), %xmm5

        movsd   %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   %xmm5, %xmm6            /* ER */

        movsd   %xmm6, L_ER(%rbp)
        movsd   %xmm0, L_UR(%rbp)
        movsd   %xmm6, L_UR+32(%rbp)

        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm0, %xmm9
        mulsd   %xmm3, %xmm9

        movsd   %xmm7, L_UR+8(%rbp)
        movsd   %xmm8, L_UR+16(%rbp)
        movsd   %xmm9, L_UR+24(%rbp)

        movsd   %xmm7, L_FR(%rbp)
        movsd   %xmm7, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, L_FR+8(%rbp)

        movsd   %xmm7, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, L_FR+16(%rbp)

        movsd   %xmm7, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, L_FR+24(%rbp)

        movsd   %xmm6, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, L_FR+32(%rbp)

        /* Select the hybrid HLL solver or the standard HLLC solver. */
        testq   %rbx, %rbx
        jz      .Lstandard_start
        cmpq    $0, 0(%r11)
        jne     .Lhybrid_start
        cmpq    $0, 8(%r11)
        jne     .Lhybrid_start
        jmp     .Lstandard_start

.Lhybrid_start:
        movsd   L_SL(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Luse_FL                /* SL > 0 */

        movsd   L_SR(%rbp), %xmm0
        ucomisd %xmm0, %xmm1            /* compare zero with SR */
        ja      .Luse_FR                /* SR < 0 */

        /*
         * HLL flux:
         * (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL).
         */
        movsd   L_SR(%rbp), %xmm14
        movsd   L_SL(%rbp), %xmm15
        movsd   %xmm14, %xmm13
        mulsd   %xmm15, %xmm13          /* SR*SL */
        movsd   %xmm14, %xmm12
        subsd   %xmm15, %xmm12          /* SR-SL */

        movsd   L_FL(%rbp), %xmm0
        mulsd   %xmm14, %xmm0
        movsd   L_FR(%rbp), %xmm1
        mulsd   %xmm15, %xmm1
        subsd   %xmm1, %xmm0
        movsd   L_UR(%rbp), %xmm1
        subsd   L_UL(%rbp), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 0(%r14)

        movsd   L_FL+8(%rbp), %xmm0
        mulsd   %xmm14, %xmm0
        movsd   L_FR+8(%rbp), %xmm1
        mulsd   %xmm15, %xmm1
        subsd   %xmm1, %xmm0
        movsd   L_UR+8(%rbp), %xmm1
        subsd   L_UL+8(%rbp), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 8(%r14)

        movsd   L_FL+16(%rbp), %xmm0
        mulsd   %xmm14, %xmm0
        movsd   L_FR+16(%rbp), %xmm1
        mulsd   %xmm15, %xmm1
        subsd   %xmm1, %xmm0
        movsd   L_UR+16(%rbp), %xmm1
        subsd   L_UL+16(%rbp), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 16(%r14)

        movsd   L_FL+24(%rbp), %xmm0
        mulsd   %xmm14, %xmm0
        movsd   L_FR+24(%rbp), %xmm1
        mulsd   %xmm15, %xmm1
        subsd   %xmm1, %xmm0
        movsd   L_UR+24(%rbp), %xmm1
        subsd   L_UL+24(%rbp), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 24(%r14)

        movsd   L_FL+32(%rbp), %xmm0
        mulsd   %xmm14, %xmm0
        movsd   L_FR+32(%rbp), %xmm1
        mulsd   %xmm15, %xmm1
        subsd   %xmm1, %xmm0
        movsd   L_UR+32(%rbp), %xmm1
        subsd   L_UL+32(%rbp), %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lviscosity

.Lstandard_start:
        movsd   L_SL(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Luse_FL                /* SL >= 0 */

        /* Star-region velocity qs. */
        movsd   L_SR(%rbp), %xmm0
        subsd   8(%r10), %xmm0          /* SR-uR */
        movsd   %xmm0, L_SDIFF(%rbp)
        movsd   L_SL(%rbp), %xmm1
        subsd   8(%r9), %xmm1           /* SL-uL */
        movsd   %xmm1, L_D(%rbp)

        movsd   L_FR(%rbp), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   L_FL(%rbp), %xmm3
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   32(%r9), %xmm2
        subsd   32(%r10), %xmm2

        movsd   0(%r10), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   0(%r9), %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm2
        movsd   %xmm2, L_QS(%rbp)

        /* Star-region pressure ps. */
        movsd   L_D(%rbp), %xmm0
        mulsd   0(%r9), %xmm0
        movsd   L_QS(%rbp), %xmm1
        subsd   8(%r9), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%r9), %xmm0
        movsd   %xmm0, L_PS(%rbp)

        xorpd   %xmm1, %xmm1
        movsd   L_QS(%rbp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Lstar_choose_L

        movsd   L_SR(%rbp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Lstar_choose_R
        jmp     .Luse_FR

.Lstar_choose_L:
        movq    %r9, %rax               /* selected primitive state */
        leaq    L_UL(%rbp), %rcx        /* selected U */
        leaq    L_FL(%rbp), %rdx        /* selected F */
        movsd   L_SL(%rbp), %xmm0
        movsd   %xmm0, L_S(%rbp)
        movsd   L_EL(%rbp), %xmm0
        movsd   %xmm0, L_EK(%rbp)
        jmp     .Lstar_common

.Lstar_choose_R:
        movq    %r10, %rax
        leaq    L_UR(%rbp), %rcx
        leaq    L_FR(%rbp), %rdx
        movsd   L_SR(%rbp), %xmm0
        movsd   %xmm0, L_S(%rbp)
        movsd   L_ER(%rbp), %xmm0
        movsd   %xmm0, L_EK(%rbp)

.Lstar_common:
        movsd   L_S(%rbp), %xmm0
        subsd   L_QS(%rbp), %xmm0
        movsd   %xmm0, L_D(%rbp)        /* d = S-qs */

        /* Star density and mass flux. */
        movsd   L_S(%rbp), %xmm0
        subsd   8(%rax), %xmm0
        mulsd   0(%rax), %xmm0
        divsd   L_D(%rbp), %xmm0
        movsd   %xmm0, L_RHOSTAR(%rbp)
        subsd   0(%rcx), %xmm0
        mulsd   L_S(%rbp), %xmm0
        addsd   0(%rdx), %xmm0
        movsd   %xmm0, 0(%r14)

        /* Star x-momentum and its flux. */
        movsd   L_RHOSTAR(%rbp), %xmm0
        mulsd   L_QS(%rbp), %xmm0
        subsd   8(%rcx), %xmm0
        mulsd   L_S(%rbp), %xmm0
        addsd   8(%rdx), %xmm0
        movsd   %xmm0, 8(%r14)

        /* Star y-momentum and its flux. */
        movsd   0(%rax), %xmm0
        mulsd   16(%rax), %xmm0
        movsd   L_S(%rbp), %xmm1
        subsd   8(%rax), %xmm1
        mulsd   %xmm1, %xmm0
        divsd   L_D(%rbp), %xmm0
        subsd   16(%rcx), %xmm0
        mulsd   L_S(%rbp), %xmm0
        addsd   16(%rdx), %xmm0
        movsd   %xmm0, 16(%r14)

        /* Star z-momentum and its flux. */
        movsd   0(%rax), %xmm0
        mulsd   24(%rax), %xmm0
        movsd   L_S(%rbp), %xmm1
        subsd   8(%rax), %xmm1
        mulsd   %xmm1, %xmm0
        divsd   L_D(%rbp), %xmm0
        subsd   24(%rcx), %xmm0
        mulsd   L_S(%rbp), %xmm0
        addsd   24(%rdx), %xmm0
        movsd   %xmm0, 24(%r14)

        /* Star energy and energy flux. */
        movsd   L_EK(%rbp), %xmm0
        movsd   L_S(%rbp), %xmm1
        subsd   8(%rax), %xmm1
        mulsd   %xmm1, %xmm0
        divsd   L_D(%rbp), %xmm0

        movsd   L_PS(%rbp), %xmm1
        mulsd   L_QS(%rbp), %xmm1
        movsd   32(%rax), %xmm2
        mulsd   8(%rax), %xmm2
        subsd   %xmm2, %xmm1
        divsd   L_D(%rbp), %xmm1
        addsd   %xmm1, %xmm0

        subsd   32(%rcx), %xmm0
        mulsd   L_S(%rbp), %xmm0
        addsd   32(%rdx), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lviscosity

.Luse_FL:
        movsd   L_FL(%rbp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   L_FL+8(%rbp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   L_FL+16(%rbp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   L_FL+24(%rbp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   L_FL+32(%rbp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lviscosity

.Luse_FR:
        movsd   L_FR(%rbp), %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   L_FR+8(%rbp), %xmm0
        movsd   %xmm0, 8(%r14)
        movsd   L_FR+16(%rbp), %xmm0
        movsd   %xmm0, 16(%r14)
        movsd   L_FR+24(%rbp), %xmm0
        movsd   %xmm0, 24(%r14)
        movsd   L_FR+32(%rbp), %xmm0
        movsd   %xmm0, 32(%r14)
        jmp     .Lviscosity

.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r14)
        movsd   %xmm0, 8(%r14)
        movsd   %xmm0, 16(%r14)
        movsd   %xmm0, 24(%r14)
        movsd   %xmm0, 32(%r14)

.Lviscosity:
        /* nu = cvisc * max(uA-uB, 0). */
        movsd   8(%rdi), %xmm0
        subsd   8(%rsi), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   L_CVISC(%rbp), %xmm0
        movsd   %xmm0, L_NU(%rbp)

        /* Mass component. */
        movsd   0(%rdi), %xmm0
        subsd   0(%rsi), %xmm0
        mulsd   L_NU(%rbp), %xmm0
        addsd   0(%r14), %xmm0
        movsd   %xmm0, 0(%r14)

        /* x-momentum component. */
        movsd   0(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   0(%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   L_NU(%rbp), %xmm0
        addsd   8(%r14), %xmm0
        movsd   %xmm0, 8(%r14)

        /* y-momentum component. */
        movsd   0(%rdi), %xmm0
        mulsd   16(%rdi), %xmm0
        movsd   0(%rsi), %xmm1
        mulsd   16(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   L_NU(%rbp), %xmm0
        addsd   16(%r14), %xmm0
        movsd   %xmm0, 16(%r14)

        /* z-momentum component. */
        movsd   0(%rdi), %xmm0
        mulsd   24(%rdi), %xmm0
        movsd   0(%rsi), %xmm1
        mulsd   24(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   L_NU(%rbp), %xmm0
        addsd   24(%r14), %xmm0
        movsd   %xmm0, 24(%r14)

        /* Energy component: compute C_A first. */
        movsd   8(%rdi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(%rdi), %xmm0
        mulsd   .LC_half(%rip), %xmm0
        addsd   48(%rdi), %xmm0

        /* Compute C_B and add nu*(C_A-C_B). */
        movsd   8(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm2
        movsd   24(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm2
        mulsd   0(%rsi), %xmm2
        mulsd   .LC_half(%rip), %xmm2
        addsd   48(%rsi), %xmm2

        subsd   %xmm2, %xmm0
        mulsd   L_NU(%rbp), %xmm0
        addsd   32(%r14), %xmm0
        movsd   %xmm0, 32(%r14)

        /* Advance to the next face. */
        addq    $112, %r9
        addq    $112, %r10
        addq    $56, %rdi
        addq    $56, %rsi
        addq    $8, %r11
        addq    $40, %r14
        decq    %r8
        jnz     .Lface_loop

        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.LC_abs_mask:
        .quad   0x7fffffffffffffff
        .quad   0
.LC_one:
        .double 1.0
.LC_1em99:
        .double 1e-99
.LC_0_85:
        .double 0.85
.LC_0_1:
        .double 0.1
.LC_0_75:
        .double 0.75
.LC_0_5:
        .double 0.5
.LC_13_12:
        .double 1.0833333333333333333333333333333333
.LC_quarter:
        .double 0.25
.LC_1em36:
        .double 1e-36
.LC_0_6:
        .double 0.6
.LC_0_3:
        .double 0.3
.LC_four:
        .double 4.0
.LC_three:
        .double 3.0
.LC_seven:
        .double 7.0
.LC_eleven:
        .double 11.0
.LC_five:
        .double 5.0
.LC_six:
        .double 6.0
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
