    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

    /* Fixed stack-frame locations, relative to rbp. */
    .equ L_TINY,       -48
    .equ L_SMALLD,     -56
    .equ L_SMALLP,     -64
    .equ L_CVISC,      -72
    .equ L_FLAT,       -80
    .equ L_LEFT,       -88
    .equ L_RIGHT,      -96

    .equ L_S0,        -112
    .equ L_S1,        -120
    .equ L_S2,        -128
    .equ L_S3,        -136
    .equ L_S4,        -144
    .equ L_B1,        -152
    .equ L_B2,        -160
    .equ L_B3,        -168
    .equ L_C1,        -176
    .equ L_C2,        -184
    .equ L_C3,        -192
    .equ L_W1,        -200
    .equ L_W2,        -208
    .equ L_W3,        -216
    .equ L_RVAL,      -224
    .equ L_LVAL,      -232

    /*
     * Per-side Riemann scratch areas.  From each area's base:
     *   +0   sound speed
     *   +8   E
     *   +16  U[0..4]
     *   +56  F[0..4]
     */
    .equ L_LDATA,     -400
    .equ L_RDATA,     -512

    .equ L_SL,        -520
    .equ L_SR,        -528
    .equ L_QS,        -536
    .equ L_PS,        -544
    .equ L_SS,        -552
    .equ L_TSTAR,     -560
    .equ L_DSTAR,     -568
    .equ L_US,        -608       /* five doubles */

    .p2align 4
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $600, %rsp

    movq    %rdi, %r12                 /* n */
    movq    %rsi, %r13                 /* q */
    movq    %rdx, %r14                 /* shock */
    movq    %rcx, %r15                 /* hybrid */
    movq    %r8,  %rbx                 /* flux */

    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SMALLD(%rbp)
    movsd   %xmm2, L_SMALLP(%rbp)
    movsd   %xmm3, L_CVISC(%rbp)

    /*
     * Allocate flat[(n+2)], left[(n+2)*7], and right[(n+2)*7].
     * Their total size is 120*(n+2) bytes.
     */
    leaq    2(%r12), %rdx
    movq    %rdx, %rax
    imulq   $120, %rax, %rax
    subq    %rax, %rsp
    movq    %rsp, L_FLAT(%rbp)

    leaq    (%rsp,%rdx,8), %rcx
    movq    %rcx, L_LEFT(%rbp)

    movq    %rdx, %rax
    imulq   $56, %rax, %rax
    leaq    (%rcx,%rax), %rax
    movq    %rax, L_RIGHT(%rbp)

    /******************************************************************
     * 1. Flattening coefficients, cells -1 through n.
     ******************************************************************/
    leaq    112(%r13), %r8             /* cell j=-2 initially */
    movq    L_FLAT(%rbp), %r9
    leaq    2(%r12), %r11

.Lflat_cell:
    movsd   .LC_ONE(%rip), %xmm0        /* m = 1 */
    movq    %r8, %r10
    movl    $3, %ecx

.Lflat_j:
    /* d1 = abs(p[j+1] - p[j-1]) */
    movsd   88(%r10), %xmm1
    subsd   -24(%r10), %xmm1
    andpd   .LC_ABS_MASK(%rip), %xmm1

    /* d2 = abs(p[j+2] - p[j-2]); beta = d1/max(d2,1e-99) */
    movsd   144(%r10), %xmm2
    subsd   -80(%r10), %xmm2
    andpd   .LC_ABS_MASK(%rip), %xmm2
    maxsd   .LC_E99(%rip), %xmm2
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3               /* beta */

    /* z = d1/(gamma[j]*p[j]) */
    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    movsd   %xmm1, %xmm5
    divsd   %xmm4, %xmm5               /* z */

    /* g = max(0,min(1,(0.85-beta)/(0.85-0.75))) */
    movsd   .LC_085(%rip), %xmm2
    subsd   %xmm3, %xmm2
    movsd   .LC_085(%rip), %xmm4
    subsd   .LC_075(%rip), %xmm4
    divsd   %xmm4, %xmm2
    movsd   .LC_ONE(%rip), %xmm3
    minsd   %xmm2, %xmm3
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm3

    /* Test u[j+1] < u[j-1]. */
    movsd   64(%r10), %xmm2
    comisd  -48(%r10), %xmm2
    jb      .Lflat_decreasing

    movsd   .LC_ONE(%rip), %xmm3
    jmp     .Lflat_have_g

.Lflat_decreasing:
    /* g = max(g,min(1,(0.75-z)/0.5)) */
    movsd   .LC_075(%rip), %xmm4
    subsd   %xmm5, %xmm4
    divsd   .LC_HALF(%rip), %xmm4
    movsd   .LC_ONE(%rip), %xmm6
    minsd   %xmm4, %xmm6
    maxsd   %xmm6, %xmm3

.Lflat_have_g:
    minsd   %xmm3, %xmm0
    addq    $56, %r10
    decl    %ecx
    jne     .Lflat_j

    movsd   %xmm0, (%r9)
    addq    $56, %r8
    addq    $8, %r9
    decq    %r11
    jne     .Lflat_cell

    /******************************************************************
     * 2. Fifth-order reconstructions and flattening.
     ******************************************************************/
    leaq    56(%r13), %rsi             /* s0 is cell -3 for c=-1 */
    movq    L_FLAT(%rbp), %rdx
    movq    L_LEFT(%rbp), %rcx
    movq    L_RIGHT(%rbp), %r8
    leaq    2(%r12), %rdi

.Lrecon_cell:
    movq    %rsi, %r10
    movl    $7, %r9d

.Lrecon_variable:
    movsd   0(%r10), %xmm0
    movsd   %xmm0, L_S0(%rbp)
    movsd   56(%r10), %xmm0
    movsd   %xmm0, L_S1(%rbp)
    movsd   112(%r10), %xmm0
    movsd   %xmm0, L_S2(%rbp)
    movsd   168(%r10), %xmm0
    movsd   %xmm0, L_S3(%rbp)
    movsd   224(%r10), %xmm0
    movsd   %xmm0, L_S4(%rbp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   L_S1(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_S0(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_S2(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_13_12(%rip), %xmm1

    movsd   L_S1(%rbp), %xmm0
    mulsd   .LC_FOUR(%rip), %xmm0
    movsd   L_S0(%rbp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   L_S2(%rbp), %xmm0
    mulsd   .LC_THREE(%rip), %xmm0
    addsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_QUARTER(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, L_B1(%rbp)

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   L_S2(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_S1(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_S3(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_13_12(%rip), %xmm1

    movsd   L_S1(%rbp), %xmm2
    subsd   L_S3(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_QUARTER(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, L_B2(%rbp)

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd   L_S3(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_S2(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   L_S4(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC_13_12(%rip), %xmm1

    movsd   L_S3(%rbp), %xmm0
    mulsd   .LC_FOUR(%rip), %xmm0
    movsd   L_S2(%rbp), %xmm2
    mulsd   .LC_THREE(%rip), %xmm2
    subsd   %xmm0, %xmm2
    addsd   L_S4(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC_QUARTER(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, L_B3(%rbp)

    /* tau = abs(b1-b3), then ck = 1+tau/(bk+1e-36). */
    movsd   L_B1(%rbp), %xmm0
    subsd   L_B3(%rbp), %xmm0
    andpd   .LC_ABS_MASK(%rip), %xmm0

    movsd   L_B1(%rbp), %xmm1
    addsd   .LC_E36(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .LC_ONE(%rip), %xmm2
    movsd   %xmm2, L_C1(%rbp)

    movsd   L_B2(%rbp), %xmm1
    addsd   .LC_E36(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .LC_ONE(%rip), %xmm2
    movsd   %xmm2, L_C2(%rbp)

    movsd   L_B3(%rbp), %xmm1
    addsd   .LC_E36(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .LC_ONE(%rip), %xmm2
    movsd   %xmm2, L_C3(%rbp)

    /* Right weights, d=(0.1,0.6,0.3). */
    movsd   L_C1(%rbp), %xmm1
    mulsd   .LC_D01(%rip), %xmm1
    movsd   L_C2(%rbp), %xmm2
    mulsd   .LC_D06(%rip), %xmm2
    movsd   L_C3(%rbp), %xmm3
    mulsd   .LC_D03(%rip), %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4
    divsd   %xmm4, %xmm1
    divsd   %xmm4, %xmm2
    divsd   %xmm4, %xmm3
    movsd   %xmm1, L_W1(%rbp)
    movsd   %xmm2, L_W2(%rbp)
    movsd   %xmm3, L_W3(%rbp)

    /* First right stencil: (2*s0-7*s1+11*s2)/6. */
    movsd   L_S0(%rbp), %xmm0
    mulsd   .LC_TWO(%rip), %xmm0
    movsd   L_S1(%rbp), %xmm1
    mulsd   .LC_SEVEN(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_S2(%rbp), %xmm1
    mulsd   .LC_ELEVEN(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_SIX(%rip), %xmm0
    mulsd   L_W1(%rbp), %xmm0
    movsd   %xmm0, %xmm5

    /* Second right stencil: (-s1+5*s2+2*s3)/6. */
    movsd   L_S2(%rbp), %xmm0
    mulsd   .LC_FIVE(%rip), %xmm0
    subsd   L_S1(%rbp), %xmm0
    movsd   L_S3(%rbp), %xmm1
    mulsd   .LC_TWO(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_SIX(%rip), %xmm0
    mulsd   L_W2(%rbp), %xmm0
    addsd   %xmm0, %xmm5

    /* Third right stencil: (2*s2+5*s3-s4)/6. */
    movsd   L_S2(%rbp), %xmm0
    mulsd   .LC_TWO(%rip), %xmm0
    movsd   L_S3(%rbp), %xmm1
    mulsd   .LC_FIVE(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   L_S4(%rbp), %xmm0
    divsd   .LC_SIX(%rip), %xmm0
    mulsd   L_W3(%rbp), %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, L_RVAL(%rbp)

    /* Left weights, d=(0.3,0.6,0.1). */
    movsd   L_C1(%rbp), %xmm1
    mulsd   .LC_D03(%rip), %xmm1
    movsd   L_C2(%rbp), %xmm2
    mulsd   .LC_D06(%rip), %xmm2
    movsd   L_C3(%rbp), %xmm3
    mulsd   .LC_D01(%rip), %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4
    divsd   %xmm4, %xmm1
    divsd   %xmm4, %xmm2
    divsd   %xmm4, %xmm3
    movsd   %xmm1, L_W1(%rbp)
    movsd   %xmm2, L_W2(%rbp)
    movsd   %xmm3, L_W3(%rbp)

    /* First left stencil: (-s0+5*s1+2*s2)/6. */
    movsd   L_S1(%rbp), %xmm0
    mulsd   .LC_FIVE(%rip), %xmm0
    subsd   L_S0(%rbp), %xmm0
    movsd   L_S2(%rbp), %xmm1
    mulsd   .LC_TWO(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_SIX(%rip), %xmm0
    mulsd   L_W1(%rbp), %xmm0
    movsd   %xmm0, %xmm5

    /* Second left stencil: (2*s1+5*s2-s3)/6. */
    movsd   L_S1(%rbp), %xmm0
    mulsd   .LC_TWO(%rip), %xmm0
    movsd   L_S2(%rbp), %xmm1
    mulsd   .LC_FIVE(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   L_S3(%rbp), %xmm0
    divsd   .LC_SIX(%rip), %xmm0
    mulsd   L_W2(%rbp), %xmm0
    addsd   %xmm0, %xmm5

    /* Third left stencil: (11*s2-7*s3+2*s4)/6. */
    movsd   L_S2(%rbp), %xmm0
    mulsd   .LC_ELEVEN(%rip), %xmm0
    movsd   L_S3(%rbp), %xmm1
    mulsd   .LC_SEVEN(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_S4(%rbp), %xmm1
    mulsd   .LC_TWO(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .LC_SIX(%rip), %xmm0
    mulsd   L_W3(%rbp), %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, L_LVAL(%rbp)

    /* Blend both reconstructions with the cell-centered value. */
    movsd   (%rdx), %xmm0              /* flat[c] */
    movsd   L_RVAL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .LC_ONE(%rip), %xmm2
    subsd   %xmm0, %xmm2               /* 1-flat */
    movsd   L_S2(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1               /* r */

    movsd   L_LVAL(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   L_S2(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4               /* l */

    /* If (r-s2)*(s2-l) <= 0, use s2 for both states. */
    movsd   %xmm1, %xmm6
    subsd   L_S2(%rbp), %xmm6
    movsd   L_S2(%rbp), %xmm7
    subsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm6
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm6
    ja      .Lrecon_keep
    movsd   L_S2(%rbp), %xmm1
    movsd   L_S2(%rbp), %xmm4

.Lrecon_keep:
    movsd   %xmm1, (%r8)
    movsd   %xmm4, (%rcx)
    addq    $8, %r10
    addq    $8, %r8
    addq    $8, %rcx
    decl    %r9d
    jne     .Lrecon_variable

    /* Clamp density and pressure in both completed states. */
    movsd   -56(%rcx), %xmm0
    maxsd   L_SMALLD(%rbp), %xmm0
    movsd   %xmm0, -56(%rcx)
    movsd   -24(%rcx), %xmm0
    maxsd   L_SMALLP(%rbp), %xmm0
    movsd   %xmm0, -24(%rcx)

    movsd   -56(%r8), %xmm0
    maxsd   L_SMALLD(%rbp), %xmm0
    movsd   %xmm0, -56(%r8)
    movsd   -24(%r8), %xmm0
    maxsd   L_SMALLP(%rbp), %xmm0
    movsd   %xmm0, -24(%r8)

    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lrecon_cell

    /******************************************************************
     * 3 and 4. Riemann fluxes and artificial viscosity.
     *
     * rdi = L state, rsi = R state, r13 = q cell A=f-1,
     * r14 = &shock[f], rbx = current five-double output flux,
     * r8 = number of faces remaining.
     ******************************************************************/
    movq    L_RIGHT(%rbp), %rdi         /* right[-1] */
    movq    L_LEFT(%rbp), %rsi
    addq    $56, %rsi                   /* left[0] */
    leaq    168(%r13), %r13             /* q cell -1 */
    leaq    1(%r12), %r8
    xorpd   %xmm15, %xmm15              /* permanent scalar zero */

.Lface_loop:
    /* Start with F=0, also the required tiny-state result. */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%rbx)
    movsd   %xmm0, 8(%rbx)
    movsd   %xmm0, 16(%rbx)
    movsd   %xmm0, 24(%rbx)
    movsd   %xmm0, 32(%rbx)

    /* Tiny-state test for rho_L, rho_R, p_L, p_R. */
    movsd   0(%rdi), %xmm0
    comisd  %xmm15, %xmm0
    jbe     1f
    comisd  L_TINY(%rbp), %xmm0
    jb      .Lface_tiny_zero
1:
    movsd   0(%rsi), %xmm0
    comisd  %xmm15, %xmm0
    jbe     2f
    comisd  L_TINY(%rbp), %xmm0
    jb      .Lface_tiny_zero
2:
    movsd   32(%rdi), %xmm0
    comisd  %xmm15, %xmm0
    jbe     3f
    comisd  L_TINY(%rbp), %xmm0
    jb      .Lface_tiny_zero
3:
    movsd   32(%rsi), %xmm0
    comisd  %xmm15, %xmm0
    jbe     4f
    comisd  L_TINY(%rbp), %xmm0
    jb      .Lface_tiny_zero
4:

    /* Form sound speed, E, U, and F for L and then R. */
    movq    %rdi, %r11
    leaq    L_LDATA(%rbp), %r10
    movl    $2, %r9d

.Lriemann_state:
    movsd   40(%r11), %xmm1
    mulsd   32(%r11), %xmm1
    divsd   0(%r11), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, 0(%r10)             /* c */

    /* E = 0.5*rho*(u^2+v^2+w^2)+re */
    movsd   8(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   0(%r11), %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   .LC_HALF(%rip), %xmm0
    addsd   48(%r11), %xmm0
    movsd   %xmm0, 8(%r10)             /* E */

    /* U = (rho,rho*u,rho*v,rho*w,E). */
    movsd   0(%r11), %xmm0
    movsd   %xmm0, 16(%r10)
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, 24(%r10)
    movsd   0(%r11), %xmm0
    mulsd   16(%r11), %xmm0
    movsd   %xmm0, 32(%r10)
    movsd   0(%r11), %xmm0
    mulsd   24(%r11), %xmm0
    movsd   %xmm0, 40(%r10)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 48(%r10)

    /* Physical flux F. */
    movsd   24(%r10), %xmm0            /* rho*u */
    movsd   %xmm0, 56(%r10)
    mulsd   8(%r11), %xmm0
    addsd   32(%r11), %xmm0
    movsd   %xmm0, 64(%r10)

    movsd   24(%r10), %xmm0
    mulsd   16(%r11), %xmm0
    movsd   %xmm0, 72(%r10)
    movsd   24(%r10), %xmm0
    mulsd   24(%r11), %xmm0
    movsd   %xmm0, 80(%r10)

    movsd   8(%r10), %xmm0
    addsd   32(%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, 88(%r10)

    decl    %r9d
    jz      .Lriemann_states_ready
    movq    %rsi, %r11
    leaq    L_RDATA(%rbp), %r10
    jmp     .Lriemann_state

.Lriemann_states_ready:
    /* SL = min(uL-cL,uR-cR), SR = max(uL+cL,uR+cR). */
    movsd   8(%rdi), %xmm0
    subsd   L_LDATA(%rbp), %xmm0
    movsd   8(%rsi), %xmm1
    subsd   L_RDATA(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, L_SL(%rbp)

    movsd   8(%rdi), %xmm0
    addsd   L_LDATA(%rbp), %xmm0
    movsd   8(%rsi), %xmm1
    addsd   L_RDATA(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, L_SR(%rbp)

    testq   %r15, %r15
    jz      .Lregular_riemann
    cmpq    $0, 0(%r14)
    jne     .Lhll_riemann
    cmpq    $0, 8(%r14)
    je      .Lregular_riemann

.Lhll_riemann:
    movsd   L_SL(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    ja      .Lcopy_left_flux
    movsd   L_SR(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jb      .Lcopy_right_flux

    /* F=(SR*FL-SL*FR+SR*SL*(UR-UL))/(SR-SL). */
    movsd   L_SR(%rbp), %xmm6
    subsd   L_SL(%rbp), %xmm6          /* denominator */
    movsd   L_SR(%rbp), %xmm7
    mulsd   L_SL(%rbp), %xmm7          /* SR*SL */
    xorl    %eax, %eax

.Lhll_components:
    movsd   L_LDATA+56(%rbp,%rax,1), %xmm0
    mulsd   L_SR(%rbp), %xmm0
    movsd   L_RDATA+56(%rbp,%rax,1), %xmm1
    mulsd   L_SL(%rbp), %xmm1
    subsd   %xmm1, %xmm0

    movsd   L_RDATA+16(%rbp,%rax,1), %xmm2
    subsd   L_LDATA+16(%rbp,%rax,1), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%rbx,%rax,1)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhll_components
    jmp     .Lviscosity

.Lregular_riemann:
    movsd   L_SL(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jae     .Lcopy_left_flux

    /* Compute qs and ps. */
    movsd   L_SR(%rbp), %xmm0
    subsd   8(%rsi), %xmm0             /* SR-uR */
    movsd   L_SL(%rbp), %xmm1
    subsd   8(%rdi), %xmm1             /* SL-uL */

    movsd   0(%rsi), %xmm2
    mulsd   8(%rsi), %xmm2
    mulsd   %xmm0, %xmm2               /* rhoR*uR*(SR-uR) */
    movsd   0(%rdi), %xmm3
    mulsd   8(%rdi), %xmm3
    mulsd   %xmm1, %xmm3               /* rhoL*uL*(SL-uL) */
    subsd   %xmm3, %xmm2
    addsd   32(%rdi), %xmm2
    subsd   32(%rsi), %xmm2            /* qs numerator */

    movsd   0(%rsi), %xmm4
    mulsd   %xmm0, %xmm4               /* rhoR*(SR-uR) */
    movsd   0(%rdi), %xmm5
    mulsd   %xmm1, %xmm5               /* rhoL*(SL-uL) */
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm2
    movsd   %xmm2, L_QS(%rbp)

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movsd   0(%rdi), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm2, %xmm4
    subsd   8(%rdi), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   32(%rdi), %xmm3
    movsd   %xmm3, L_PS(%rbp)

    movsd   L_QS(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jae     .Lstar_left

    movsd   L_SR(%rbp), %xmm0
    comisd  %xmm15, %xmm0
    jae     .Lstar_right
    jmp     .Lcopy_right_flux

.Lstar_left:
    movq    %rdi, %r11                 /* K = L */
    leaq    L_LDATA(%rbp), %r10
    movsd   L_SL(%rbp), %xmm0
    movsd   %xmm0, L_SS(%rbp)
    jmp     .Lstar_build

.Lstar_right:
    movq    %rsi, %r11                 /* K = R */
    leaq    L_RDATA(%rbp), %r10
    movsd   L_SR(%rbp), %xmm0
    movsd   %xmm0, L_SS(%rbp)

.Lstar_build:
    /* Save S-uK and d=S-qs. */
    movsd   L_SS(%rbp), %xmm0
    subsd   8(%r11), %xmm0
    movsd   %xmm0, L_TSTAR(%rbp)
    movsd   L_SS(%rbp), %xmm1
    subsd   L_QS(%rbp), %xmm1
    movsd   %xmm1, L_DSTAR(%rbp)

    /* Us[0] = rhoK*(S-uK)/d. */
    movsd   0(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, L_US(%rbp)

    /* Us[1] = Us[0]*qs. */
    mulsd   L_QS(%rbp), %xmm2
    movsd   %xmm2, L_US+8(%rbp)

    /* Us[2] = rhoK*vK*(S-uK)/d. */
    movsd   0(%r11), %xmm2
    mulsd   16(%r11), %xmm2
    mulsd   L_TSTAR(%rbp), %xmm2
    divsd   L_DSTAR(%rbp), %xmm2
    movsd   %xmm2, L_US+16(%rbp)

    /* Us[3] = rhoK*wK*(S-uK)/d. */
    movsd   0(%r11), %xmm2
    mulsd   24(%r11), %xmm2
    mulsd   L_TSTAR(%rbp), %xmm2
    divsd   L_DSTAR(%rbp), %xmm2
    movsd   %xmm2, L_US+24(%rbp)

    /* Us[4] = EK*(S-uK)/d + (ps*qs-pK*uK)/d. */
    movsd   8(%r10), %xmm2
    mulsd   L_TSTAR(%rbp), %xmm2
    divsd   L_DSTAR(%rbp), %xmm2

    movsd   L_PS(%rbp), %xmm3
    mulsd   L_QS(%rbp), %xmm3
    movsd   32(%r11), %xmm4
    mulsd   8(%r11), %xmm4
    subsd   %xmm4, %xmm3
    divsd   L_DSTAR(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, L_US+32(%rbp)

    /* F = FK + S*(Us-UK). */
    xorl    %eax, %eax

.Lstar_components:
    movsd   L_US(%rbp,%rax,1), %xmm0
    subsd   16(%r10,%rax,1), %xmm0
    mulsd   L_SS(%rbp), %xmm0
    addsd   56(%r10,%rax,1), %xmm0
    movsd   %xmm0, (%rbx,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lstar_components
    jmp     .Lviscosity

.Lcopy_left_flux:
    leaq    L_LDATA+56(%rbp), %r10
    jmp     .Lcopy_flux

.Lcopy_right_flux:
    leaq    L_RDATA+56(%rbp), %r10

.Lcopy_flux:
    xorl    %eax, %eax

.Lcopy_flux_components:
    movsd   (%r10,%rax,1), %xmm0
    movsd   %xmm0, (%rbx,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lcopy_flux_components
    jmp     .Lviscosity

.Lface_tiny_zero:
    /* The five output components already contain zero. */

.Lviscosity:
    /* nu = cvisc*max(-(uB-uA),0), using original q states. */
    movsd   64(%r13), %xmm0            /* uB */
    subsd   8(%r13), %xmm0             /* uB-uA */
    movapd  %xmm15, %xmm1
    subsd   %xmm0, %xmm1               /* -(uB-uA) */
    maxsd   %xmm15, %xmm1
    mulsd   L_CVISC(%rbp), %xmm1
    movapd  %xmm1, %xmm7               /* nu */

    /* Mass: nu*(rhoA-rhoB). */
    movsd   0(%r13), %xmm0
    subsd   56(%r13), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   0(%rbx), %xmm0
    movsd   %xmm0, 0(%rbx)

    /* x-momentum: nu*(rhoA*uA-rhoB*uB). */
    movsd   0(%r13), %xmm0
    mulsd   8(%r13), %xmm0
    movsd   56(%r13), %xmm1
    mulsd   64(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   8(%rbx), %xmm0
    movsd   %xmm0, 8(%rbx)

    /* y-momentum: nu*(rhoA*vA-rhoB*vB). */
    movsd   0(%r13), %xmm0
    mulsd   16(%r13), %xmm0
    movsd   56(%r13), %xmm1
    mulsd   72(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   16(%rbx), %xmm0
    movsd   %xmm0, 16(%rbx)

    /* z-momentum: nu*(rhoA*wA-rhoB*wB). */
    movsd   0(%r13), %xmm0
    mulsd   24(%r13), %xmm0
    movsd   56(%r13), %xmm1
    mulsd   80(%r13), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   24(%rbx), %xmm0
    movsd   %xmm0, 24(%rbx)

    /* Energy conserved variable for A. */
    movsd   8(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%r13), %xmm0
    mulsd   .LC_HALF(%rip), %xmm0
    addsd   48(%r13), %xmm0

    /* Energy conserved variable for B. */
    movsd   64(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   72(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm2
    movsd   80(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm2
    mulsd   56(%r13), %xmm2
    mulsd   .LC_HALF(%rip), %xmm2
    addsd   104(%r13), %xmm2

    subsd   %xmm2, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   32(%rbx), %xmm0
    movsd   %xmm0, 32(%rbx)

    /* Advance to the next face. */
    addq    $56, %rdi
    addq    $56, %rsi
    addq    $56, %r13
    addq    $8, %r14
    addq    $40, %rbx
    decq    %r8
    jne     .Lface_loop

    /* Discard all local and dynamically allocated storage. */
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
.LC_ABS_MASK:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .p2align 3
.LC_E99:
    .double 1e-99
.LC_E36:
    .double 1e-36
.LC_ONE:
    .double 1.0
.LC_HALF:
    .double 0.5
.LC_QUARTER:
    .double 0.25
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_13_12:
    .double 1.0833333333333333333333333333333333
.LC_TWO:
    .double 2.0
.LC_THREE:
    .double 3.0
.LC_FOUR:
    .double 4.0
.LC_FIVE:
    .double 5.0
.LC_SIX:
    .double 6.0
.LC_SEVEN:
    .double 7.0
.LC_ELEVEN:
    .double 11.0
.LC_D01:
    .double 0.1
.LC_D06:
    .double 0.6
.LC_D03:
    .double 0.3

    .section .note.GNU-stack,"",@progbits
