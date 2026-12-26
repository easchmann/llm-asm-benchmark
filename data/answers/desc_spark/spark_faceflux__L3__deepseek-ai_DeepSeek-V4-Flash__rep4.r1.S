    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

/* Register usage:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   r8  = flux
*/

spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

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
    /* We'll store in a temporary array, indexed c+4 */
    movq    -8(%rbp), %r15      /* n */
    leaq    1(%r15), %r14       /* n+1 */

    /* Allocate array for coefficients: n+2 doubles (cells -1..n) */
    movq    %r15, %rax
    addq    $3, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r13          /* coeff array, coeff[c+4] */

    /* Loop over c = -1 to n */
    movq    $-1, %rbx
.Lflatten_c_loop:
    cmpq    %r15, %rbx
    jg      .Lflatten_done

    /* Compute coefficient for cell c as min of values for j=c-1,c,c+1 */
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

    /* Store coefficient */
    movq    %rbx, %rax
    addq    $4, %rax
    movsd   %xmm7, (%r13,%rax,8)

    incq    %rbx
    jmp     .Lflatten_c_loop
.Lflatten_done:

    /* Step 2: Reconstruction - compute left/right face states for each cell */
    /* Allocate arrays: L[7*(n+2)] and R[7*(n+2)] */
    movq    %r15, %rax
    addq    $2, %rax            /* n+2 cells */
    imulq   $7, %rax
    shlq    $3, %rax            /* bytes */
    subq    %rax, %rsp
    movq    %rsp, %r12          /* L array */
    subq    %rax, %rsp
    movq    %rsp, %rbx          /* R array */
    movq    %rbx, %r14          /* save R base */

    /* Loop over cells c = -1..n */
    movq    $-1, %r10
.Lrecon_c_loop:
    cmpq    %r15, %r10
    jg      .Lrecon_done

    /* Load coefficient for this cell */
    movq    %r10, %rax
    addq    $4, %rax
    movsd   (%r13,%rax,8), %xmm8   /* coeff */

    /* Loop over 7 variables */
    xorl    %r11d, %r11d
.Lrecon_v_loop:
    cmpl    $7, %r11d
    jge     .Lrecon_v_done

    /* Load s0..s4 from cells c-2..c+2 */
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

    /* Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addpd   %xmm1, %xmm6
    subpd   %xmm6, %xmm5
    addpd   %xmm2, %xmm5
    movapd  %xmm5, %xmm7
    mulpd   %xmm5, %xmm7
    mulsd   .L13_12, %xmm7
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lfour, %xmm6
    subpd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lthree, %xmm6
    addpd   %xmm6, %xmm5
    movapd  %xmm5, %xmm6
    mulpd   %xmm5, %xmm6
    mulsd   .Lquarter, %xmm6
    addpd   %xmm6, %xmm7        /* b1 in xmm7 */
    movsd   %xmm7, -80(%rbp)

    /* Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd  %xmm1, %xmm5
    movapd  %xmm2, %xmm6
    addpd   %xmm2, %xmm6
    subpd   %xmm6, %xmm5
    addpd   %xmm3, %xmm5
    movapd  %xmm5, %xmm6
    mulpd   %xmm5, %xmm6
    mulsd   .L13_12, %xmm6
    movapd  %xmm1, %xmm5
    subpd   %xmm3, %xmm5
    movapd  %xmm5, %xmm7
    mulpd   %xmm5, %xmm7
    mulsd   .Lquarter, %xmm7
    addpd   %xmm6, %xmm7        /* b2 */
    movsd   %xmm7, -88(%rbp)

    /* Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movapd  %xmm2, %xmm5
    movapd  %xmm3, %xmm6
    addpd   %xmm3, %xmm6
    subpd   %xmm6, %xmm5
    addpd   %xmm4, %xmm5
    movapd  %xmm5, %xmm6
    mulpd   %xmm5, %xmm6
    mulsd   .L13_12, %xmm6
    movapd  %xmm2, %xmm5
    mulsd   .Lthree, %xmm5
    movapd  %xmm3, %xmm7
    mulsd   .Lfour, %xmm7
    subpd   %xmm7, %xmm5
    addpd   %xmm4, %xmm5
    movapd  %xmm5, %xmm7
    mulpd   %xmm5, %xmm7
    mulsd   .Lquarter, %xmm7
    addpd   %xmm6, %xmm7        /* b3 */
    movsd   %xmm7, -96(%rbp)

    /* tau = |b1 - b3| */
    movsd   -80(%rbp), %xmm5
    subsd   -96(%rbp), %xmm5
    andpd   .Labs_mask, %xmm5
    movsd   %xmm5, -104(%rbp)   /* tau */

    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   -80(%rbp), %xmm5
    addsd   .Leps, %xmm5
    movsd   -104(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone, %xmm6
    movsd   %xmm6, -112(%rbp)

    /* c2 */
    movsd   -88(%rbp), %xmm5
    addsd   .Leps, %xmm5
    movsd   -104(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone, %xmm6
    movsd   %xmm6, -120(%rbp)

    /* c3 */
    movsd   -96(%rbp), %xmm5
    addsd   .Leps, %xmm5
    movsd   -104(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone, %xmm6
    movsd   %xmm6, -128(%rbp)

    /* Compute right face value */
    /* term1 = (2s0-7s1+11s2)/6 * 0.1*c1 */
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

    /* term2 = (-s1+5s2+2s3)/6 * 0.6*c2 */
    movapd  %xmm1, %xmm5
    xorps   %xmm6, %xmm6
    subsd   %xmm5, %xmm6        /* -s1 */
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

    /* term3 = (2s2+5s3-s4)/6 * 0.3*c3 */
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
    addsd   %xmm5, %xmm6        /* sum of weighted terms */

    /* Divide by sum of weights = 0.1*c1+0.6*c2+0.3*c3 */
    movsd   -112(%rbp), %xmm5
    mulsd   .L0_1, %xmm5
    movsd   -120(%rbp), %xmm7
    mulsd   .L0_6, %xmm7
    addpd   %xmm7, %xmm5
    movsd   -128(%rbp), %xmm7
    mulsd   .L0_3, %xmm7
    addpd   %xmm7, %xmm5
    divsd   %xmm5, %xmm6        /* right_raw */

    /* Mix with s2: right = coeff*right_raw + (1-coeff)*s2 */
    mulsd   %xmm8, %xmm6
    movsd   .Lone, %xmm5
    subsd   %xmm8, %xmm5
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm6        /* right */
    movsd   %xmm6, -144(%rbp)

    /* Compute left face value */
    /* term1 = (-s0+5s1+2s2)/6 * 0.3*c1 */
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

    /* term2 = (2s1+5s2-s3)/6 * 0.6*c2 */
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

    /* term3 = (11s2-7s3+2s4)/6 * 0.1*c3 */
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
    addsd   %xmm5, %xmm6        /* sum */

    /* Divide by weights sum (reuse xmm5) */
    movsd   -112(%rbp), %xmm5
    mulsd   .L0_1, %xmm5
    movsd   -120(%rbp), %xmm7
    mulsd   .L0_6, %xmm7
    addpd   %xmm7, %xmm5
    movsd   -128(%rbp), %xmm7
    mulsd   .L0_3, %xmm7
    addpd   %xmm7, %xmm5
    divsd   %xmm5, %xmm6        /* left_raw */

    /* Mix with s2: left = coeff*left_raw + (1-coeff)*s2 */
    mulsd   %xmm8, %xmm6
    movsd   .Lone, %xmm5
    subsd   %xmm8, %xmm5
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm6        /* left */
    movsd   %xmm6, -160(%rbp)

    /* Check monotonic condition */
    movsd   -144(%rbp), %xmm0   /* right */
    movsd   -160(%rbp), %xmm1   /* left */
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2        /* right - s2? Actually need s2 in xmm2? */
    /* We need s2 which was possibly modified. Save s2 before mixing */
    /* We'll reload s2 from memory */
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
    /* If not >0, set both to s2 */
    movsd   %xmm3, %xmm0
    movsd   %xmm3, %xmm1
.Lmonotonic_ok:

    /* Store left and right states */
    /* Left state in L[cell][var] */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax
    addq    %r11, %rax
    leaq    (%r12,%rax,8), %rcx
    movsd   %xmm1, (%rcx)

    /* Right state in R[cell][var] */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax
    addq    %r11, %rax
    leaq    (%r14,%rax,8), %rcx
    movsd   %xmm0, (%rcx)

    /* Density floor and pressure floor applied after all vars */
    incl    %r11d
    jmp     .Lrecon_v_loop
.Lrecon_v_done:

    /* Apply density floor (index 0) and pressure floor (index 4) */
    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax

    /* Left density */
    leaq    (%r12,%rax,8), %rcx
    movsd   -40(%rbp), %xmm0
    maxsd   (%rcx), %xmm0
    movsd   %xmm0, (%rcx)
    /* Left pressure */
    movsd   -48(%rbp), %xmm0
    maxsd   32(%rcx), %xmm0
    movsd   %xmm0, 32(%rcx)

    /* Right density */
    leaq    (%r14,%rax,8), %rcx
    movsd   -40(%rbp), %xmm0
    maxsd   (%rcx), %xmm0
    movsd   %xmm0, (%rcx)
    /* Right pressure */
    movsd   -48(%rbp), %xmm0
    maxsd   32(%rcx), %xmm0
    movsd   %xmm0, 32(%rcx)

    incq    %r10
    jmp     .Lrecon_c_loop
.Lrecon_done:

    /* Step 3 & 4: Riemann solver and viscosity */
    /* Face f = 0..n, left state = R[cell f-1], right state = L[cell f] */
    movq    $0, %rbx
.Lface_loop:
    cmpq    %r15, %rbx
    jg      .Lface_done

    /* Get pointers */
    /* Left: R[cell f-1] = R[(f-1+1)*7] = R[f*7] */
    movq    %rbx, %rax
    imulq   $7, %rax
    leaq    (%r14,%rax,8), %rsi_l   /* left pointer */

    /* Right: L[cell f] = L[(f+1)*7] */
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   $7, %rax
    leaq    (%r12,%rax,8), %rsi_r   /* right pointer */

    /* Check tiny condition: densities and pressures above 0 but below tiny -> zero flux */
    movsd   (%rsi_l), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face
    movsd   32(%rsi_l), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face

    movsd   (%rsi_r), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face
    movsd   32(%rsi_r), %xmm0
    comisd  .Lzero, %xmm0
    jbe     .Lzero_flux_face
    comisd  -32(%rbp), %xmm0
    jb      .Lzero_flux_face

    /* Compute sound speeds */
    movsd   (%rsi_l), %xmm6         /* rhoL */
    movsd   8(%rsi_l), %xmm7        /* uL */
    movsd   32(%rsi_l), %xmm8       /* pL */
    movsd   40(%rsi_l), %xmm9       /* gammaL */

    movapd  %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0
    sqrtsd  %xmm0, %xmm13           /* cL */

    movsd   (%rsi_r), %xmm6         /* rhoR */
    movsd   8(%rsi_r), %xmm7        /* uR */
    movsd   32(%rsi_r), %xmm8       /* pR */
    movsd   40(%rsi_r), %xmm9       /* gammaR */

    movapd  %xmm9, %xmm0
    mulsd   %xmm8, %xmm0
    divsd   %xmm6, %xmm0
    sqrtsd  %xmm0, %xmm14           /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   8(%rsi_l), %xmm0
    subsd   %xmm13, %xmm0
    movsd   8(%rsi_r), %xmm1
    subsd   %xmm14, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -168(%rbp)       /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   8(%rsi_l), %xmm0
    addsd   %xmm13, %xmm0
    movsd   8(%rsi_r), %xmm1
    addsd   %xmm14, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)       /* SR */

    /* Check hybrid conditions */
    movl    -28(%rbp), %eax
    testl   %eax, %eax
    je      .Lnon_hybrid
    /* hybrid != 0, check shock flags */
    movq    -24(%rbp), %rax
    movq    %rbx, %rcx
    decq    %rcx                   /* f-1 */
    movq    (%rax,%rcx,8), %rdx
    movq    %rbx, %rcx
    movq    (%rax,%rcx,8), %rcx
    orq     %rcx, %rdx
    testq   %rdx, %rdx
    jne     .Ldo_hybrid_solver
.Lnon_hybrid:

    /* Non-hybrid HLLC solver */
    /* Compute conserved vectors and physical fluxes */
    /* Left */
    movsd   (%rsi_l), %xmm6         /* rhoL */
    movsd   8(%rsi_l), %xmm7        /* uL */
    movsd   24(%rsi_l), %xmm8       /* vL */
    movsd   32(%rsi_l), %xmm9       /* wL */
    movsd   40(%rsi_l), %xmm10      /* pL */
    movsd   48(%rsi_l), %xmm11      /* eintL */

    /* EL = 0.5*rho*(u^2+v^2+w^2) + eint */
    movapd  %xmm7, %xmm0
    mulpd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulpd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulpd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -184(%rbp)       /* EL */

    /* Left conserved: [rho, rho*u, rho*v, rho*w, E] */
    /* Left physical flux: [rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u] */
    movsd   %xmm6, -192(%rbp)       /* rhoL */
    movapd  %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -200(%rbp)       /* rho*u */
    movapd  %xmm6, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, -208(%rbp)       /* rho*v */
    movapd  %xmm6, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, -216(%rbp)       /* rho*w */

    /* Right */
    movsd   (%rsi_r), %xmm6         /* rhoR */
    movsd   8(%rsi_r), %xmm7        /* uR */
    movsd   24(%rsi_r), %xmm8       /* vR */
    movsd   32(%rsi_r), %xmm9       /* wR */
    movsd   40(%rsi_r), %xmm10      /* pR */
    movsd   48(%rsi_r), %xmm11      /* eintR */

    movapd  %xmm7, %xmm0
    mulpd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulpd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulpd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -224(%rbp)       /* ER */

    movsd   %xmm6, -232(%rbp)       /* rhoR */
    movapd  %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, -240(%rbp)       /* rhoR*uR */
    /* ... etc. */

    /* Compute contact speed qs */
    movsd   -232(%rbp), %xmm0       /* rhoR */
    movsd   8(%rsi_r), %xmm1        /* uR */
    movsd   -176(%rbp), %xmm2       /* SR */
    movapd  %xmm2, %xmm3
    subsd   %xmm1, %xmm3            /* SR-uR */
    mulsd   %xmm0, %xmm3            /* rhoR*(SR-uR) */
    mulsd   %xmm1, %xmm3            /* *uR? No, actually rhoR*uR*(SR-uR) */
    /* More careful computation */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movsd   -176(%rbp), %xmm2
    movapd  %xmm2, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3            /* rhoR*uR*(SR-uR) */

    movsd   -192(%rbp), %xmm0       /* rhoL */
    movsd   8(%rsi_l), %xmm1        /* uL */
    movsd   -168(%rbp), %xmm2       /* SL */
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4            /* SL-uL */
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4            /* rhoL*uL*(SL-uL) */
    subsd   %xmm4, %xmm3            /* rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) */

    movsd   40(%rsi_l), %xmm4       /* pL */
    movsd   40(%rsi_r), %xmm5       /* pR */
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6            /* pL - pR */
    addsd   %xmm6, %xmm3            /* numerator */

    /* Denominator: rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movsd   -176(%rbp), %xmm2
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4            /* rhoR*(SR-uR) */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rsi_l), %xmm1
    movsd   -168(%rbp), %xmm2
    movapd  %xmm2, %xmm5
    subsd   %xmm1, %xmm5
    mulsd   %xmm0, %xmm5            /* rhoL*(SL-uL) */
    subsd   %xmm5, %xmm4            /* denom */
    divsd   %xmm4, %xmm3            /* qs */
    movsd   %xmm3, -248(%rbp)       /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rsi_l), %xmm1
    movsd   -168(%rbp), %xmm2
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4            /* SL-uL */
    mulsd   %xmm0, %xmm4            /* rhoL*(SL-uL) */
    movsd   -248(%rbp), %xmm5
    subsd   %xmm1, %xmm5            /* qs-uL */
    mulsd   %xmm4, %xmm5            /* rhoL*(SL-uL)*(qs-uL) */
    movsd   40(%rsi_l), %xmm6
    addsd   %xmm6, %xmm5            /* +pL */
    movsd   %xmm5, -256(%rbp)       /* ps */

    /* Choose branch */
    movsd   .Lzero, %xmm0
    movsd   -248(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lqs_neg
    /* qs >= 0: use left side */
    /* Compute r = (SL-uL)/(SL-qs) */
    movsd   -168(%rbp), %xmm0
    movsd   8(%rsi_l), %xmm1
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2            /* SL-uL */
    movsd   -168(%rbp), %xmm3
    movsd   -248(%rbp), %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5            /* SL-qs */
    divsd   %xmm5, %xmm2            /* r */
    movsd   %xmm2, -264(%rbp)

    /* Star state: [rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs-p*u)/(S-qs)] */
    /* Compute fluxes using left side */
    /* We'll just compute the five flux components */
    /* For brevity, we'll write to flux array directly */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi     /* flux + 5*f */

    /* Component 0: mass flux = rhoL*uL + SL*(rhoL*r - rhoL) */
    movsd   -192(%rbp), %xmm0       /* rhoL */
    movsd   8(%rsi_l), %xmm1        /* uL */
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2            /* rhoL*uL */
    movsd   -168(%rbp), %xmm3       /* SL */
    movsd   -264(%rbp), %xmm4       /* r */
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5            /* rhoL*r */
    subpd   %xmm0, %xmm5            /* rhoL*r - rhoL */
    mulsd   %xmm3, %xmm5            /* SL*(...) */
    addpd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi)

    /* Component 1: x-momentum = rhoL*uL^2+pL + SL*(rhoL*r*qs - rhoL*uL) */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rsi_l), %xmm1
    movapd  %xmm1, %xmm2
    mulpd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2            /* rhoL*uL^2 */
    movsd   40(%rsi_l), %xmm3
    addpd   %xmm3, %xmm2            /* +pL */
    movsd   -248(%rbp), %xmm3       /* qs */
    movsd   -264(%rbp), %xmm4       /* r */
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5            /* rhoL*r */
    mulsd   %xmm3, %xmm5            /* rhoL*r*qs */
    movapd  %xmm1, %xmm6
    mulsd   %xmm0, %xmm6            /* rhoL*uL */
    subpd   %xmm6, %xmm5            /* rhoL*r*qs - rhoL*uL */
    mulsd   -168(%rbp), %xmm5       /* SL*(...) */
    addpd   %xmm2, %xmm5
    movsd   %xmm5, 8(%rdi)

    /* Component 2: y-momentum = rhoL*uL*vL + SL*(rhoL*vL*r - rhoL*vL) */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rsi_l), %xmm1
    movsd   24(%rsi_l), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3            /* rhoL*vL */
    mulsd   %xmm1, %xmm3            /* rhoL*uL*vL */
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5            /* rhoL*r */
    mulsd   %xmm2, %xmm5            /* rhoL*vL*r */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6            /* rhoL*vL */
    subpd   %xmm6, %xmm5
    mulsd   -168(%rbp), %xmm5
    addpd   %xmm3, %xmm5
    movsd   %xmm5, 16(%rdi)

    /* Component 3: z-momentum similarly */
    movsd   -192(%rbp), %xmm0
    movsd   8(%rsi_l), %xmm1
    movsd   32(%rsi_l), %xmm2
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

    /* Component 4: energy = (EL+pL)*uL + SL*(EL*r + (ps*qs-pL*uL)/(SL-qs) - EL) */
    movsd   -184(%rbp), %xmm0       /* EL */
    movsd   40(%rsi_l), %xmm1       /* pL */
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm2            /* EL+pL */
    movsd   8(%rsi_l), %xmm3        /* uL */
    mulsd   %xmm3, %xmm2            /* (EL+pL)*uL */
    movsd   -264(%rbp), %xmm4       /* r */
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5            /* EL*r */
    movsd   -256(%rbp), %xmm6       /* ps */
    movsd   -248(%rbp), %xmm7       /* qs */
    mulsd   %xmm7, %xmm6            /* ps*qs */
    movsd   40(%rsi_l), %xmm7
    movsd   8(%rsi_l), %xmm8
    mulsd   %xmm8, %xmm7            /* pL*uL */
    subpd   %xmm7, %xmm6            /* ps*qs - pL*uL */
    movsd   -168(%rbp), %xmm7       /* SL */
    movsd   -248(%rbp), %xmm8       /* qs */
    movapd  %xmm7, %xmm9
    subsd   %xmm8, %xmm9            /* SL-qs */
    divsd   %xmm9, %xmm6            /* (ps*qs-pL*uL)/(SL-qs) */
    addpd   %xmm6, %xmm5            /* EL*r + ... */
    subpd   %xmm0, %xmm5            /* - EL */
    mulsd   %xmm7, %xmm5            /* SL*(...) */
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
    /* Similar computation for right side */
    /* r = (SR-uR)/(SR-qs) */
    movsd   -176(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2            /* SR-uR */
    movsd   -176(%rbp), %xmm3
    movsd   -248(%rbp), %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5            /* SR-qs */
    divsd   %xmm5, %xmm2            /* r */
    movsd   %xmm2, -264(%rbp)

    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* Component 0: mass = rhoR*uR + SR*(rhoR*r - rhoR) */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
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

    /* Component 1: x-mom = rhoR*uR^2+pR + SR*(rhoR*r*qs - rhoR*uR) */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm1, %xmm2
    mulpd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rsi_r), %xmm3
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

    /* Component 2: y-mom */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movsd   24(%rsi_r), %xmm2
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

    /* Component 3: z-mom */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movsd   32(%rsi_r), %xmm2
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

    /* Component 4: energy */
    movsd   -224(%rbp), %xmm0       /* ER */
    movsd   40(%rsi_r), %xmm1       /* pR */
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm2
    movsd   8(%rsi_r), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -264(%rbp), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   -256(%rbp), %xmm6
    movsd   -248(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   40(%rsi_r), %xmm7
    movsd   8(%rsi_r), %xmm8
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
    /* SR < 0: use right physical flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* rhoR*uR */
    movsd   -232(%rbp), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    /* rhoR*uR*uR + pR */
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rsi_r), %xmm3
    addpd   %xmm3, %xmm2
    movsd   %xmm2, 8(%rdi)

    /* rhoR*uR*vR */
    movsd   24(%rsi_r), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%rdi)

    /* rhoR*uR*wR */
    movsd   32(%rsi_r), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%rdi)

    /* (ER+pR)*uR */
    movsd   -224(%rbp), %xmm2
    movsd   40(%rsi_r), %xmm3
    addpd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)
    jmp     .Lviscosity

.Ldo_hybrid_solver:
    /* Hybrid HLL solver */
    /* If SL > 0: left flux */
    movsd   .Lzero, %xmm0
    movsd   -168(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhybrid_sl_pos
    /* If SR < 0: right flux */
    movsd   -176(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lhybrid_sr_neg
    /* Otherwise HLL */
    /* Compute left and right conserved and physical fluxes */
    /* Left */
    movsd   (%rsi_l), %xmm6         /* rhoL */
    movsd   8(%rsi_l), %xmm7        /* uL */
    movsd   24(%rsi_l), %xmm8       /* vL */
    movsd   32(%rsi_l), %xmm9       /* wL */
    movsd   40(%rsi_l), %xmm10      /* pL */
    movsd   48(%rsi_l), %xmm11      /* eintL */
    /* EL */
    movapd  %xmm7, %xmm0
    mulpd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulpd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulpd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -184(%rbp)       /* EL */

    /* Right */
    movsd   (%rsi_r), %xmm6         /* rhoR */
    movsd   8(%rsi_r), %xmm7        /* uR */
    movsd   24(%rsi_r), %xmm8       /* vR */
    movsd   32(%rsi_r), %xmm9       /* wR */
    movsd   40(%rsi_r), %xmm10      /* pR */
    movsd   48(%rsi_r), %xmm11      /* eintR */
    movapd  %xmm7, %xmm0
    mulpd   %xmm7, %xmm0
    movapd  %xmm8, %xmm1
    mulpd   %xmm8, %xmm1
    addpd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulpd   %xmm9, %xmm1
    addpd   %xmm1, %xmm0
    mulsd   .Lhalf, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, -224(%rbp)       /* ER */

    /* HLL flux: (SR*FL - SL*FR + SL*SR*(UR-UL))/(SR-SL) */
    /* Compute FL and FR components */
    /* We'll compute component by component */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* Component 0: mass */
    movsd   (%rsi_l), %xmm0
    movsd   8(%rsi_l), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2            /* rhoL*uL = FL0 */
    movsd   (%rsi_r), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3            /* rhoR*uR = FR0 */
    movsd   -176(%rbp), %xmm4       /* SR */
    movsd   -168(%rbp), %xmm5       /* SL */
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6            /* SR*FL0 */
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7            /* SL*FR0 */
    subpd   %xmm7, %xmm6            /* SR*FL0 - SL*FR0 */
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7            /* SL*SR */
    movsd   (%rsi_r), %xmm0
    movsd   (%rsi_l), %xmm1
    subpd   %xmm1, %xmm0            /* rhoR - rhoL */
    mulsd   %xmm7, %xmm0            /* SL*SR*(rhoR-rhoL) */
    addpd   %xmm0, %xmm6            /* numerator */
    movapd  %xmm4, %xmm0
    subpd   %xmm5, %xmm0            /* SR-SL */
    divsd   %xmm0, %xmm6            /* result */
    movsd   %xmm6, (%rdi)

    /* Component 1: x-momentum */
    /* FL1 = rhoL*uL*uL + pL */
    movsd   (%rsi_l), %xmm0
    movsd   8(%rsi_l), %xmm1
    movapd  %xmm1, %xmm2
    mulpd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rsi_l), %xmm3
    addpd   %xmm3, %xmm2            /* FL1 */
    /* FR1 = rhoR*uR*uR + pR */
    movsd   (%rsi_r), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm1, %xmm3
    mulpd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   40(%rsi_r), %xmm4
    addpd   %xmm4, %xmm3            /* FR1 */
    /* UR1 = rhoR*uR, UL1 = rhoL*uL */
    movsd   (%rsi_r), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4            /* UR1 */
    movsd   (%rsi_l), %xmm0
    movsd   8(%rsi_l), %xmm1
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5            /* UL1 */
    movsd   -176(%rbp), %xmm6       /* SR */
    movsd   -168(%rbp), %xmm7       /* SL */
    movapd  %xmm6, %xmm8
    mulsd   %xmm2, %xmm8            /* SR*FL1 */
    movapd  %xmm7, %xmm9
    mulsd   %xmm3, %xmm9            /* SL*FR1 */
    subpd   %xmm9, %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm7, %xmm9            /* SL*SR */
    movapd  %xmm4, %xmm10
    subpd   %xmm5, %xmm10           /* UR1-UL1 */
    mulsd   %xmm9, %xmm10
    addpd   %xmm10, %xmm8
    movapd  %xmm6, %xmm9
    subpd   %xmm7, %xmm9
    divsd   %xmm9, %xmm8
    movsd   %xmm8, 8(%rdi)

    /* Component 2: y-momentum */
    /* FL2 = rhoL*uL*vL */
    movsd   (%rsi_l), %xmm0
    movsd   8(%rsi_l), %xmm1
    movsd   24(%rsi_l), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3            /* FL2 */
    /* FR2 = rhoR*uR*vR */
    movsd   (%rsi_r), %xmm0
    movsd   8(%rsi_r), %xmm1
    movsd   24(%rsi_r), %xmm2
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4            /* FR2 */
    /* UR2 = rhoR*vR, UL2 = rhoL*vL */
    movsd   (%rsi_r), %xmm0
    movsd   24(%rsi_r), %xmm1
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5            /* UR2 */
    movsd   (%rsi_l), %xmm0
    movsd   24(%rsi_l), %xmm1
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6            /* UL2 */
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

    /* Component 3: z-momentum */
    movsd   (%rsi_l), %xmm0
    movsd   8(%rsi_l), %xmm1
    movsd   32(%rsi_l), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rsi_r), %xmm0
    movsd   8(%rsi_r), %xmm1
    movsd   32(%rsi_r), %xmm2
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%rsi_r), %xmm0
    movsd   32(%rsi_r), %xmm1
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   (%rsi_l), %xmm0
    movsd   32(%rsi_l), %xmm1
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
    /* FL4 = (EL+pL)*uL */
    movsd   -184(%rbp), %xmm0
    movsd   40(%rsi_l), %xmm1
    addpd   %xmm1, %xmm0
    movsd   8(%rsi_l), %xmm2
    mulsd   %xmm2, %xmm0            /* FL4 */
    /* FR4 = (ER+pR)*uR */
    movsd   -224(%rbp), %xmm1
    movsd   40(%rsi_r), %xmm3
    addpd   %xmm3, %xmm1
    movsd   8(%rsi_r), %xmm3
    mulsd   %xmm3, %xmm1            /* FR4 */
    /* UR4 = ER, UL4 = EL */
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
    /* Use left physical flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* rhoL*uL */
    movsd   (%rsi_l), %xmm0
    movsd   8(%rsi_l), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    /* rhoL*uL*uL + pL */
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rsi_l), %xmm3
    addpd   %xmm3, %xmm2
    movsd   %xmm2, 8(%rdi)

    /* rhoL*uL*vL */
    movsd   24(%rsi_l), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%rdi)

    /* rhoL*uL*wL */
    movsd   32(%rsi_l), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%rdi)

    /* (EL+pL)*uL */
    movsd   -184(%rbp), %xmm2
    movsd   40(%rsi_l), %xmm3
    addpd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdi)
    jmp     .Lviscosity

.Lhybrid_sr_neg:
    /* Use right physical flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* rhoR*uR */
    movsd   (%rsi_r), %xmm0
    movsd   8(%rsi_r), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)

    /* rhoR*uR*uR + pR */
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   40(%rsi_r), %xmm3
    addpd   %xmm3, %xmm2
    movsd   %xmm2, 8(%rdi)

    /* rhoR*uR*vR */
    movsd   24(%rsi_r), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%rdi)

    /* rhoR*uR*wR */
    movsd   32(%rsi_r), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%rdi)

    /* (ER+pR)*uR */
    movsd   -224(%rbp), %xmm2
    movsd   40(%rsi_r), %xmm3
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
    /* Step 4: Viscosity */
    /* A = cell f-1, B = cell f from q */
    movq    -16(%rbp), %rax
    movq    %rbx, %rcx
    decq    %rcx
    leaq    4(%rcx), %rdx
    imulq   $7, %rdx
    leaq    (%rax,%rdx,8), %rsiA   /* cell f-1 */
    movq    %rbx, %rcx
    leaq    4(%rcx), %rdx
    imulq   $7, %rdx
    leaq    (%rax,%rdx,8), %rsiB   /* cell f */

    /* nu = cvisc * max(uA - uB, 0) */
    movsd   -56(%rbp), %xmm0       /* cvisc */
    movsd   8(%rsiA), %xmm1
    subsd   8(%rsiB), %xmm1
    xorps   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -264(%rbp)      /* nu */

    /* Compute and add nu*(consA - consB) to flux */
    movq    -64(%rbp), %rax
    leaq    (%rax,%rbx,8), %rdi

    /* Component 0: rho */
    movsd   (%rsiA), %xmm0
    subsd   (%rsiB), %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   (%rdi), %xmm0
    movsd   %xmm0, (%rdi)

    /* Component 1: rho*u */
    movsd   8(%rsiA), %xmm0
    mulsd   (%rsiA), %xmm0
    movsd   8(%rsiB), %xmm1
    mulsd   (%rsiB), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   8(%rdi), %xmm0
    movsd   %xmm0, 8(%rdi)

    /* Component 2: rho*v */
    movsd   24(%rsiA), %xmm0
    mulsd   (%rsiA), %xmm0
    movsd   24(%rsiB), %xmm1
    mulsd   (%rsiB), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   16(%rdi), %xmm0
    movsd   %xmm0, 16(%rdi)

    /* Component 3: rho*w */
    movsd   32(%rsiA), %xmm0
    mulsd   (%rsiA), %xmm0
    movsd   32(%rsiB), %xmm1
    mulsd   (%rsiB), %xmm1
    subpd   %xmm1, %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   24(%rdi), %xmm0
    movsd   %xmm0, 24(%rdi)

    /* Component 4: Energy */
    /* EA = 0.5*rhoA*(uA^2+vA^2+wA^2) + eintA */
    movsd   (%rsiA), %xmm0
    movsd   8(%rsiA), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2           /* uA^2 */
    movsd   24(%rsiA), %xmm3
    movapd  %xmm3, %xmm4
    mulsd   %xmm3, %xmm4           /* vA^2 */
    addpd   %xmm2, %xmm4
    movsd   32(%rsiA), %xmm2
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5           /* wA^2 */
    addpd   %xmm4, %xmm5
    mulsd   .Lhalf, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   48(%rsiA), %xmm6
    addpd   %xmm6, %xmm5           /* EA */
    movsd   %xmm5, -272(%rbp)

    /* EB */
    movsd   (%rsiB), %xmm0
    movsd   8(%rsiB), %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   24(%rsiB), %xmm3
    movapd  %xmm3, %xmm4
    mulsd   %xmm3, %xmm4
    addpd   %xmm2, %xmm4
    movsd   32(%rsiB), %xmm2
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addpd   %xmm4, %xmm5
    mulsd   .Lhalf, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   48(%rsiB), %xmm6
    addpd   %xmm6, %xmm5           /* EB */
    movsd   %xmm5, -280(%rbp)

    movsd   -272(%rbp), %xmm0
    subsd   -280(%rbp), %xmm0
    mulsd   -264(%rbp), %xmm0
    addsd   32(%rdi), %xmm0
    movsd   %xmm0, 32(%rdi)

    incq    %rbx
    jmp     .Lface_loop
.Lface_done:

    /* Restore stack and return */
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* Helper: flatten_one computes coefficient for cell j in r10 */
/* Uses global q in rsi, n in r15 */
flatten_one:
    pushq   %rbx
    pushq   %r12

    /* Compute d = |p(j+1) - p(j-1)| */
    movq    %r10, %rax
    addq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx               /* pressure index 4 */
    movsd   (%rsi,%rcx,8), %xmm0   /* p(j+1) */
    movq    %r10, %rax
    subq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm1   /* p(j-1) */
    subpd   %xmm1, %xmm0
    andpd   .Labs_mask, %xmm0      /* |. | */
    movsd   %xmm0, -288(%rbp)      /* d */

    /* Compute numerator for beta: same d */
    /* beta = d / max(|p(j+2)-p(j-2)|, 1e-99) */
    movq    %r10, %rax
    addq    $2, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm0   /* p(j+2) */
    movq    %r10, %rax
    subq    $2, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $4, %rcx
    movsd   (%rsi,%rcx,8), %xmm1   /* p(j-2) */
    subpd   %xmm1, %xmm0
    andpd   .Labs_mask, %xmm0      /* |.| */
    movsd   .L1e99, %xmm1
    maxsd   %xmm1, %xmm0           /* max with 1e-99 */
    movsd   -288(%rbp), %xmm1
    divsd   %xmm0, %xmm1           /* beta */
    movsd   %xmm1, -296(%rbp)

    /* z = d / (gamma * p(j)) */
    movq    %r10, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    movsd   40(%rsi,%rcx,8), %xmm0 /* gamma */
    movsd   32(%rsi,%rcx,8), %xmm1 /* p(j) */
    mulsd   %xmm0, %xmm1           /* gamma*p */
    movsd   -288(%rbp), %xmm0
    divsd   %xmm1, %xmm0           /* z */
    movsd   %xmm0, -304(%rbp)

    /* Check u(j+1) < u(j-1) */
    movq    %r10, %rax
    addq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $1, %rcx
    movsd   (%rsi,%rcx,8), %xmm0   /* u(j+1) */
    movq    %r10, %rax
    subq    $1, %rax
    leaq    4(%rax), %rcx
    imulq   $7, %rcx
    addq    $1, %rcx
    movsd   (%rsi,%rcx,8), %xmm1   /* u(j-1) */
    comisd  %xmm1, %xmm0
    jae     .Lflatten_one_one

    /* Compute (0.85-beta)/(0.85-0.75) = (0.85-beta)/0.1 */
    movsd   .L0_85, %xmm0
    subsd   -296(%rbp), %xmm0
    divsd   .L0_1, %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone, %xmm1
    minsd   %xmm1, %xmm0           /* clamped to 0..1 */
    movsd   %xmm0, -312(%rbp)

    /* (0.75-z)/(0.75-0.25) = (0.75-z)/0.5 */
    movsd   .L0_75, %xmm0
    subsd   -304(%rbp), %xmm0
    divsd   .L0_5, %xmm0
    movsd   .Lone, %xmm1
    minsd   %xmm1, %xmm0           /* capped at 1 */
    movsd   %xmm0, -320(%rbp)

    /* Take larger of the two */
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

    .size   spark_faceflux, .-spark_faceflux
    .section .note.GNU-stack,"",@progbits
