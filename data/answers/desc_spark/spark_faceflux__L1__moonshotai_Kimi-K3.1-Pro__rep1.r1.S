        .text
        .p2align 4
        .globl spark_faceflux
        .type spark_faceflux, @function

        .set FB,     0
        .set LB,     8
        .set RB,    16

        .set UL,    32
        .set UR,    72
        .set FL,   112
        .set FR,   152
        .set SL,   192
        .set SR,   200
        .set CL,   208
        .set CR,   216
        .set QS,   224
        .set PS,   232
        .set SS,   240
        .set DD,   248
        .set US,   256
        .set KPTR, 296
        .set FOUT, 304

        .set S0,   352
        .set S1,   360
        .set S2,   368
        .set S3,   376
        .set S4,   384
        .set B1,   392
        .set B2,   400
        .set B3,   408
        .set TAU,  416
        .set C1,   424
        .set C2,   432
        .set C3,   440
        .set RR,   448
        .set LR,   456
        .set UPTR, 464
        .set FPTR, 472

        .set CA,   352
        .set CB,   392

spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* n */
        movq    %rsi, %r12              /* q */
        movq    %rdx, %r13              /* shock */
        movq    %rcx, %rbx              /* hybrid */
        movq    %r8,  %r14              /* flux */

        movapd  %xmm0, %xmm14           /* tiny */
        movapd  %xmm1, %xmm12           /* smalldens */
        movapd  %xmm2, %xmm13           /* smallpres */
        movapd  %xmm3, %xmm15           /* cvisc */

        /*
         * Fixed scratch occupies rsp..rsp+511.  Variable-sized storage
         * starts at rsp+512 and contains flat[n+2], left[n+2][7], and
         * right[n+2][7].
         */
        leaq    2(%r15), %rax
        imulq   $120, %rax, %rcx
        addq    $528, %rcx
        andq    $-16, %rcx
        subq    %rcx, %rsp

        leaq    512(%rsp), %rdx
        movq    %rdx, FB(%rsp)
        leaq    2(%r15), %rax
        leaq    (%rdx,%rax,8), %rcx
        movq    %rcx, LB(%rsp)
        imulq   $56, %rax, %rax
        leaq    (%rcx,%rax), %rdx
        movq    %rdx, RB(%rsp)

        /* Flattening coefficients for cells -1 through n. */
        movq    FB(%rsp), %r8
        leaq    2(%r15), %r9
        leaq    112(%r12), %r10         /* cell j=c-1, initially j=-2 */

.Lff_flat_outer:
        movsd   .L_one(%rip), %xmm11
        movq    %r10, %r11
        movl    $3, %ecx

.Lff_flat_j:
        movsd   88(%r11), %xmm0         /* p[j+1]-p[j-1] */
        subsd   -24(%r11), %xmm0
        andpd   .L_abs(%rip), %xmm0

        movsd   144(%r11), %xmm1        /* p[j+2]-p[j-2] */
        subsd   -80(%r11), %xmm1
        andpd   .L_abs(%rip), %xmm1

        movapd  %xmm0, %xmm2
        movsd   .L_1em99(%rip), %xmm3
        maxsd   %xmm1, %xmm3
        divsd   %xmm3, %xmm2            /* beta */

        movsd   40(%r11), %xmm3
        mulsd   32(%r11), %xmm3         /* gamma[j]*p[j] */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            /* z */

        movsd   .L_085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   .L_flatden(%rip), %xmm5
        minsd   .L_one(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5

        movsd   64(%r11), %xmm6         /* u[j+1] */
        ucomisd -48(%r11), %xmm6        /* u[j-1] */
        jb      .Lff_flat_compressive
        movsd   .L_one(%rip), %xmm5
        jmp     .Lff_flat_have_g

.Lff_flat_compressive:
        movsd   .L_075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   .L_half(%rip), %xmm6
        minsd   .L_one(%rip), %xmm6
        maxsd   %xmm6, %xmm5

.Lff_flat_have_g:
        minsd   %xmm5, %xmm11
        addq    $56, %r11
        decl    %ecx
        jne     .Lff_flat_j

        movsd   %xmm11, (%r8)
        addq    $8, %r8
        addq    $56, %r10
        decq    %r9
        jne     .Lff_flat_outer

        /* WENO reconstructions. */
        movq    FB(%rsp), %rdi
        movq    LB(%rsp), %r8
        movq    RB(%rsp), %r9
        leaq    56(%r12), %r10          /* s0: cell c-2, initially -3 */
        leaq    2(%r15), %r11

.Lff_state_outer:
        movl    $7, %ecx
        xorl    %edx, %edx

.Lff_var_loop:
        movsd   0(%r10,%rdx), %xmm0
        movsd   %xmm0, S0(%rsp)
        movsd   56(%r10,%rdx), %xmm0
        movsd   %xmm0, S1(%rsp)
        movsd   112(%r10,%rdx), %xmm0
        movsd   %xmm0, S2(%rsp)
        movsd   168(%r10,%rdx), %xmm0
        movsd   %xmm0, S3(%rsp)
        movsd   224(%r10,%rdx), %xmm0
        movsd   %xmm0, S4(%rsp)

        /* b1 */
        movsd   S0(%rsp), %xmm0
        movsd   S1(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   S2(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .L_13_12(%rip), %xmm0

        movsd   S0(%rsp), %xmm1
        movsd   S1(%rsp), %xmm2
        mulsd   .L_four(%rip), %xmm2
        subsd   %xmm2, %xmm1
        movsd   S2(%rsp), %xmm2
        mulsd   .L_three(%rip), %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .L_quarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B1(%rsp)

        /* b2 */
        movsd   S1(%rsp), %xmm0
        movsd   S2(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   S3(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .L_13_12(%rip), %xmm0

        movsd   S1(%rsp), %xmm1
        subsd   S3(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .L_quarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B2(%rsp)

        /* b3 */
        movsd   S2(%rsp), %xmm0
        movsd   S3(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   S4(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .L_13_12(%rip), %xmm0

        movsd   S2(%rsp), %xmm1
        mulsd   .L_three(%rip), %xmm1
        movsd   S3(%rsp), %xmm2
        mulsd   .L_four(%rip), %xmm2
        subsd   %xmm2, %xmm1
        addsd   S4(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .L_quarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B3(%rsp)

        movsd   B1(%rsp), %xmm0
        subsd   B3(%rsp), %xmm0
        andpd   .L_abs(%rip), %xmm0
        movsd   %xmm0, TAU(%rsp)

        movsd   B1(%rsp), %xmm1
        addsd   .L_1em36(%rip), %xmm1
        divsd   %xmm1, %xmm0
        addsd   .L_one(%rip), %xmm0
        movsd   %xmm0, C1(%rsp)

        movsd   TAU(%rsp), %xmm0
        movsd   B2(%rsp), %xmm1
        addsd   .L_1em36(%rip), %xmm1
        divsd   %xmm1, %xmm0
        addsd   .L_one(%rip), %xmm0
        movsd   %xmm0, C2(%rsp)

        movsd   TAU(%rsp), %xmm0
        movsd   B3(%rsp), %xmm1
        addsd   .L_1em36(%rip), %xmm1
        divsd   %xmm1, %xmm0
        addsd   .L_one(%rip), %xmm0
        movsd   %xmm0, C3(%rsp)

        /* Right-biased weights, d=(0.1,0.6,0.3). */
        movsd   C1(%rsp), %xmm3
        mulsd   .L_d01(%rip), %xmm3
        movsd   C2(%rsp), %xmm4
        mulsd   .L_d06(%rip), %xmm4
        movsd   C3(%rsp), %xmm5
        mulsd   .L_d03(%rip), %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm4, %xmm6
        addsd   %xmm5, %xmm6
        divsd   %xmm6, %xmm3
        divsd   %xmm6, %xmm4
        divsd   %xmm6, %xmm5

        movsd   S0(%rsp), %xmm0
        mulsd   .L_two(%rip), %xmm0
        movsd   S1(%rsp), %xmm1
        mulsd   .L_seven(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   S2(%rsp), %xmm1
        mulsd   .L_eleven(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .L_six(%rip), %xmm0
        mulsd   %xmm3, %xmm0
        movapd  %xmm0, %xmm6

        movsd   S2(%rsp), %xmm0
        mulsd   .L_five(%rip), %xmm0
        subsd   S1(%rsp), %xmm0
        movsd   S3(%rsp), %xmm1
        mulsd   .L_two(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .L_six(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm6

        movsd   S2(%rsp), %xmm0
        mulsd   .L_two(%rip), %xmm0
        movsd   S3(%rsp), %xmm1
        mulsd   .L_five(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   S4(%rsp), %xmm0
        divsd   .L_six(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   %xmm0, %xmm6
        movsd   %xmm6, RR(%rsp)

        /* Left-biased weights, d=(0.3,0.6,0.1). */
        movsd   C1(%rsp), %xmm3
        mulsd   .L_d03(%rip), %xmm3
        movsd   C2(%rsp), %xmm4
        mulsd   .L_d06(%rip), %xmm4
        movsd   C3(%rsp), %xmm5
        mulsd   .L_d01(%rip), %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm4, %xmm6
        addsd   %xmm5, %xmm6
        divsd   %xmm6, %xmm3
        divsd   %xmm6, %xmm4
        divsd   %xmm6, %xmm5

        movsd   S1(%rsp), %xmm0
        mulsd   .L_five(%rip), %xmm0
        subsd   S0(%rsp), %xmm0
        movsd   S2(%rsp), %xmm1
        mulsd   .L_two(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .L_six(%rip), %xmm0
        mulsd   %xmm3, %xmm0
        movapd  %xmm0, %xmm6

        movsd   S1(%rsp), %xmm0
        mulsd   .L_two(%rip), %xmm0
        movsd   S2(%rsp), %xmm1
        mulsd   .L_five(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   S3(%rsp), %xmm0
        divsd   .L_six(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm6

        movsd   S2(%rsp), %xmm0
        mulsd   .L_eleven(%rip), %xmm0
        movsd   S3(%rsp), %xmm1
        mulsd   .L_seven(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   S4(%rsp), %xmm1
        mulsd   .L_two(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .L_six(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   %xmm0, %xmm6
        movsd   %xmm6, LR(%rsp)

        /* Flatten both reconstructions. */
        movsd   (%rdi), %xmm7
        movsd   .L_one(%rip), %xmm8
        subsd   %xmm7, %xmm8

        movsd   RR(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   S2(%rsp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, RR(%rsp)

        movsd   LR(%rsp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   S2(%rsp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, LR(%rsp)

        /* Monotonicity preservation. */
        movsd   RR(%rsp), %xmm0
        subsd   S2(%rsp), %xmm0
        movsd   S2(%rsp), %xmm1
        subsd   LR(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Lff_mono_keep
        movsd   S2(%rsp), %xmm0
        movsd   %xmm0, RR(%rsp)
        movsd   %xmm0, LR(%rsp)

.Lff_mono_keep:
        movsd   RR(%rsp), %xmm0
        movsd   %xmm0, (%r9,%rdx)
        movsd   LR(%rsp), %xmm0
        movsd   %xmm0, (%r8,%rdx)

        addq    $8, %rdx
        decl    %ecx
        jne     .Lff_var_loop

        /* Density and pressure floors. */
        movsd   0(%r8), %xmm0
        maxsd   %xmm12, %xmm0
        movsd   %xmm0, 0(%r8)
        movsd   32(%r8), %xmm0
        maxsd   %xmm13, %xmm0
        movsd   %xmm0, 32(%r8)

        movsd   0(%r9), %xmm0
        maxsd   %xmm12, %xmm0
        movsd   %xmm0, 0(%r9)
        movsd   32(%r9), %xmm0
        maxsd   %xmm13, %xmm0
        movsd   %xmm0, 32(%r9)

        addq    $56, %r8
        addq    $56, %r9
        addq    $56, %r10
        addq    $8, %rdi
        decq    %r11
        jne     .Lff_state_outer

        /* Riemann fluxes and artificial viscosity. */
        movq    RB(%rsp), %r8           /* right[f-1], initially right[-1] */
        movq    LB(%rsp), %r9
        addq    $56, %r9                /* left[f], initially left[0] */
        movq    %r14, %r10
        leaq    1(%r15), %r11
        leaq    168(%r12), %rdi         /* q cell f-1, initially -1 */
        leaq    224(%r12), %rsi         /* q cell f, initially 0 */
        movq    %r13, %rdx              /* &shock[f] */

.Lff_face_loop:
        /* Zero flux for the specified small positive state values. */
        xorpd   %xmm0, %xmm0

        movsd   0(%r8), %xmm1
        ucomisd %xmm0, %xmm1
        jbe     .Lff_tiny1_ok
        ucomisd %xmm14, %xmm1
        jb      .Lff_zero_flux
.Lff_tiny1_ok:
        movsd   32(%r8), %xmm1
        ucomisd %xmm0, %xmm1
        jbe     .Lff_tiny2_ok
        ucomisd %xmm14, %xmm1
        jb      .Lff_zero_flux
.Lff_tiny2_ok:
        movsd   0(%r9), %xmm1
        ucomisd %xmm0, %xmm1
        jbe     .Lff_tiny3_ok
        ucomisd %xmm14, %xmm1
        jb      .Lff_zero_flux
.Lff_tiny3_ok:
        movsd   32(%r9), %xmm1
        ucomisd %xmm0, %xmm1
        jbe     .Lff_tiny4_ok
        ucomisd %xmm14, %xmm1
        jb      .Lff_zero_flux
.Lff_tiny4_ok:

        /* Left sound speed, conserved state, and physical flux. */
        movsd   0(%r8), %xmm0
        movsd   8(%r8), %xmm1
        movsd   16(%r8), %xmm2
        movsd   24(%r8), %xmm3

        movsd   40(%r8), %xmm5
        mulsd   32(%r8), %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, CL(%rsp)

        movsd   %xmm0, UL(%rsp)

        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, UL+8(%rsp)
        movsd   %xmm6, FL(%rsp)

        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, UL+16(%rsp)

        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, UL+24(%rsp)

        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .L_half(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   48(%r8), %xmm8
        movsd   %xmm8, UL+32(%rsp)

        movsd   UL+8(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   32(%r8), %xmm6
        movsd   %xmm6, FL+8(%rsp)

        movsd   UL+8(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, FL+16(%rsp)

        movsd   UL+8(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, FL+24(%rsp)

        movapd  %xmm8, %xmm6
        addsd   32(%r8), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, FL+32(%rsp)

        /* Right sound speed, conserved state, and physical flux. */
        movsd   0(%r9), %xmm0
        movsd   8(%r9), %xmm1
        movsd   16(%r9), %xmm2
        movsd   24(%r9), %xmm3

        movsd   40(%r9), %xmm5
        mulsd   32(%r9), %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, CR(%rsp)

        movsd   %xmm0, UR(%rsp)

        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, UR+8(%rsp)
        movsd   %xmm6, FR(%rsp)

        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, UR+16(%rsp)

        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, UR+24(%rsp)

        movapd  %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movapd  %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .L_half(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   48(%r9), %xmm8
        movsd   %xmm8, UR+32(%rsp)

        movsd   UR+8(%rsp), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   32(%r9), %xmm6
        movsd   %xmm6, FR+8(%rsp)

        movsd   UR+8(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, FR+16(%rsp)

        movsd   UR+8(%rsp), %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, FR+24(%rsp)

        movapd  %xmm8, %xmm6
        addsd   32(%r9), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, FR+32(%rsp)

        /* SL and SR. */
        movsd   8(%r8), %xmm0
        subsd   CL(%rsp), %xmm0
        movsd   8(%r9), %xmm1
        subsd   CR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SL(%rsp)

        movsd   8(%r8), %xmm0
        addsd   CL(%rsp), %xmm0
        movsd   8(%r9), %xmm1
        addsd   CR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SR(%rsp)

        testq   %rbx, %rbx
        je      .Lff_standard
        movq    0(%rdx), %rax
        orq     8(%rdx), %rax
        je      .Lff_standard

        /* Hybrid mode at a marked shock: HLL. */
        movsd   SL(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Lff_copy_l
        movsd   SR(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb      .Lff_copy_r

        xorl    %r15d, %r15d
.Lff_hll_loop:
        movsd   SR(%rsp), %xmm0
        mulsd   FL(%rsp,%r15), %xmm0
        movsd   SL(%rsp), %xmm1
        mulsd   FR(%rsp,%r15), %xmm1
        subsd   %xmm1, %xmm0

        movsd   SR(%rsp), %xmm1
        mulsd   SL(%rsp), %xmm1
        movsd   UR(%rsp,%r15), %xmm2
        subsd   UL(%rsp,%r15), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        movsd   SR(%rsp), %xmm1
        subsd   SL(%rsp), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, FOUT(%rsp,%r15)

        addq    $8, %r15
        cmpq    $40, %r15
        jne     .Lff_hll_loop
        jmp     .Lff_viscosity

.Lff_standard:
        movsd   SL(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Lff_copy_l

        /* Contact speed qs. */
        movsd   SR(%rsp), %xmm0
        subsd   8(%r9), %xmm0           /* SR-u_R */
        movsd   SL(%rsp), %xmm1
        subsd   8(%r8), %xmm1           /* SL-u_L */

        movsd   0(%r9), %xmm2
        mulsd   %xmm0, %xmm2            /* rho_R*(SR-u_R) */
        movsd   0(%r8), %xmm3
        mulsd   %xmm1, %xmm3            /* rho_L*(SL-u_L) */

        movsd   UR+8(%rsp), %xmm4
        mulsd   %xmm0, %xmm4
        movsd   UL+8(%rsp), %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm5, %xmm4
        addsd   32(%r8), %xmm4
        subsd   32(%r9), %xmm4

        movapd  %xmm2, %xmm5
        subsd   %xmm3, %xmm5
        divsd   %xmm5, %xmm4
        movsd   %xmm4, QS(%rsp)

        /* Star-region pressure ps. */
        movapd  %xmm3, %xmm0
        movsd   QS(%rsp), %xmm1
        subsd   8(%r8), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%r8), %xmm0
        movsd   %xmm0, PS(%rsp)

        movsd   QS(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Lff_select_l

        movsd   SR(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Lff_select_r
        jmp     .Lff_copy_r

.Lff_select_l:
        movq    %r8, KPTR(%rsp)
        movsd   SL(%rsp), %xmm0
        movsd   %xmm0, SS(%rsp)
        leaq    UL(%rsp), %rax
        movq    %rax, UPTR(%rsp)
        leaq    FL(%rsp), %rax
        movq    %rax, FPTR(%rsp)
        jmp     .Lff_make_star

.Lff_select_r:
        movq    %r9, KPTR(%rsp)
        movsd   SR(%rsp), %xmm0
        movsd   %xmm0, SS(%rsp)
        leaq    UR(%rsp), %rax
        movq    %rax, UPTR(%rsp)
        leaq    FR(%rsp), %rax
        movq    %rax, FPTR(%rsp)

.Lff_make_star:
        movq    KPTR(%rsp), %rax
        movsd   SS(%rsp), %xmm0
        subsd   QS(%rsp), %xmm0
        movsd   %xmm0, DD(%rsp)

        movsd   SS(%rsp), %xmm0
        subsd   8(%rax), %xmm0          /* S-u_K */
        movsd   0(%rax), %xmm1
        mulsd   %xmm0, %xmm1
        divsd   DD(%rsp), %xmm1

        movsd   %xmm1, US(%rsp)

        movapd  %xmm1, %xmm2
        mulsd   QS(%rsp), %xmm2
        movsd   %xmm2, US+8(%rsp)

        movapd  %xmm1, %xmm2
        mulsd   16(%rax), %xmm2
        movsd   %xmm2, US+16(%rsp)

        movapd  %xmm1, %xmm2
        mulsd   24(%rax), %xmm2
        movsd   %xmm2, US+24(%rsp)

        movq    UPTR(%rsp), %rcx
        movsd   32(%rcx), %xmm2         /* E_K */
        movsd   SS(%rsp), %xmm0
        subsd   8(%rax), %xmm0
        mulsd   %xmm0, %xmm2
        divsd   DD(%rsp), %xmm2

        movsd   PS(%rsp), %xmm3
        mulsd   QS(%rsp), %xmm3
        movsd   32(%rax), %xmm4
        mulsd   8(%rax), %xmm4
        subsd   %xmm4, %xmm3
        divsd   DD(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, US+32(%rsp)

        movq    UPTR(%rsp), %rax
        movq    FPTR(%rsp), %rcx
        xorl    %r15d, %r15d
.Lff_star_flux_loop:
        movsd   US(%rsp,%r15), %xmm0
        subsd   (%rax,%r15), %xmm0
        mulsd   SS(%rsp), %xmm0
        addsd   (%rcx,%r15), %xmm0
        movsd   %xmm0, FOUT(%rsp,%r15)
        addq    $8, %r15
        cmpq    $40, %r15
        jne     .Lff_star_flux_loop
        jmp     .Lff_viscosity

.Lff_copy_l:
        leaq    FL(%rsp), %rax
        jmp     .Lff_copy_selected

.Lff_copy_r:
        leaq    FR(%rsp), %rax

.Lff_copy_selected:
        xorl    %r15d, %r15d
.Lff_copy_loop:
        movsd   (%rax,%r15), %xmm0
        movsd   %xmm0, FOUT(%rsp,%r15)
        addq    $8, %r15
        cmpq    $40, %r15
        jne     .Lff_copy_loop
        jmp     .Lff_viscosity

.Lff_zero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, FOUT(%rsp)
        movsd   %xmm0, FOUT+8(%rsp)
        movsd   %xmm0, FOUT+16(%rsp)
        movsd   %xmm0, FOUT+24(%rsp)
        movsd   %xmm0, FOUT+32(%rsp)

.Lff_viscosity:
        /* nu = cvisc * max(-(u_B-u_A),0). */
        movsd   8(%rsi), %xmm0
        subsd   8(%rdi), %xmm0
        xorpd   %xmm1, %xmm1
        subsd   %xmm0, %xmm1
        xorpd   %xmm2, %xmm2
        maxsd   %xmm2, %xmm1
        movapd  %xmm1, %xmm7
        mulsd   %xmm15, %xmm7

        /* Conserved cell state C_A. */
        movsd   0(%rdi), %xmm0
        movsd   %xmm0, CA(%rsp)

        movapd  %xmm0, %xmm1
        mulsd   8(%rdi), %xmm1
        movsd   %xmm1, CA+8(%rsp)

        movapd  %xmm0, %xmm1
        mulsd   16(%rdi), %xmm1
        movsd   %xmm1, CA+16(%rsp)

        movapd  %xmm0, %xmm1
        mulsd   24(%rdi), %xmm1
        movsd   %xmm1, CA+24(%rsp)

        movsd   8(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   .L_half(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   48(%rdi), %xmm2
        movsd   %xmm2, CA+32(%rsp)

        /* Conserved cell state C_B. */
        movsd   0(%rsi), %xmm0
        movsd   %xmm0, CB(%rsp)

        movapd  %xmm0, %xmm1
        mulsd   8(%rsi), %xmm1
        movsd   %xmm1, CB+8(%rsp)

        movapd  %xmm0, %xmm1
        mulsd   16(%rsi), %xmm1
        movsd   %xmm1, CB+16(%rsp)

        movapd  %xmm0, %xmm1
        mulsd   24(%rsi), %xmm1
        movsd   %xmm1, CB+24(%rsp)

        movsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   .L_half(%rip), %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   %xmm1, %xmm2
        addsd   48(%rsi), %xmm2
        movsd   %xmm2, CB+32(%rsp)

        /* flux[f] = FOUT + nu*(C_A-C_B). */
        xorl    %r15d, %r15d
.Lff_output_loop:
        movsd   CA(%rsp,%r15), %xmm0
        subsd   CB(%rsp,%r15), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   FOUT(%rsp,%r15), %xmm0
        movsd   %xmm0, (%r10,%r15)
        addq    $8, %r15
        cmpq    $40, %r15
        jne     .Lff_output_loop

        addq    $56, %r8
        addq    $56, %r9
        addq    $40, %r10
        addq    $56, %rdi
        addq    $56, %rsi
        addq    $8, %rdx
        decq    %r11
        jne     .Lff_face_loop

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
.L_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.L_one:
        .double 1.0
.L_1em99:
        .double 1.0e-99
.L_1em36:
        .double 1.0e-36
.L_085:
        .double 0.85
.L_075:
        .double 0.75
.L_flatden:
        .double 0.09999999999999998
.L_half:
        .double 0.5
.L_13_12:
        .double 1.0833333333333333
.L_four:
        .double 4.0
.L_three:
        .double 3.0
.L_quarter:
        .double 0.25
.L_d01:
        .double 0.1
.L_d06:
        .double 0.6
.L_d03:
        .double 0.3
.L_two:
        .double 2.0
.L_seven:
        .double 7.0
.L_eleven:
        .double 11.0
.L_six:
        .double 6.0
.L_five:
        .double 5.0

        .section .note.GNU-stack,"",@progbits
