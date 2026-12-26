```asm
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
         * Temporary face states, 112 bytes per cell c=-1..n:
         *   right state: offsets 0..48
         *   left state:  offsets 56..104
         */
        leaq    2(%r15), %rax
        imulq   $112, %rax, %rax
        subq    %rax, %rsp
        movq    %rsp, L_STATES(%rbp)

        leaq    2(%r15), %rdx           /* cell-loop trip count */
        leaq    168(%r12), %r9          /* q cell -1 */
        movq    %rsp, %r10              /* current temporary state */

.Lcell_loop:
        /* flat[c] */
        movsd   .LC_one(%rip), %xmm15   /* m = 1 */
        leaq    -56(%r9), %rax          /* q cell j=c-1 */
        movl    $3, %ecx

.Lflat_j_loop:
        movsd   88(%rax), %xmm0         /* p[j+1] */
        subsd   -24(%rax), %xmm0        /* p[j-1] */
        andpd   .LC_abs_mask(%rip), %xmm0   /* d1 */

        movsd   144(%rax), %xmm1        /* p[j+2] */
        subsd   -80(%rax), %xmm1        /* p[j-2] */
        andpd   .LC_abs_mask(%rip), %xmm1   /* d2 */
        maxsd   .LC_1em99(%rip), %xmm1

        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* beta */

        movsd   .LC_0_85(%rip), %xmm3
        subsd   %xmm2, %xmm3
        divsd   .LC_0_1(%rip), %xmm3
        minsd   .LC_one(%rip), %xmm3
        xorpd   %xmm4, %xmm4
        maxsd   %xmm4, %xmm3            /* initial g */

        movsd   40(%rax), %xmm4         /* gamma[j] */
        mulsd   32(%rax), %xmm4         /* p[j] */
        movsd   %xmm0, %xmm5
        divsd   %xmm4, %xmm5            /* z */

        movsd   64(%rax), %xmm6         /* u[j+1] */
        ucomisd -48(%rax), %xmm6        /* compare with u[j-1] */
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

        /* tau = |b1-b3|, followed by c1,c2,c3. */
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
        movsd   %xmm9, %xmm13           /* right result accumulator */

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
        movsd   %xmm9, %xmm14           /* left result accumulator */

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

        /* Apply flattening. */
        movsd   L_FLAT(%rbp), %xmm15
        movsd   .LC_one(%rip), %xmm12
        subsd   %xmm15, %xmm12          /* 1-flat */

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
        subsd   %xmm2, %xmm10           /* r-s2 */
        movsd   %xmm2, %xmm11
        subsd   %xmm14, %xmm11          /* s2-l */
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
        movq    %r13, %r11              /* &shock[0] */
        leaq    1(%r15), %r8            /* n+1 faces */

.Lface_loop:
        /* Zero-flux test for abnormally small positive states. */
        movsd   0(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     1f
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux
1:
        movsd   0(%r10), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     1f
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux
1:
        movsd   32(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     1f
        ucomisd L_TINY(%rbp), %xmm0
        jb      .Lzero_flux
1:
        movsd   32(%r10), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     1f
        ucomisd L_TINY(%
