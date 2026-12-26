    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp

    /* Save arguments */
    movq    %rdi, -8(%rbp)      /* n */
    movq    %rsi, -16(%rbp)     /* q */
    movq    %rdx, -24(%rbp)     /* shock */
    movl    %ecx, -28(%rbp)     /* hybrid */
    movsd   %xmm0, -32(%rbp)    /* tiny */
    movsd   %xmm1, -40(%rbp)    /* smalldens */
    movsd   %xmm2, -48(%rbp)    /* smallpres */
    movsd   %xmm3, -56(%rbp)    /* cvisc */
    movq    %r8,  -64(%rbp)     /* flux */

    /* Step 1: Flattening coefficients for cells -1..n */
    movq    -8(%rbp), %r15      /* n */
    
    /* Allocate array for coefficients: n+2 doubles (cells -1..n) */
    movq    %r15, %rax
    addq    $3, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r13          /* coeff array, coeff[c+1] */

    /* Loop over c = -1 to n */
    movq    $-1, %rbx
.Lflatten_c_loop:
    cmpq    %r15, %rbx
    jg      .Lflatten_done

    movsd   .Lone, %xmm7        /* min = 1.0 */
    movq    %rbx, %r10
    subq    $1, %r10
    call    flatten_one
    minsd   %xmm0, %xmm7
    movq    %rbx, %r10
    call    flatten_one
    minsd   %xmm0, %xmm7
    movq    %rbx, %r10
    addq    $1, %r10
    call    flatten_one
    minsd   %xmm0, %xmm7

    movq    %rbx, %rax
    addq    $1, %rax
    movsd   %xmm7, (%r13,%rax,8)

    incq    %rbx
    jmp     .Lflatten_c_loop
.Lflatten_done:

    /* Step 2: Reconstruction - allocate L and R arrays */
    movq    %r15, %rax
    addq    $2, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r12          /* L array */
    subq    %rax, %rsp
    movq    %rsp, %r14          /* R array */

    /* Loop over cells c = -1..n */
    movq    $-1, %r10
.Lrecon_c_loop:
    cmpq    %r15, %r10
    jg      .Lrecon_done

    movq    %r10, %rax
    addq    $1, %rax
    movsd   (%r13,%rax,8), %xmm8   /* coeff */

    /* Loop over 7 variables */
    xorl    %r11d, %r11d
.Lrecon_v_loop:
    cmpl    $7, %r11d
    jge     .Lrecon_v_done

    /* Load s0..s4 */
    movq    %r10, %rax
    subq    $2, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm0   /* s0 */

    movq    %r10, %rax
    subq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm1   /* s1 */

    movq    %r10, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm2   /* s2 */

    movq    %r10, %rax
    addq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm3   /* s3 */

    movq    %r10, %rax
    addq    $2, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm4   /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addpd   %xmm1, %xmm6
    subpd   %xmm6, %xmm5
    addpd   %xmm2, %xmm5
    movapd  %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   .L13_12, %xmm7

    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lfour, %xmm6
    subpd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lthree, %xmm6
    addpd   %xmm6, %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm5, %xmm6
    mulsd   .Lquarter, %xmm6
    addpd   %xmm6, %xmm7
    movsd   %xmm7, -80(%rbp)       /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd  %xmm1, %xmm5
    movapd  %xmm2, %xmm6
    addpd   %xmm2, %xmm6
    subpd   %xmm6, %xmm5
    addpd   %xmm3, %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm5, %xmm6
    mulsd   .L13_12, %xmm6

    movapd  %xmm1, %xmm5
    subpd   %xmm3, %xmm5
    movapd  %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   .Lquarter, %xmm7
    addpd   %xmm6, %xmm7
    movsd   %xmm7, -88(%rbp)       /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movapd  %xmm2, %xmm5
    movapd  %xmm3, %xmm6
    addpd   %xmm3, %xmm6
    subpd   %xmm6, %xmm5
    addpd   %xmm4, %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm5, %xmm6
    mulsd   .L13_12, %xmm6

    movapd  %xmm2, %xmm5
    mulsd   .Lthree, %xmm5
    movapd  %xmm3, %xmm7
    mulsd   .Lfour, %xmm7
    subpd   %xmm7, %xmm5
    addpd   %xmm4, %xmm5
    movapd  %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   .Lquarter, %xmm7
    addpd   %xmm6, %xmm7
    movsd   %xmm7, -96(%rbp)       /* b3 */

    /* tau = |b1 - b3| */
    movsd   -80(%rbp), %xmm5
    subsd   -96(%rbp), %xmm5
    andpd   .Labs_mask, %xmm5
    movsd   %xmm5, -104(%rbp)   /* tau */

    /* c1, c2, c3 */
    movsd   -80(%rbp), %xmm5
    addsd   .Leps, %xmm5
    movsd   -104(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone, %xmm6
    movsd   %xmm6, -112(%rbp)   /* c1 */

    movsd   -88(%rbp), %xmm5
    addsd   .Leps, %xmm5
    movsd   -104(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone, %xmm6
    movsd   %xmm6, -120(%rbp)   /* c2 */

    movsd   -96(%rbp), %xmm5
    addsd   .Leps, %xmm5
    movsd   -104(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone, %xmm6
    movsd   %xmm6, -128(%rbp)   /* c3 */

    /* Right face value */
    movapd  %xmm0, %xmm5
    mulsd   .Ltwo, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lseven, %xmm6
    subpd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Leleven, %xmm6
    addpd   %xmm6, %xmm5
    divsd   .Lsix, %xmm5
    movsd   -112(%rbp), %xmm6
    mulsd   .L0_1, %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, -136(%rbp)

    movapd  %xmm1, %xmm5
    xorps   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm2, %xmm5
    mulsd   .Lfive, %xmm5
    addpd   %xmm5, %xmm6
    movapd  %xmm3, %xmm5
    mulsd   .Ltwo, %xmm5
    addpd   %xmm5, %xmm6
    divsd   .Lsix, %xmm6
    movsd   -120(%rbp), %xmm5
    mulsd   .L0_6, %xmm5
    mulsd   %xmm5, %xmm6
    addsd   -136(%rbp), %xmm6

    movapd  %xmm2, %xmm5
    mulsd   .Ltwo, %xmm5
    movapd  %xmm3, %xmm7
    mulsd   .Lfive, %xmm7
    addpd   %xmm7, %xmm5
    subpd   %xmm4, %xmm5
    divsd   .Lsix, %xmm5
    movsd   -128(%rbp), %xmm7
    mulsd   .L0_3, %xmm7
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm6

    movsd   -112(%rbp), %xmm5
    mulsd   .L0_1, %xmm5
    movsd   -120(%rbp), %xmm7
    mulsd   .L0_6, %xmm7
    addpd   %xmm7, %xmm5
    movsd   -128(%rbp), %xmm7
    mulsd   .L0_3, %xmm7
    addpd   %xmm7, %xmm5
    divsd   %xmm5, %xmm6

    mulsd   %xmm8, %xmm6
    movsd   .Lone, %xmm5
    subsd   %xmm8, %xmm5
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm6
    movsd   %xmm6, -144(%rbp)   /* right */

    /* Left face value */
    movapd  %xmm0, %xmm5
    xorps   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm1, %xmm5
    mulsd   .Lfive, %xmm5
    addpd   %xmm5, %xmm6
    movapd  %xmm2, %xmm5
    mulsd   .Ltwo, %xmm5
    addpd   %xmm5, %xmm6
    divsd   .Lsix, %xmm6
    movsd   -112(%rbp), %xmm5
    mulsd   .L0_3, %xmm5
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, -152(%rbp)

    movapd  %xmm1, %xmm5
    mulsd   .Ltwo, %xmm5
    movapd  %xmm2, %xmm7
    mulsd   .Lfive, %xmm7
    addpd   %xmm7, %xmm5
    subpd   %xmm3, %xmm5
    divsd   .Lsix, %xmm5
    movsd   -120(%rbp), %xmm7
    mulsd   .L0_6, %xmm7
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm6

    movapd  %xmm2, %xmm5
    mulsd   .Leleven, %xmm5
    movapd  %xmm3, %xmm7
    mulsd   .Lseven, %xmm7
    subpd   %xmm7, %xmm5
    movapd  %xmm4, %xmm7
    mulsd   .Ltwo, %xmm7
    addpd   %xmm7, %xmm5
    divsd   .Lsix, %xmm5
    movsd   -128(%rbp), %xmm7
    mulsd   .L0_1, %xmm7
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm6

    movsd   -112(%rbp), %xmm5
    mulsd   .L0_1, %xmm5
    movsd   -120(%rbp), %xmm7
    mulsd   .L0_6, %xmm7
    addpd   %xmm7, %xmm5
    movsd   -128(%rbp), %xmm7
    mulsd   .L0_3, %xmm7
    addpd   %xmm7, %xmm5
    divsd   %xmm5, %xmm6

    mulsd   %xmm8, %xmm6
    movsd   .Lone, %xmm5
    subsd   %xmm8, %xmm5
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm6
    movsd   %xmm6, -160(%rbp)   /* left */

    /* Monotonicity check */
    movsd   -144(%rbp), %xmm0   /* right */
    movsd   -160(%rbp), %xmm1   /* left */
    movq    %r10, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    %r11, %rcx
    movsd   (%rsi,%rcx,8), %xmm3  /* original s2 */

    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4          /* right - s2 */
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5          /* s2 - left */
    mulsd   %xmm5, %xmm4
    movsd   .Lzero, %xmm5
    comisd  %xmm5, %xmm4
    ja      .Lmonotonic_ok

    movsd   %xmm3, %xmm0
    movsd   %xmm3, %xmm1
.Lmonotonic_ok:

    /* Store left and right */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax
    addq    %r11, %rax
    leaq    (%r12,%rax,8), %rcx
    movsd   %xmm1, (%rcx)

    leaq    (%r14,%rax,8), %rcx
    movsd   %xmm0, (%rcx)

    incl    %r11d
    jmp     .Lrecon_v_loop
.Lrecon_v_done:

    /* Apply floors to density and pressure */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax

    leaq    (%r12,%rax,8), %rcx
    movsd   -40(%rbp), %xmm0
    maxsd   (%rcx), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   -48(%rbp), %xmm0
    maxsd   32(%rcx), %xmm0
    movsd   %xmm0, 32(%rcx)

    leaq    (%r14,%rax,8), %rcx
    movsd   -40(%rbp), %xmm0
    maxsd   (%rcx), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   -48(%rbp), %xmm0
    maxsd   32(%rcx), %xmm0
    movsd   %xmm0, 32(%rcx)

    incq    %r10
    jmp     .Lrecon_c_loop
.Lrecon_done:

    /* Step 3 & 4: Riemann solver and viscosity */
    movq    $0, %rbx
.Lface_loop:
    cmpq    %r15, %rbx
    jg      .Lface_done

    /* Left state pointer: R[cell f-1] = R[(f)*7] */
    movq    %rbx, %rax
    imulq   $7, %rax
    leaq    (%r14,%rax,8), %rdx   /* left pointer in rdx */
    
    /* Right state pointer: L[cell f] = L[(f+1)*7] */
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   $7, %rax
    leaq    (%r12,%rax,8), %rcx   /* right pointer in rcx */

    /* Check tiny condition */
    movsd   (%rdx), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face
    movsd   32(%rdx), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face

    movsd   (%rcx), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face
    movsd   32(%rcx), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face

    /* Compute sound speeds */
    movsd   (%rdx), %xmm6         /* rhoL */
    movsd   8(%rdx), %xmm7        /* uL */
    movsd   32(%rdx), %xmm8       /* pL */
    movsd   40(%rdx), %xmm9       /* gammaL */

    movapd  %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0
    sqrtsd  %xmm0, %xmm13         /* cL */

    movsd   (%rcx), %xmm6         /* rhoR */
    movsd   8(%rcx), %xmm7        /* uR */
    movsd   32(%rcx), %xmm8       /* pR */
    movsd   40(%rcx), %xmm9       /* gammaR */

    movapd  %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0
    sqrtsd  %xmm0, %xmm14         /* cR */

    /* SL, SR */
    movsd   8(%rdx), %xmm0
    subsd   %xmm13, %xmm0
    movsd   8(%rcx), %xmm1
    subsd   %xmm14, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -168(%rbp)     /* SL */

    movsd   8(%rdx), %xmm0
    addsd   %xmm13, %xmm0
    movsd   8(%rcx), %xmm1
    addsd   %xmm14, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)     /* SR */

    /* Check hybrid */
    movl    -28(%rbp), %eax
    testl   %eax, %eax
    je      .Lnon_hybrid

    movq    -24(%rbp), %rax
    movq    %rbx, %rsi
    decq    %rsi
    movq    (%rax,%rsi,8), %rdi
    movq    (%rax,%rbx,8), %rsi
    orq     %rsi, %rdi
    testq   %rdi, %rdi
    jne     .Ldo_hybrid_solver
.Lnon_hybrid:

    /* Non-hybrid HLLC solver */
    /* Compute conserved and physical fluxes for both sides */
    /* Left side */
    movsd   (%rdx), %xmm6         /* rhoL */
    movsd   8(%rdx), %xmm7        /* uL */
    movsd   24(%rdx), %xmm8       /* vL */
    movsd   32(%rdx), %xmm9       /* wL */
    movsd   40(%rdx), %xmm10      /* pL */
    movsd   48(%rdx), %xmm11      /* eintL */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eintL */
    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -184(%rbp)     /* EL */

    /* Store left conserved vector */
    movsd   %xmm6, -192(%rbp)
    movapd  %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -200(%rbp)
    movapd  %xmm6, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, -208(%rbp)
    movapd  %xmm6, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, -216(%rbp)

    /* Right side */
    movsd   (%rcx), %xmm6         /* rhoR */
    movsd   8(%rcx), %xmm7        /* uR */
    movsd   24(%rcx), %xmm8       /* vR */
    movsd   32(%rcx), %xmm9       /* wR */
    movsd   40(%rcx), %xmm10      /* pR */
    movsd   48(%rcx), %xmm11      /* eintR */

    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -224(%rbp)     /* ER */

    movsd   %xmm6, -232(%rbp)
    movapd  %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -240(%rbp)

    /* Compute qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   -232(%rbp), %xmm0     /* rhoR */
    movsd   8(%rcx), %xmm1        /* uR */
    movsd   -176(%rbp), %xmm2     /* SR */
    movapd  %xmm2, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3          /* rhoR*uR*(SR-uR) */

    movsd   -192(%rbp), %xmm0     /* rhoL */
    movsd   8(%rdx), %xmm1        /* uL */
    movsd   -168(%rbp), %xmm2     /* SL */
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4          /* rhoL*uL*(SL-uL) */
    subsd   %xmm4, %xmm3

    movsd   40(%rdx), %xmm4       /* pL */
    movsd   40(%rcx), %xmm5       /* pR */
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

    movsd   -232(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movsd   -176(%rbp), %xmm2
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -192(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   -168(%rbp), %xmm2
    movapd  %xmm2, %xmm5
    subsd   %xmm1, %xmm5
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, -248(%rbp)     /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   -168(%rbp), %xmm2
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -248(%rbp), %xmm5
    subsd   %xmm1, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   40(%rdx), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -256(%rbp)     /* ps */

    /* Choose branch */
    movsd   .Lzero, %xmm0
    movsd   -248(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lqs_neg
    /* qs >= 0: left side */
    movsd   -168(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   -168(%rbp), %xmm3
    movsd   -248(%rbp), %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5
    divsd   %xmm5, %xmm2
    movsd   %xmm2, -264(%rbp)     /* r */

    /* Compute left side HLLC flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* Mass */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -168(%rbp), %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    subpd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    addpd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi)

    /* x-mom */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rdx), %xmm3
    addpd   %xmm3, %xmm2
    movsd   -248(%rbp), %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   %xmm3, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm0, %xmm6
    subpd   %xmm6, %xmm5
    mulsd   -168(%rbp), %xmm5
    addpd   %xmm2, %xmm5
    movsd   %xmm5, 8(%rdi)

    /* y-mom */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   24(%rdx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    subpd   %xmm6, %xmm5
    mulsd   -168(%rbp), %xmm5
    addpd   %xmm3, %xmm5
    movsd   %xmm5, 16(%rdi)

    /* z-mom */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   32(%rdx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    subpd   %xmm6, %xmm5
    mulsd   -168(%rbp), %xmm5
    addpd   %xmm3, %xmm5
    movsd   %xmm5, 24(%rdi)

    /* Energy */
    movsd   -184(%rbp), %xmm0
    movsd   40(%rdx), %xmm1
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm2
    movsd   8(%rdx), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   -256(%rbp), %xmm6
    movsd   -248(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   40(%rdx), %xmm7
    movsd   8(%rdx), %xmm8
    mulsd   %xmm8, %xmm7
    subpd   %xmm7, %xmm6
    movsd   -168(%rbp), %xmm7
    movsd   -248(%rbp), %xmm8
    movapd  %xmm7, %xmm9
    subsd   %xmm8, %xmm9
    divsd   %xmm9, %xmm6
    addpd   %xmm6, %xmm5
    subpd   %xmm0, %xmm5
    mulsd   %xmm7, %xmm5
    addpd   %xmm2, %xmm5
    movsd   %xmm5, 32(%rdi)
    jmp     .Lviscosity

.Lqs_neg:
    /* qs < 0, check SR >= 0 */
    movsd   .Lzero, %xmm0
    movsd   -176(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Lsr_neg
    /* qs < 0, SR >= 0: use right side */
    movsd   -176(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   -176(%rbp), %xmm3
    movsd   -248(%rbp), %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5
    divsd   %xmm5, %xmm2
    movsd   %xmm2, -264(%rbp)

    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* Mass */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -176(%rbp), %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    subpd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    addpd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi)

    /* x-mom */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rcx), %xmm3
    addpd   %xmm3, %xmm2
    movsd   -248(%rbp), %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   %xmm3, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm0, %xmm6
    subpd   %xmm6, %xmm5
    mulsd   -176(%rbp), %xmm5
    addpd   %xmm2, %xmm5
    movsd   %xmm5, 8(%rdi)

    /* y-mom */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movsd   24(%rcx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    subpd   %xmm6, %xmm5
    mulsd   -176(%rbp), %xmm5
    addpd   %xmm3, %xmm5
    movsd   %xmm5, 16(%rdi)

    /* z-mom */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movsd   32(%rcx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    subpd   %xmm6, %xmm5
    mulsd   -176(%rbp), %xmm5
    addpd   %xmm3, %xmm5
    movsd   %xmm5, 24(%rdi)

    /* Energy */
    movsd   -224(%rbp), %xmm0
    movsd   40(%rcx), %xmm1
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm2
    movsd   8(%rcx), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   -256(%rbp), %xmm6
    movsd   -248(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   40(%rcx), %xmm7
    movsd   8(%rcx), %xmm8
    mulsd   %xmm8, %xmm7
    subpd   %xmm7, %xmm6
    movsd   -176(%rbp), %xmm7
    movsd   -248(%rbp), %xmm8
    movapd  %xmm7, %xmm9
    subsd   %xmm8, %xmm9
    divsd   %xmm9, %xmm6
    addpd   %xmm6, %xmm5
    subpd   %xmm0, %xmm5
    mulsd   %xmm7, %xmm5
    addpd   %xmm2, %xmm5
    movsd   %xmm5, 32(%rdi)
    jmp     .Lviscosity

.Lsr_neg:
    /* SR < 0: right physical flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    movsd   -232(%rbp), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rcx), %xmm3
    addpd   %xmm3, %xmm2
    movsd   %xmm2, 8(%rdi)

    movsd   24(%rcx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%rdi)

    movsd   32(%rcx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%rdi)

    movsd   -224(%rbp), %xmm2
    movsd   40(%rcx), %xmm3
    addpd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)
    jmp     .Lviscosity

.Ldo_hybrid_solver:
    /* Hybrid HLL solver */
    movsd   .Lzero, %xmm0
    movsd   -168(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhybrid_sl_pos
    movsd   -176(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lhybrid_sr_neg

    /* Compute EL and ER */
    movsd   (%rdx), %xmm6
    movsd   8(%rdx), %xmm7
    movsd   24(%rdx), %xmm8
    movsd   32(%rdx), %xmm9
    movsd   40(%rdx), %xmm10
    movsd   48(%rdx), %xmm11

    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -184(%rbp)

    movsd   (%rcx), %xmm6
    movsd   8(%rcx), %xmm7
    movsd   24(%rcx), %xmm8
    movsd   32(%rcx), %xmm9
    movsd   40(%rcx), %xmm10
    movsd   48(%rcx), %xmm11

    movapd  %xmm7, %xmm0
    mulsd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -224(%rbp)

    /* HLL flux = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* Component 0: mass */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   -176(%rbp), %xmm4
    movsd   -168(%rbp), %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7
    subpd   %xmm7, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   (%rcx), %xmm0
    movsd   (%rdx), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    addpd   %xmm0, %xmm6
    movapd  %xmm4, %xmm0
    subpd   %xmm5, %xmm0
    divsd   %xmm0, %xmm6
    movsd   %xmm6, (%rdi)

    /* Component 1: x-mom */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rdx), %xmm3
    addpd   %xmm3, %xmm2
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   40(%rcx), %xmm4
    addpd   %xmm4, %xmm3
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   -176(%rbp), %xmm6
    movsd   -168(%rbp), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm7, %xmm9
    mulsd   %xmm3, %xmm9
    subpd   %xmm9, %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm7, %xmm9
    movapd  %xmm4, %xmm10
    subpd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm10
    addpd   %xmm10, %xmm8
    movapd  %xmm6, %xmm9
    subpd   %xmm7, %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, 8(%rdi)

    /* Component 2: y-mom */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   24(%rdx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movsd   24(%rcx), %xmm2
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%rcx), %xmm0
    movsd   24(%rcx), %xmm1
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   (%rdx), %xmm0
    movsd   24(%rdx), %xmm1
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   -176(%rbp), %xmm7
    movsd   -168(%rbp), %xmm8
    movapd  %xmm7, %xmm9
    mulsd   %xmm3, %xmm9
    movapd  %xmm8, %xmm10
    mulsd   %xmm4, %xmm10
    subpd   %xmm10, %xmm9
    movapd  %xmm7, %xmm10
    mulsd   %xmm8, %xmm10
    movapd  %xmm5, %xmm11
    subpd   %xmm6, %xmm11
    mulsd   %xmm10, %xmm11
    addpd   %xmm11, %xmm9
    movapd  %xmm7, %xmm10
    subpd   %xmm8, %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 16(%rdi)

    /* Component 3: z-mom */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   32(%rdx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movsd   32(%rcx), %xmm2
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%rcx), %xmm0
    movsd   32(%rcx), %xmm1
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   (%rdx), %xmm0
    movsd   32(%rdx), %xmm1
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   -176(%rbp), %xmm7
    movsd   -168(%rbp), %xmm8
    movapd  %xmm7, %xmm9
    mulsd   %xmm3, %xmm9
    movapd  %xmm8, %xmm10
    mulsd   %xmm4, %xmm10
    subpd   %xmm10, %xmm9
    movapd  %xmm7, %xmm10
    mulsd   %xmm8, %xmm10
    movapd  %xmm5, %xmm11
    subpd   %xmm6, %xmm11
    mulsd   %xmm10, %xmm11
    addpd   %xmm11, %xmm9
    movapd  %xmm7, %xmm10
    subpd   %xmm8, %xmm10
    divsd   %xmm10, %xmm9
    movsd   %xmm9, 24(%rdi)

    /* Component 4: energy */
    movsd   -184(%rbp), %xmm0
    movsd   40(%rdx), %xmm1
    addpd   %xmm1, %xmm0
    movsd   8(%rdx), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   -224(%rbp), %xmm1
    movsd   40(%rcx), %xmm3
    addpd   %xmm3, %xmm1
    movsd   8(%rcx), %xmm3
    mulsd   %xmm3, %xmm1
    movsd   -224(%rbp), %xmm4
    movsd   -184(%rbp), %xmm5
    movsd   -176(%rbp), %xmm6
    movsd   -168(%rbp), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   %xmm0, %xmm8
    movapd  %xmm7, %xmm9
    mulsd   %xmm1, %xmm9
    subpd   %xmm9, %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm7, %xmm9
    movapd  %xmm4, %xmm10
    subpd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm10
    addpd   %xmm10, %xmm8
    movapd  %xmm6, %xmm9
    subpd   %xmm7, %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, 32(%rdi)
    jmp     .Lviscosity

.Lhybrid_sl_pos:
    /* Left physical flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rdx), %xmm3
    addpd   %xmm3, %xmm2
    movsd   %xmm2, 8(%rdi)

    movsd   24(%rdx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%rdi)

    movsd   32(%rdx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%rdi)

    movsd   -184(%rbp), %xmm2
    movsd   40(%rdx), %xmm3
    addpd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)
    jmp     .Lviscosity

.Lhybrid_sr_neg:
    /* Right physical flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rcx), %xmm3
    addpd   %xmm3, %xmm2
    movsd   %xmm2, 8(%rdi)

    movsd   24(%rcx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%rdi)

    movsd   32(%rcx), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%rdi)

    movsd   -224(%rbp), %xmm2
    movsd   40(%rcx), %xmm3
    addpd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)
    jmp     .Lviscosity

.Lzero_flux_face:
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%rdi)
    movups  %xmm0, 16(%rdi)
    movsd   %xmm0, 32(%rdi)
    jmp     .Lviscosity

.Lviscosity:
    /* A = cell f-1, B = cell f from q */
    movq    -16(%rbp), %rax
    movq    %rbx, %rcx
    decq    %rcx
    leaq    4(%rcx), %rdx
    imulq   $7, %rdx
    leaq    (%rax,%rdx,8), %rsi   /* cell f-1 */
    movq    %rbx, %rcx
    leaq    4(%rcx), %rdx
    imulq   $7, %rdx
    leaq    (%rax,%rdx,8), %rdi   /* cell f */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   -56(%rbp), %xmm0
    movsd   8(%rsi), %xmm1
    subsd   8(%rdi), %xmm1
    xorps   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -264(%rbp)

    /* Add nu*(consA - consB) to flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdx

    /* Component 0: rho */
    movsd   (%rsi), %xmm0
    subsd   (%rdi), %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)

    /* Component 1: rho*u */
    movsd   8(%rsi), %xmm0
    mulsd   (%rsi), %xmm0
    movsd   8(%rdi), %xmm1
    mulsd   (%rdi), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   8(%rdx), %xmm0
    movsd   %xmm0, 8(%rdx)

    /* Component 2: rho*v */
    movsd   24(%rsi), %xmm0
    mulsd   (%rsi), %xmm0
    movsd   24(%rdi), %xmm1
    mulsd   (%rdi), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   16(%rdx), %xmm0
    movsd   %xmm0, 16(%rdx)

    /* Component 3: rho*w */
    movsd   32(%rsi), %xmm0
    mulsd   (%rsi), %xmm0
    movsd   32(%rdi), %xmm1
    mulsd   (%rdi), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   24(%rdx), %xmm0
    movsd   %xmm0, 24(%rdx)

    /* Component 4: Energy */
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   24(%rsi), %xmm3
    movapd  %xmm3, %xmm4
    mulsd   %xmm3, %xmm4
    addpd   %xmm2, %xmm4
    movsd   32(%rsi), %xmm2
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addpd   %xmm4, %xmm5
    mulsd   .Lhalf, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   48(%rsi), %xmm6
    addpd   %xmm6, %xmm5
    movsd   %xmm5, -272(%rbp)

    movsd   (%rdi), %xmm0
    movsd   8(%rdi), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   24(%rdi), %xmm3
    movapd  %xmm3, %xmm4
    mulsd   %xmm3, %xmm4
    addpd   %xmm2, %xmm4
    movsd   32(%rdi), %xmm2
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addpd   %xmm4, %xmm5
    mulsd   .Lhalf, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   48(%rdi), %xmm6
    addpd   %xmm6, %xmm5
    movsd   %xmm5, -280(%rbp)

    movsd   -272(%rbp), %xmm0
    subsd   -280(%rbp), %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   32(%rdx), %xmm0
    movsd   %xmm0, 32(%rdx)

    incq    %rbx
    jmp     .Lface_loop
.Lface_done:

    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* flatten_one: computes coefficient for cell j in r10 */
flatten_one:
    pushq   %rbx
    pushq   %r12

    movq    %r10, %rax
    addq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm0
    movq    %r10, %rax
    subq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm1
    subpd   %xmm1, %xmm0
    andpd   .Labs_mask, %xmm0
    movsd   %xmm0, -288(%rbp)

    movq    %r10, %rax
    addq    $2, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm0
    movq    %r10, %rax
    subq    $2, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm1
    subpd   %xmm1, %xmm0
    andpd   .Labs_mask, %xmm0
    movsd   .L1e99, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   -288(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -296(%rbp)

    movq    %r10, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    movsd   40(%rsi,%rcx,8), %xmm0
    movsd   32(%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   -288(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -304(%rbp)

    movq    %r10, %rax
    addq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $1, %rcx
    movsd   (%rsi,%rcx,8), %xmm0
    movq    %r10, %rax
    subq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $1, %rcx
    movsd   (%rsi,%rcx,8), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lflatten_one_one

    movsd   .L0_85, %xmm0
    subsd   -296(%rbp), %xmm0
    divsd   .L0_1, %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -312(%rbp)

    movsd   .L0_75, %xmm0
    subsd   -304(%rbp), %xmm0
    divsd   .L0_5, %xmm0
    movsd   .Lone, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -320(%rbp)

    movsd   -312(%rbp), %xmm0
    movsd   -320(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    jmp     .Lflatten_one_done

.Lflatten_one_one:
    movsd   .Lone, %xmm0
.Lflatten_one_done:
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 8
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lhalf:     .double 0.5
.L13_12:    .double 1.0833333333333333
.Lquarter:  .double 0.25
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lfive:     .double 5.0
.Lsix:      .double 6.0
.Lseven:    .double 7.0
.Leleven:   .double 11.0
.Leps:      .double 1e-36
.Labs_mask: .quad 0x7fffffffffffffff
.L0_1:      .double 0.1
.L0_3:      .double 0.3
.L0_6:      .double 0.6
.Ltwo:      .double 2.0
.L1e99:     .double 1e-99
.L0_85:     .double 0.85
.L0_75:     .double 0.75
.L0_5:      .double 0.5

    .section .note.GNU-stack,"",@progbits
