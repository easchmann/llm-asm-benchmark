```asm
.macro CALC_SIDE src,ureg,freg,wm,wp
    /* Primitive values: rho, u, v, w, p, gamma, internal energy/volume. */
    movsd   0(\src), %xmm0
    movsd   8(\src), %xmm1
    movsd   16(\src), %xmm2
    movsd   24(\src), %xmm3
    movsd   32(\src), %xmm4
    movsd   40(\src), %xmm5
    movsd   48(\src), %xmm6

    /* Sound speed and the two Davis wave-speed estimates for this side. */
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm0, %xmm7
    sqrtsd  %xmm7, %xmm7
    movapd  %xmm1, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, \wm(%rbp)
    movapd  %xmm1, %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, \wp(%rbp)

    /* E = rho*(u^2+v^2+w^2)/2 + internal energy per unit volume. */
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
    addsd   %xmm6, %xmm8

    /* Conserved vector and physical flux. */
    movsd   %xmm0, 0(\ureg)

    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9              /* rho*u */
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

    movq    %rdi, %r12                /* n */
    movq    %rsi, %r13                /* q */
    movq    %rdx, %r14                /* shock */
    movq    %r8,  %r15                /* flux */
    movq    %rcx, -48(%rbp)           /* hybrid */
    movsd   %xmm0, -56(%rbp)          /* tiny */
    movsd   %xmm1, -64(%rbp)          /* smalldens */
    movsd   %xmm2, -72(%rbp)          /* smallpres */
    movsd   %xmm3, -80(%rbp)          /* cvisc */

    /*
     * Local layout used below:
     *   -88  flattening coefficient, -96 temporary reconstructed value
     *   -104 SL, -112 SR, -120 qs, -128 ps, -136 S, -144 nu
     *   -272..-240  left conserved vector
     *   -312..-280  right conserved vector
     *   -352..-320  left physical flux
     *   -392..-360  right physical flux
     *   -400,-408 and -416,-424  side wave speeds
     *   -472..-440  star state
     *
     * The dynamically allocated area contains n+2 records of 14 doubles.
     * Record k holds cell c=k-1: right state at offsets 0..48 and left
     * state at offsets 56..104.
     */
    subq    $520, %rsp
    leaq    2(%r12), %rax
    imulq   $112, %rax, %rax
    subq    %rax, %rsp
    movq    %rsp, %rbx

    /* Flattening and reconstruction, k=0..n+1 (cell c=k-1). */
    xorl    %r10d, %r10d
.Lcell_outer:
    /* Start with j=c-1=k-2, whose q cell index is j+4=k+2. */
    leaq    2(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9
    movsd   .LC_ONE(%rip), %xmm0       /* coefficient = min(value_j) */
    movl    $3, %r11d

.Lflat_j_loop:
    /* d = abs(p[j+1]-p[j-1]). */
    movsd   88(%r9), %xmm1
    subsd   -24(%r9), %xmm1
    andpd   .LC_ABS(%rip), %xmm1

    /* beta = d/max(abs(p[j+2]-p[j-2]),1e-99). */
    movsd   144(%r9), %xmm2
    subsd   -80(%r9), %xmm2
    andpd   .LC_ABS(%rip), %xmm2
    maxsd   .LC_DENMIN(%rip), %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3               /* beta */

    /* z = d/(gamma[j]*p[j]). */
    movsd   40(%r9), %xmm2
    mulsd   32(%r9), %xmm2
    movapd  %xmm1, %xmm4
    divsd   %xmm2, %xmm4               /* z */

    /* A non-compressive triple has value one. */
    movsd   64(%r9), %xmm5             /* u[j+1] */
    comisd  -48(%r9), %xmm5            /* compare with u[j-1] */
    jb      .Lflat_compressed
    movsd   .LC_ONE(%rip), %xmm5
    jmp     .Lflat_value

.Lflat_compressed:
    /* clamp((0.85-beta)/0.1, 0, 1) */
    movsd   .LC_085(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   .LC_01(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    minsd   .LC_ONE(%rip), %xmm5

    /* max(previous, min((0.75-z)/0.5,1)) */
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

    movsd   %xmm0, -88(%rbp)

    /* s2 is cell c=k-1, whose q cell index is k+3. */
    leaq    3(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %rdi
    movq    %r10, %rax
    imulq   $112, %rax, %rax
    leaq    (%rbx,%rax), %rsi
    xorl    %r8d, %r8d                 /* variable number */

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
    addsd   %xmm7, %xmm6               /* b1 */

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
    addsd   %xmm8, %xmm7               /* b2 */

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
    addsd   %xmm9, %xmm8               /* b3 */

    /* tau = abs(b1-b3), c_k = 1+tau/(b_k+1e-36). */
    movapd  %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   .LC_ABS(%rip), %xmm9

    movapd  %xmm6, %xmm0
    addsd   .LC_EPS(%rip), %xmm0
    movapd  %xmm9, %xmm10
    divsd   %xmm0, %xmm10
    addsd   .LC_ONE(%rip), %xmm10      /* c1 */

    movapd  %xmm7, %xmm0
    addsd   .LC_EPS(%rip), %xmm0
    movapd  %xmm9, %xmm11
    divsd   %xmm0, %xmm11
    addsd   .LC_ONE(%rip), %xmm11      /* c2 */

    movapd  %xmm8, %xmm0
    addsd   .LC_EPS(%rip), %xmm0
    movapd  %xmm9, %xmm12
    divsd   %xmm0, %xmm12
    addsd   .LC_ONE(%rip), %xmm12      /* c3 */

    /* Right candidate 1: (2*s0-7*s1+11*s2)/6, weight 0.1*c1. */
    movapd  %xmm1, %xmm15
    mulsd   .LC_TWO(%rip), %xmm15
    movapd  %xmm2, %xmm0
    mulsd   .LC_SEVEN(%rip), %xmm0
    subsd   %xmm0, %xmm15
    movapd  %xmm3, %xmm0
    mulsd   .LC_ELEVEN(%rip), %xmm0
    addsd   %xmm0, %xmm15
    mulsd   .LC_SIXTH(%rip), %xmm15
    movapd  %xmm10, %xmm13
    mulsd   .LC_01(%rip), %xmm13
    mulsd   %xmm13, %xmm15
    movapd  %xmm15, %xmm14             /* numerator */

    /* Right candidate 2: (-s1+5*s2+2*s3)/6, weight 0.6*c2. */
    xorpd   %xmm15, %xmm15
    subsd   %xmm2, %xmm15
