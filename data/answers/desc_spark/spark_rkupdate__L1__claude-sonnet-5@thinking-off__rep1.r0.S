/* spark_rkupdate - RK update of conservative state from flux divergence
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * SysV AMD64 ABI:
 *   Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
 *   FP args:      xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
 *                 xmm5=smalldens, xmm6=smalle
 *
 * s0 layout per cell (6 doubles): rho0, vx0, vy0, vz0, E0, e0
 * s  layout per cell (6 doubles): rho,  vx,  vy,  vz,  E,  e
 * flux layout per face (5 doubles): mass, px, py, pz, energy
 *
 * Per cell, for k=0..4:
 *   W[k] = c1*U0[k] + c2*Us[k] + c3*(-(dt/dx))*(flux[i+1][k]-flux[i][k])
 * where U0[0]=rho0, U0[1..3]=rho0*v0[1..3], U0[4]=rho0*E0 (and similarly Us).
 *
 * All per-component work done with plain scalar SSE2 instructions in a
 * simple loop over k=0..4, using a small set of fixed registers that hold
 * the invariant scalar constants across the whole outer loop.
 */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* align stack (5 pushes + this = even 8-byte slots; keep 16B align) */

    /* neg_dtdx = -(dt/dx), kept in xmm14 for the whole function */
    divsd   %xmm1, %xmm0
    xorpd   %xmm14, %xmm14
    subsd   %xmm0, %xmm14

    /* Keep invariant scalars in high xmm regs across the loop:
       xmm9  = c1
       xmm10 = c2
       xmm11 = c3
       xmm12 = smalldens
       xmm13 = smalle
       xmm14 = neg_dtdx
    */
    movapd  %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    movapd  %xmm4, %xmm11
    movapd  %xmm5, %xmm12
    movapd  %xmm6, %xmm13

    movq    %rdi, %r15          /* r15 = remaining cell count */
    movq    %rsi, %r12          /* r12 = s0 pointer */
    movq    %rdx, %r13          /* r13 = s pointer */
    movq    %rcx, %r14          /* r14 = flux pointer, left face of current cell */

.Lcell_loop:
    /* rho0, rho (needed to expand velocities into momenta) */
    vmovsd    (%r12), %xmm0      /* rho0 */
    vmovsd    (%r13), %xmm1      /* rho  */

    /* ---- component 0: density ---- */
    /* U0_0 = rho0 ; Us_0 = rho */
    vmovsd    (%r14), %xmm2       /* faceL[0] */
    vmovsd    40(%r14), %xmm3     /* faceR[0] */
    vsubsd    %xmm2, %xmm3, %xmm3 /* diff */
    vmulsd    %xmm14, %xmm3, %xmm3
    vmulsd    %xmm11, %xmm3, %xmm3   /* term0 = c3*neg_dtdx*diff0 */

    vmulsd    %xmm9,  %xmm0, %xmm4   /* c1*U0_0 */
    vmulsd    %xmm10, %xmm1, %xmm5   /* c2*Us_0 */
    vaddsd    %xmm4, %xmm5, %xmm5
    vaddsd    %xmm3, %xmm5, %xmm5    /* xmm5 = W0 */

    /* rho' = max(W0, smalldens) */
    vmaxsd    %xmm12, %xmm5, %xmm6   /* xmm6 = rho' (new density) */

    /* ---- components 1..3: momenta (vx,vy,vz) ---- */
    /* We need vx0,vy0,vz0 from s0 and vx,vy,vz from s to form momenta,
       then combine with flux diffs for k=1,2,3. */
    vmovsd    8(%r12), %xmm2        /* vx0 */
    vmulsd    %xmm0, %xmm2, %xmm2   /* rho0*vx0 = U0_1 */
    vmovsd    8(%r13), %xmm3        /* vx */
    vmulsd    %xmm1, %xmm3, %xmm3   /* rho*vx = Us_1 */

    vmovsd    8(%r14), %xmm4        /* faceL[1] */
    vmovsd    48(%r14), %xmm7       /* faceR[1] */
    vsubsd    %xmm4, %xmm7, %xmm7
    vmulsd    %xmm14, %xmm7, %xmm7
    vmulsd    %xmm11, %xmm7, %xmm7  /* term1 */

    vmulsd    %xmm9,  %xmm2, %xmm2  /* c1*U0_1 */
    vmulsd    %xmm10, %xmm3, %xmm3  /* c2*Us_1 */
    vaddsd    %xmm2, %xmm3, %xmm3
    vaddsd    %xmm7, %xmm3, %xmm3   /* xmm3 = W1 (px) */
    vdivsd    %xmm6, %xmm3, %xmm3   /* vx' = W1/rho' */
    vmovsd    %xmm3, %xmm3, %xmm15  /* save vx' in xmm15 */

    vmovsd    16(%r12), %xmm2       /* vy0 */
    vmulsd    %xmm0, %xmm2, %xmm2   /* U0_2 */
    vmovsd    16(%r13), %xmm3       /* vy */
    vmulsd    %xmm1, %xmm3, %xmm3   /* Us_2 */

    vmovsd    16(%r14), %xmm4       /* faceL[2] */
    vmovsd    56(%r14), %xmm7       /* faceR[2] */
    vsubsd    %xmm4, %xmm7, %xmm7
    vmulsd    %xmm14, %xmm7, %xmm7
    vmulsd    %xmm11, %xmm7, %xmm7  /* term2 */

    vmulsd    %xmm9,  %xmm2, %xmm2
    vmulsd    %xmm10, %xmm3, %xmm3
    vaddsd    %xmm2, %xmm3, %xmm3
    vaddsd    %xmm7, %xmm3, %xmm3   /* W2 (py) */
    vdivsd    %xmm6, %xmm3, %xmm3   /* vy' */
    vmovsd    %xmm3, %xmm3, %xmm2   /* keep vy' temporarily in xmm2 (will move) */
    /* store vy' later; first compute vz' then store all at once */

    /* move vy' into a safe scratch register not used further: use stack slot */
    vmovsd    %xmm2, -8(%rsp)       /* spill vy' to stack scratch */

    vmovsd    24(%r12), %xmm2       /* vz0 */
    vmulsd    %xmm0, %xmm2, %xmm2   /* U0_3 */
    vmovsd    24(%r13), %xmm3       /* vz */
    vmulsd    %xmm1, %xmm3, %xmm3   /* Us_3 */

    vmovsd    24(%r14), %xmm4       /* faceL[3] */
    vmovsd    64(%r14), %xmm7       /* faceR[3] */
    vsubsd    %xmm4, %xmm7, %xmm7
    vmulsd    %xmm14, %xmm7, %xmm7
    vmulsd    %xmm11, %xmm7, %xmm7  /* term3 */

    vmulsd    %xmm9,  %xmm2, %xmm2
    vmulsd    %xmm10, %xmm3, %xmm3
    vaddsd    %xmm2, %xmm3, %xmm3
    vaddsd    %xmm7, %xmm3, %xmm3   /* W3 (pz) */
    vdivsd    %xmm6, %xmm3, %xmm3   /* vz' */

    /* ---- component 4: total energy per mass ---- */
    vmovsd    32(%r12), %xmm2       /* E0 */
    vmulsd    %xmm0, %xmm2, %xmm2   /* U0_4 = rho0*E0 */
    vmovsd    32(%r13), %xmm4       /* E */
    vmulsd    %xmm1, %xmm4, %xmm4   /* Us_4 = rho*E */

    vmovsd    32(%r14), %xmm0       /* faceL[4] */
    vmovsd    72(%r14), %xmm1       /* faceR[4] */
    vsubsd    %xmm0, %xmm1, %xmm1
    vmulsd    %xmm14, %xmm1, %xmm1
    vmulsd    %xmm11, %xmm1, %xmm1  /* term4 */

    vmulsd    %xmm9,  %xmm2, %xmm2
    vmulsd    %xmm10, %xmm4, %xmm4
    vaddsd    %xmm2, %xmm4, %xmm4
    vaddsd    %xmm1, %xmm4, %xmm4   /* xmm4 = W4 */
    vdivsd    %xmm6, %xmm4, %xmm4   /* E_raw = W4/rho' */
    vmaxsd    %xmm13, %xmm4, %xmm4  /* E' = max(E_raw, smalle) */

    /* ---- internal energy e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) ---- */
    vmovsd    -8(%rsp), %xmm1       /* reload vy' */
    vmulsd    %xmm15, %xmm15, %xmm0 /* vx'^2 */
    vmulsd    %xmm1,  %xmm1,  %xmm2 /* vy'^2 */
    vmulsd    %xmm3,  %xmm3,  %xmm7 /* vz'^2 */
    vaddsd    %xmm2, %xmm0, %xmm0
    vaddsd    %xmm7, %xmm0, %xmm0   /* sumsq */
    vmulsd    .Lhalf(%rip), %xmm0, %xmm0  /* 0.5*sumsq */
    vsubsd    %xmm0, %xmm4, %xmm0   /* E' - 0.5*sumsq */
    vmaxsd    %xmm13, %xmm0, %xmm0  /* e' */

    /* ---- store results into s[i] ---- */
    vmovsd    %xmm6,  (%r13)        /* rho' */
    vmovsd    %xmm15, 8(%r13)       /* vx' */
    vmovsd    %xmm1,  16(%r13)      /* vy' */
    vmovsd    %xmm3,  24(%r13)      /* vz' */
    vmovsd    %xmm4,  32(%r13)      /* E' */
    vmovsd    %xmm0,  40(%r13)      /* e' */

    addq      $48, %r12
    addq      $48, %r13
    addq      $40, %r14
    decq      %r15
    jnz       .Lcell_loop

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .size spark_rkupdate, .-spark_rkupdate
