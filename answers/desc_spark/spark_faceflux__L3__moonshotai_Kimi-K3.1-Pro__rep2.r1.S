.macro CALC_SIDE src, ureg, freg, wm, wp
    movsd   0(\src), %xmm0             /* density */
    movsd   8(\src), %xmm1             /* u */
    movsd   16(\src), %xmm2            /* v */
    movsd   24(\src), %xmm3            /* w */
    movsd   32(\src), %xmm4            /* pressure */
    movsd   40(\src), %xmm5            /* gamma */
    movsd   48(\src), %xmm6            /* internal energy / volume */

    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7               /* sound speed */

    movapd  %xmm1, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, \wm(%rbp)
    movapd  %xmm1, %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, \wp(%rbp)

    movapd  %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .LC_05(%rip), %xmm8
    addsd   %xmm6, %xmm8               /* total energy */

    movsd   %xmm0, 0(\ureg)

    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9               /* rho*u */
    movsd   %xmm9, 8(\ureg)
    movsd   %xmm9, 0(\freg)

    movapd  %xmm9, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm4, %xmm10
    movsd   %xmm10, 8(\freg)

    movapd  %xmm0, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm10, 16(\ureg)
    movapd  %xmm9, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, 16(\freg)

    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, 24(\ureg)
    movapd  %xmm9, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, 24(\freg)

    movsd   %xmm8, 32(\ureg)
    movapd  %xmm8, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, 32(\freg)
.endm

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

    movq    %rdi, %r12                 /* n */
    movq    %rsi, %r13                 /* q */
    movq    %rdx, %r14                 /* shock */
    movq    %r8,  %r15                 /* flux */

    subq    $520, %rsp
    movq    %rcx, -48(%rbp)            /* hybrid */
    movsd   %xmm0, -56(%rbp)           /* tiny */
    movsd   %xmm1, -64(%rbp)           /* smalldens */
    movsd   %xmm2, -72(%rbp)           /* smallpres */
    movsd   %xmm3, -80(%rbp)           /* cvisc */

    /*
     * Reconstruction record k describes cell k-1.  Each record has
     * fourteen doubles: right state at offsets 0..48 and left state at
     * offsets 56..104.  There are n+2 records.
     */
    leaq    2(%r12), %rax
    imulq   $112, %rax, %rax
    subq    %rax, %rsp
    movq    %rsp, %rbx

    xorl    %r10d, %r10d               /* k = 0 */

.Lcell_outer:
    /* Flattening, initially j = c-1 = k-2, q cell index k+2. */
    leaq    2(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9

    movsd   .LC_ONE(%rip), %xmm0
    movl    $3, %r11d

.Lflat_j_loop:
    movsd   88(%r9), %xmm1
    subsd   -24(%r9), %xmm1
    andpd   .LC_ABS(%rip), %xmm1       /* d */

    movsd   144(%r9), %xmm2
    subsd   -80(%r9), %xmm2
    andpd   .LC_ABS(%rip), %xmm2
    maxsd   .LC_DENMIN(%rip), %xmm2

    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3               /* beta */

    movsd   40(%r9), %xmm2
    mulsd   32(%r9), %xmm2
    movapd  %xmm1, %xmm4
    divsd   %xmm2, %xmm4               /* z */

    movsd   64(%r9), %xmm5
    comisd  -48(%r9), %xmm5
    jb      .Lflat_compressed

    movsd   .LC_ONE(%rip), %xmm5
    jmp     .Lflat_value

.Lflat_compressed:
    movsd   .LC_085(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   .LC_01(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    minsd   .LC_ONE(%rip), %xmm5

    movsd   .LC_075(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   .LC_05(%rip), %xmm6
    minsd   .LC_ONE(%rip), %xmm6
    maxsd   %xmm6, %xmm5

.Lflat_value:
    minsd   %xmm5, %xmm0
    addq    $56, %r9
    decl    %r11d
    jnz     .Lflat_j_loop

    movsd   %xmm0, -88(%rbp)           /* flattening coefficient */

    /* Cell c=k-1 has q cell index k+3. */
    leaq    3(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %rdi

    movq    %r10, %rax
    imulq   $112, %rax, %rax
    leaq    (%rbx,%rax), %rsi

    xorl    %r8d, %r8d                 /* primitive variable */

.Lvar_loop:
    movsd   -112(%rdi,%r8,8), %xmm1    /* s0 */
    movsd   -56(%rdi,%r8,8), %xmm2     /* s1 */
    movsd   0(%rdi,%r8,8), %xmm3       /* s2 */
    movsd   56(%rdi,%r8,8), %xmm4      /* s3 */
    movsd   112(%rdi,%r8,8), %xmm5     /* s4 */

    /* b1 */
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm1, %xmm6
    subsd   %xmm9, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_1312(%rip), %xmm6

    movapd  %xmm1, %xmm7
    movapd  %xmm2, %xmm9
    mulsd   .LC_FOUR(%rip), %xmm9
    subsd   %xmm9, %xmm7
    movapd  %xmm3, %xmm9
    mulsd   .LC_THREE(%rip), %xmm9
    addsd   %xmm9, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_QUARTER(%rip), %xmm7
    addsd   %xmm7, %xmm6

    /* b2 */
    movapd  %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm2, %xmm7
    subsd   %xmm9, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_1312(%rip), %xmm7

    movapd  %xmm2, %xmm8
    subsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC_QUARTER(%rip), %xmm8
    addsd   %xmm8, %xmm7

    /* b3 */
    movapd  %xmm4, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm3, %xmm8
    subsd   %xmm9, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC_1312(%rip), %xmm8

    movapd  %xmm3, %xmm9
    mulsd   .LC_THREE(%rip), %xmm9
    movapd  %xmm4, %xmm0
    mulsd   .LC_FOUR(%rip), %xmm0
    subsd   %xmm0, %xmm9
    addsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC_QUARTER(%rip), %xmm9
    addsd   %xmm9, %xmm8

    /* tau and c1,c2,c3 */
    movapd  %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   .LC_ABS(%rip), %xmm9

    movapd  %xmm6, %xmm0
    addsd   .LC_EPS(%rip), %xmm0
    movapd  %xmm9, %xmm10
    divsd   %xmm0, %xmm10
    addsd   .LC_ONE(%rip), %xmm10

    movapd  %xmm7, %xmm0
    addsd   .LC_EPS(%rip), %xmm0
    movapd  %xmm9, %xmm11
    divsd   %xmm0, %xmm11
    addsd   .LC_ONE(%rip), %xmm11

    movapd  %xmm8, %xmm0
    addsd   .LC_EPS(%rip), %xmm0
    movapd  %xmm9, %xmm12
    divsd   %xmm0, %xmm12
    addsd   .LC_ONE(%rip), %xmm12

    /* Right candidate 1: (2*s0 - 7*s1 + 11*s2)/6. */
    movapd  %xmm1, %xmm13
    mulsd   .LC_TWO(%rip), %xmm13
    movapd  %xmm2, %xmm0
    mulsd   .LC_SEVEN(%rip), %xmm0
    subsd   %xmm0, %xmm13
    movapd  %xmm3, %xmm0
    mulsd   .LC_ELEVEN(%rip), %xmm0
    addsd   %xmm0, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    movsd   %xmm13, -96(%rbp)

    /* Right candidate 2: (-s1 + 5*s2 + 2*s3)/6. */
    xorpd   %xmm13, %xmm13
    subsd   %xmm2, %xmm13
    movapd  %xmm3, %xmm0
    mulsd   .LC_FIVE(%rip), %xmm0
    addsd   %xmm0, %xmm13
    movapd  %xmm4, %xmm0
    mulsd   .LC_TWO(%rip), %xmm0
    addsd   %xmm0, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    movsd   %xmm13, -104(%rbp)

    /* Right candidate 3: (2*s2 + 5*s3 - s4)/6. */
    movapd  %xmm3, %xmm13
    mulsd   .LC_TWO(%rip), %xmm13
    movapd  %xmm4, %xmm0
    mulsd   .LC_FIVE(%rip), %xmm0
    addsd   %xmm0, %xmm13
    subsd   %xmm5, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    movsd   %xmm13, -112(%rbp)

    /* Left candidate 1: (-s0 + 5*s1 + 2*s2)/6. */
    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13
    movapd  %xmm2, %xmm0
    mulsd   .LC_FIVE(%rip), %xmm0
    addsd   %xmm0, %xmm13
    movapd  %xmm3, %xmm0
    mulsd   .LC_TWO(%rip), %xmm0
    addsd   %xmm0, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    movsd   %xmm13, -120(%rbp)

    /* Left candidate 2: (2*s1 + 5*s2 - s3)/6. */
    movapd  %xmm2, %xmm13
    mulsd   .LC_TWO(%rip), %xmm13
    movapd  %xmm3, %xmm0
    mulsd   .LC_FIVE(%rip), %xmm0
    addsd   %xmm0, %xmm13
    subsd   %xmm4, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    movsd   %xmm13, -128(%rbp)

    /* Left candidate 3: (11*s2 - 7*s3 + 2*s4)/6. */
    movapd  %xmm3, %xmm13
    mulsd   .LC_ELEVEN(%rip), %xmm13
    movapd  %xmm4, %xmm0
    mulsd   .LC_SEVEN(%rip), %xmm0
    subsd   %xmm0, %xmm13
    movapd  %xmm5, %xmm0
    mulsd   .LC_TWO(%rip), %xmm0
    addsd   %xmm0, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    movsd   %xmm13, -136(%rbp)

    /* Right weights: 0.1*c1, 0.6*c2, 0.3*c3. */
    movapd  %xmm10, %xmm15
    mulsd   .LC_01(%rip), %xmm15
    movapd  %xmm11, %xmm6
    mulsd   .LC_06(%rip), %xmm6
    movapd  %xmm12, %xmm7
    mulsd   .LC_03(%rip), %xmm7

    movapd  %xmm15, %xmm14
    addsd   %xmm6, %xmm14
    addsd   %xmm7, %xmm14             /* weight sum */

    movsd   -96(%rbp), %xmm13
    mulsd   %xmm15, %xmm13
    movsd   -104(%rbp), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm13
    movsd   -112(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm0, %xmm13
    divsd   %xmm14, %xmm13            /* reconstructed right value */

    /* Left weights: 0.3*c1, 0.6*c2, 0.1*c3. */
    movapd  %xmm10, %xmm15
    mulsd   .LC_03(%rip), %xmm15
    movapd  %xmm11, %xmm6
    mulsd   .LC_06(%rip), %xmm6
    movapd  %xmm12, %xmm7
    mulsd   .LC_01(%rip), %xmm7

    movapd  %xmm15, %xmm14
    addsd   %xmm6, %xmm14
    addsd   %xmm7, %xmm14

    movsd   -120(%rbp), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   -128(%rbp), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm0
    movsd   -136(%rbp), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm0
    divsd   %xmm14, %xmm0             /* reconstructed left value */

    /* Mix both values with s2. */
    movapd  %xmm13, %xmm15
    mulsd   -88(%rbp), %xmm15
    movsd   .LC_ONE(%rip), %xmm14
    subsd   -88(%rbp), %xmm14
    movapd  %xmm3, %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm6, %xmm15

    mulsd   -88(%rbp), %xmm0
    movapd  %xmm3, %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm6, %xmm0

    /* Monotonicity test. */
    movapd  %xmm15, %xmm6
    subsd   %xmm3, %xmm6
    movapd  %xmm3, %xmm7
    subsd   %xmm0, %xmm7
    mulsd   %xmm7, %xmm6
    xorpd   %xmm8, %xmm8
    comisd  %xmm8, %xmm6
    jbe     .Lreconstruct_fallback

    movsd   %xmm15, 0(%rsi,%r8,8)
    movsd   %xmm0, 56(%rsi,%r8,8)
    jmp     .Lvar_next

.Lreconstruct_fallback:
    movsd   %xmm3, 0(%rsi,%r8,8)
    movsd   %xmm3, 56(%rsi,%r8,8)

.Lvar_next:
    incq    %r8
    cmpq    $7, %r8
    jne     .Lvar_loop

    /* Density and pressure floors for both face states. */
    movsd   0(%rsi), %xmm0
    maxsd   -64(%rbp), %xmm0
    movsd   %xmm0, 0(%rsi)
    movsd   56(%rsi), %xmm0
    maxsd   -64(%rbp), %xmm0
    movsd   %xmm0, 56(%rsi)

    movsd   32(%rsi), %xmm0
    maxsd   -72(%rbp), %xmm0
    movsd   %xmm0, 32(%rsi)
    movsd   88(%rsi), %xmm0
    maxsd   -72(%rbp), %xmm0
    movsd   %xmm0, 88(%rsi)

    incq    %r10
    leaq    2(%r12), %rax
    cmpq    %rax, %r10
    jb      .Lcell_outer

    xorl    %r10d, %r10d               /* face f = 0 */

.Lface_loop:
    /* Left state is record f, right state is record f+1 + 56. */
    movq    %r10, %rax
    imulq   $112, %rax, %rax
    leaq    (%rbx,%rax), %rdi
    leaq    168(%rdi), %rsi

    movq    %r10, %rax
    imulq   $40, %rax, %rax
    leaq    (%r15,%rax), %r11          /* five-component output flux */

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)

    /* Zero-flux test for small positive density or pressure. */
    movsd   -56(%rbp), %xmm2           /* tiny */

    movsd   0(%rdi), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Ltiny_check_rhor
    comisd  %xmm2, %xmm1
    jb      .Lviscosity
.Ltiny_check_rhor:
    movsd   0(%rsi), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Ltiny_check_pl
    comisd  %xmm2, %xmm1
    jb      .Lviscosity
.Ltiny_check_pl:
    movsd   32(%rdi), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Ltiny_check_pr
    comisd  %xmm2, %xmm1
    jb      .Lviscosity
.Ltiny_check_pr:
    movsd   32(%rsi), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Ltiny_checks_done
    comisd  %xmm2, %xmm1
    jb      .Lviscosity
.Ltiny_checks_done:

    /*
     * Local vectors:
     *   UL at -288, UR at -328, FL at -368, FR at -408.
     */
    leaq    -288(%rbp), %r8
    leaq    -368(%rbp), %r9
    CALC_SIDE %rdi, %r8, %r9, -216, -224

    leaq    -328(%rbp), %r8
    leaq    -408(%rbp), %r9
    CALC_SIDE %rsi, %r8, %r9, -232, -240

    movsd   -216(%rbp), %xmm0
    minsd   -232(%rbp), %xmm0
    movsd   %xmm0, -160(%rbp)          /* SL */

    movsd   -224(%rbp), %xmm0
    maxsd   -240(%rbp), %xmm0
    movsd   %xmm0, -168(%rbp)          /* SR */

    cmpq    $0, -48(%rbp)
    je      .Lhllc_path

    movq    0(%r14,%r10,8), %rax
    orq     8(%r14,%r10,8), %rax
    jne     .Lhll_path
    jmp     .Lhllc_path

.Lhll_path:
    movsd   -160(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_left_flux           /* SL > 0 */

    movsd   -168(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_right_flux          /* SR < 0 */

    movsd   -168(%rbp), %xmm4
    subsd   -160(%rbp), %xmm4          /* SR-SL */

    xorl    %ecx, %ecx
.Lhll_component_loop:
    movsd   -168(%rbp), %xmm0
    mulsd   -368(%rbp,%rcx,8), %xmm0   /* SR*FL */

    movsd   -160(%rbp), %xmm1
    mulsd   -408(%rbp,%rcx,8), %xmm1   /* SL*FR */
    subsd   %xmm1, %xmm0

    movsd   -168(%rbp), %xmm2
    mulsd   -160(%rbp), %xmm2          /* SR*SL */
    movsd   -328(%rbp,%rcx,8), %xmm3
    subsd   -288(%rbp,%rcx,8), %xmm3   /* UR-UL */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    divsd   %xmm4, %xmm0
    movsd   %xmm0, 0(%r11,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jb      .Lhll_component_loop
    jmp     .Lviscosity

.Lhllc_path:
    movsd   -160(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_left_flux           /* SL >= 0 */

    /* dR = SR-uR and dL = SL-uL. */
    movsd   -168(%rbp), %xmm3
    subsd   8(%rsi), %xmm3
    movsd   -160(%rbp), %xmm4
    subsd   8(%rdi), %xmm4

    movsd   -320(%rbp), %xmm5          /* rhoR*uR */
    mulsd   %xmm3, %xmm5
    movsd   -280(%rbp), %xmm6          /* rhoL*uL */
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    addsd   32(%rdi), %xmm5
    subsd   32(%rsi), %xmm5            /* qs numerator */

    movsd   0(%rsi), %xmm6
    mulsd   %xmm3, %xmm6
    movsd   0(%rdi), %xmm7
    mulsd   %xmm4, %xmm7               /* rhoL*(SL-uL) */
    subsd   %xmm7, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -176(%rbp)          /* qs */

    movapd  %xmm5, %xmm0
    subsd   8(%rdi), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   32(%rdi), %xmm0
    movsd   %xmm0, -184(%rbp)          /* ps */

    movsd   -176(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lstar_left_setup           /* qs >= 0 */

    movsd   -168(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_right_flux           /* SR < 0 */

    /* Right star state, S=SR. */
    movsd   -168(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)
    leaq    -328(%rbp), %r8
    leaq    -408(%rbp), %r9
    movq    %rsi, %rdi
    jmp     .Lstar_compute

.Lstar_left_setup:
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)          /* S=SL */
    leaq    -288(%rbp), %r8
    leaq    -368(%rbp), %r9

.Lstar_compute:
    movsd   -192(%rbp), %xmm0
    subsd   -176(%rbp), %xmm0
    movsd   %xmm0, -208(%rbp)          /* S-qs */

    movsd   -192(%rbp), %xmm1
    subsd   8(%rdi), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -200(%rbp)          /* r=(S-u)/(S-qs) */

    movsd   0(%rdi), %xmm2
    mulsd   -200(%rbp), %xmm2
    movsd   %xmm2, -448(%rbp)          /* star density */
    mulsd   -176(%rbp), %xmm2
    movsd   %xmm2, -440(%rbp)          /* star x-momentum */

    movsd   0(%rdi), %xmm2
    mulsd   16(%rdi), %xmm2
    mulsd   -200(%rbp), %xmm2
    movsd   %xmm2, -432(%rbp)

    movsd   0(%rdi), %xmm2
    mulsd   24(%rdi), %xmm2
    mulsd   -200(%rbp), %xmm2
    movsd   %xmm2, -424(%rbp)

    movsd   32(%r8), %xmm2             /* side total energy */
    mulsd   -200(%rbp), %xmm2
    movsd   -184(%rbp), %xmm3
    mulsd   -176(%rbp), %xmm3          /* ps*qs */
    movsd   32(%rdi), %xmm4
    mulsd   8(%rdi), %xmm4             /* pressure*u */
    subsd   %xmm4, %xmm3
    divsd   -208(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -416(%rbp)

    xorl    %ecx, %ecx
.Lstar_flux_loop:
    movsd   0(%r9,%rcx,8), %xmm0
    movsd   -448(%rbp,%rcx,8), %xmm1
    subsd   0(%r8,%rcx,8), %xmm1
    mulsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r11,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jb      .Lstar_flux_loop
    jmp     .Lviscosity

.Lcopy_left_flux:
    leaq    -368(%rbp), %rsi
    jmp     .Lcopy_solver_flux

.Lcopy_right_flux:
    leaq    -408(%rbp), %rsi

.Lcopy_solver_flux:
    xorl    %ecx, %ecx
.Lcopy_solver_loop:
    movsd   0(%rsi,%rcx,8), %xmm0
    movsd   %xmm0, 0(%r11,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jb      .Lcopy_solver_loop

.Lviscosity:
    /* A is original cell f-1, q cell index f+3; B=A+56 bytes. */
    leaq    3(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %rdi

    movsd   8(%rdi), %xmm0
    subsd   64(%rdi), %xmm0            /* uA-uB */
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   -80(%rbp), %xmm0
    movsd   %xmm0, -200(%rbp)          /* nu */

    /* Mass. */
    movsd   0(%rdi), %xmm0
    subsd   56(%rdi), %xmm0
    mulsd   -200(%rbp), %xmm0
    addsd   0(%r11), %xmm0
    movsd   %xmm0, 0(%r11)

    /* X-momentum. */
    movsd   0(%rdi), %xmm0
    mulsd   8(%rdi), %xmm0
    movsd   56(%rdi), %xmm1
    mulsd   64(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -200(%rbp), %xmm0
    addsd   8(%r11), %xmm0
    movsd   %xmm0, 8(%r11)

    /* Y-momentum. */
    movsd   0(%rdi), %xmm0
    mulsd   16(%rdi), %xmm0
    movsd   56(%rdi), %xmm1
    mulsd   72(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -200(%rbp), %xmm0
    addsd   16(%r11), %xmm0
    movsd   %xmm0, 16(%r11)

    /* Z-momentum. */
    movsd   0(%rdi), %xmm0
    mulsd   24(%rdi), %xmm0
    movsd   56(%rdi), %xmm1
    mulsd   80(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -200(%rbp), %xmm0
    addsd   24(%r11), %xmm0
    movsd   %xmm0, 24(%r11)

    /* Conserved total energy of A. */
    movsd   8(%rdi), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%rdi), %xmm0
    mulsd   .LC_05(%rip), %xmm0
    addsd   48(%rdi), %xmm0

    /* Conserved total energy of B. */
    movsd   64(%rdi), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   72(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   56(%rdi), %xmm1
    mulsd   .LC_05(%rip), %xmm1
    addsd   104(%rdi), %xmm1

    subsd   %xmm1, %xmm0
    mulsd   -200(%rbp), %xmm0
    addsd   32(%r11), %xmm0
    movsd   %xmm0, 32(%r11)

    incq    %r10
    cmpq    %r12, %r10
    jle     .Lface_loop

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
.LC_ABS:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_ONE:
    .double 1.0
.LC_05:
    .double 0.5
.LC_01:
    .double 0.1
.LC_03:
    .double 0.3
.LC_06:
    .double 0.6
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_DENMIN:
    .double 1e-99
.LC_EPS:
    .double 1e-36
.LC_1312:
    .double 1.083333333333333333333333333333
.LC_QUARTER:
    .double 0.25
.LC_TWO:
    .double 2.0
.LC_THREE:
    .double 3.0
.LC_FOUR:
    .double 4.0
.LC_FIVE:
    .double 5.0
.LC_SEVEN:
    .double 7.0
.LC_ELEVEN:
    .double 11.0
.LC_SIXTH:
    .double 0.166666666666666666666666666667

.section .note.GNU-stack,"",@progbits
