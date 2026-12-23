/* call-id: 600241 */
.text
.globl spark_rkupdate
.type spark_rkupdate,@function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args: rdi = n, rsi = s0, rdx = s, rcx = flux
 * XMM args: xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *           xmm5 = smalldens, xmm6 = smalle
 */

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* compute r = dt / dx -> keep in xmm7 */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm7        /* xmm7 = r */

    /* save constants to stack to free xmm regs for scalar use */
    subq    $64, %rsp
    movsd   %xmm2, 0(%rsp)      /* c1 */
    movsd   %xmm3, 8(%rsp)      /* c2 */
    movsd   %xmm4, 16(%rsp)     /* c3 */
    movsd   %xmm5, 24(%rsp)     /* smalldens */
    movsd   %xmm6, 32(%rsp)     /* smalle */
    movsd   %xmm7, 40(%rsp)     /* r */

    xorq    %r8, %r8            /* i = 0 */

.Lloop:
    /* a = s0 + 6*i (rsi base), b = s + 6*i (rdx base) */
    movq    %r8, %r9
    imulq   $6, %r9, %r9
    leaq    (%rsi, %r9, 8), %r10    /* a */
    leaq    (%rdx, %r9, 8), %r11    /* b */

    movq    %r8, %r9
    imulq   $5, %r9, %r9
    leaq    (%rcx, %r9, 8), %rax    /* fl */
    leaq    40(%rax), %r9           /* fr = fl + 5 doubles */

    /* load a[DENS..ENER] */
    movsd   0(%r10), %xmm8   /* a_dens */
    movsd   8(%r10), %xmm9   /* a_velx */
    movsd   16(%r10), %xmm10 /* a_vely */
    movsd   24(%r10), %xmm11 /* a_velz */
    movsd   32(%r10), %xmm12 /* a_ener */

    /* u0[0..4] */
    movsd   %xmm8, %xmm13        /* u0_0 = dens */
    mulsd   %xmm8, %xmm9         /* u0_1 = dens*velx */
    mulsd   %xmm8, %xmm10        /* u0_2 = dens*vely */
    mulsd   %xmm8, %xmm11        /* u0_3 = dens*velz */
    mulsd   %xmm8, %xmm12        /* u0_4 = dens*ener */
    /* now xmm13,xmm9,xmm10,xmm11,xmm12 hold u0[0..4] */

    /* load b[DENS..ENER] for us */
    movsd   0(%r11), %xmm0
    movsd   8(%r11), %xmm1
    movsd   16(%r11), %xmm2
    movsd   24(%r11), %xmm3
    movsd   32(%r11), %xmm4

    movsd   %xmm0, %xmm5         /* us_0 = b_dens */
    mulsd   %xmm0, %xmm1         /* us_1 */
    mulsd   %xmm0, %xmm2         /* us_2 */
    mulsd   %xmm0, %xmm3         /* us_3 */
    mulsd   %xmm0, %xmm4         /* us_4 */
    /* xmm5,xmm1,xmm2,xmm3,xmm4 hold us[0..4] */

    /* reload constants */
    movsd   0(%rsp), %xmm6       /* c1 */
    movsd   8(%rsp), %xmm7       /* c2 */

    /* u[v] = c1*u0[v] + c2*us[v] + c3*-(r*(fr[v]-fl[v])) */

    /* v=0 */
    mulsd   %xmm6, %xmm13        /* c1*u0_0 */
    mulsd   %xmm7, %xmm5         /* c2*us_0 */
    addsd   %xmm5, %xmm13
    movsd   0(%rax), %xmm14
    movsd   0(%r9), %xmm15
    subsd   %xmm14, %xmm15       /* fr-fl */
    mulsd   40(%rsp), %xmm15     /* r*(fr-fl) */
    xorpd   %xmm14, %xmm14
    subsd   %xmm15, %xmm14       /* -(r*(...)) */
    mulsd   16(%rsp), %xmm14     /* c3 * ... */
    addsd   %xmm14, %xmm13       /* u[0] */
    movsd   %xmm13, 48(%rsp)     /* store u[0] temporarily (reuse slot beyond c3?) */
    /* We only have 64 bytes allocated for 6 values(0,8,16,24,32,40)=48 used, 
       need more scratch. Extend stack usage safely: we already reserved 64,
       slot 48 and 56 are free (two more doubles). u[0] -> 48 */

    /* v=1 */
    mulsd   %xmm6, %xmm9
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm9
    movsd   8(%rax), %xmm14
    movsd   8(%r9), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   40(%rsp), %xmm15
    xorpd   %xmm14, %xmm14
    subsd   %xmm15, %xmm14
    mulsd   16(%rsp), %xmm14
    addsd   %xmm14, %xmm9        /* u[1] */

    /* v=2 */
    mulsd   %xmm6, %xmm10
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm10
    movsd   16(%rax), %xmm14
    movsd   16(%r9), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   40(%rsp), %xmm15
    xorpd   %xmm14, %xmm14
    subsd   %xmm15, %xmm14
    mulsd   16(%rsp), %xmm14
    addsd   %xmm14, %xmm10       /* u[2] */

    /* v=3 */
    mulsd   %xmm6, %xmm11
    mulsd   %xmm7, %xmm3
    addsd   %xmm3, %xmm11
    movsd   24(%rax), %xmm14
    movsd   24(%r9), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   40(%rsp), %xmm15
    xorpd   %xmm14, %xmm14
    subsd   %xmm15, %xmm14
    mulsd   16(%rsp), %xmm14
    addsd   %xmm14, %xmm11       /* u[3] */

    /* v=4 */
    mulsd   %xmm6, %xmm12
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm12
    movsd   32(%rax), %xmm14
    movsd   32(%r9), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   40(%rsp), %xmm15
    xorpd   %xmm14, %xmm14
    subsd   %xmm15, %xmm14
    mulsd   16(%rsp), %xmm14
    addsd   %xmm14, %xmm12       /* u[4] */

    /* now u[0] in slot 48(rsp), u[1]=xmm9, u[2]=xmm10, u[3]=xmm11, u[4]=xmm12 */
    movsd   48(%rsp), %xmm13     /* u[0] */

    /* rho = max(u0, smalldens) */
    movsd   24(%rsp), %xmm0      /* smalldens */
    movsd   %xmm13, %xmm1
    maxsd   %xmm0, %xmm1         /* rho */

    /* vx = u1/rho, vy = u2/rho, vz = u3/rho, e = u4/rho */
    movsd   %xmm9, %xmm2
    divsd   %xmm1, %xmm2         /* vx */
    movsd   %xmm10, %xmm3
    divsd   %xmm1, %xmm3         /* vy */
    movsd   %xmm11, %xmm4
    divsd   %xmm1, %xmm4         /* vz */
    movsd   %xmm12, %xmm5
    divsd   %xmm1, %xmm5         /* e */

    movsd   32(%rsp), %xmm6      /* smalle */
    /* e = smalle > e ? smalle : e  == min(e, smalle) when smalle>e picks smalle,
       else picks e. This is minsd(e, smalle) semantics matching C ternary:
       if (smalle > e) e = smalle; else e stays. That's max(e, smalle)? 
       Actually "smalle > e ? smalle : e": if smalle>e, result=smalle (bigger), 
       else result = e (which is >= smalle). So result = max(e, smalle). */
    movsd   %xmm5, %xmm7
    maxsd   %xmm6, %xmm7         /* e = max(e, smalle) */

    /* ei = e - 0.5*(vx*vx+vy*vy+vz*vz) */
    movsd   %xmm2, %xmm8
    mulsd   %xmm2, %xmm8         /* vx*vx */
    movsd   %xmm3, %xmm14
    mulsd   %xmm3, %xmm14        /* vy*vy */
    addsd   %xmm14, %xmm8
    movsd   %xmm4, %xmm14
    mulsd   %xmm4, %xmm14        /* vz*vz */
    addsd   %xmm14, %xmm8
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm8
    movsd   %xmm7, %xmm9b_unused_placeholder /* placeholder removed below */

.Lskip_placeholder:
    movsd   %xmm7, %xmm0
    subsd   %xmm8, %xmm0         /* ei */

    /* ei_final = max(ei, smalle) same ternary logic as above */
    movsd   %xmm0, %xmm1
    maxsd   %xmm6, %xmm1         /* ei_final */

    /* store results: b[DENS]=rho, b[VELX]=vx, b[VELY]=vy, b[VELZ]=vz,
       b[ENER]=e, b[EINT]=ei_final */
    movsd   48(%rsp), %xmm2      /* reload u[0] not needed; rho already computed above in xmm_1 earlier but we overwrote - recompute from saved value */

    /* NOTE: rho is in register that we may have clobbered; recompute reliably */
    /* We'll redo rho store using the value kept safe: recompute rho fresh */
    movsd   48(%rsp), %xmm3
    movsd   24(%rsp), %xmm4
    maxsd   %xmm4, %xmm3         /* rho (fresh) */

    movsd   %xmm3, 0(%r11)
    movsd   %xmm9, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 8(%r11)
    movsd   %xmm10, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 16(%r11)
    movsd   %xmm11, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 24(%r11)
    movsd   %xmm7, 32(%r11)
    movsd   %xmm1, 40(%r11)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    addq    $64, %rsp
.Ldone:
    ret
.size spark_rkupdate, .-spark_rkupdate
