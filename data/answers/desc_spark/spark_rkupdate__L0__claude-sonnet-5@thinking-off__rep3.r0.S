/* spark_rkupdate.S - x86-64 SysV, AT&T syntax, GNU as */
.globl spark_rkupdate
.text
.type spark_rkupdate,@function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args (SysV): rdi=n, rsi=s0, rdx=s, rcx=flux
 * FP args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
 */

spark_rkupdate:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq  $144, %rsp

    /* stack layout (relative to rsp):
       0   : r
       8   : c1
       16  : c2
       24  : c3
       32  : smalldens
       40  : smalle
       48  : u0[0..4]   (40 bytes) -> 48..87
       88  : us[0..4]   (40 bytes) -> 88..127
       128 : 0.5 constant (8 bytes)
    */

    divsd %xmm1, %xmm0
    movsd %xmm0, 0(%rsp)        /* r */
    movsd %xmm2, 8(%rsp)        /* c1 */
    movsd %xmm3, 16(%rsp)       /* c2 */
    movsd %xmm4, 24(%rsp)       /* c3 */
    movsd %xmm5, 32(%rsp)       /* smalldens */
    movsd %xmm6, 40(%rsp)       /* smalle */

    /* build 0.5 as a double via integer bit pattern, store to stack */
    movq $0x3FE0000000000000, %rax
    movq %rax, 128(%rsp)

    xorq %r8, %r8               /* i = 0 */
    testq %rdi, %rdi
    jle .Ldone

    movq %rsi, %r13              /* s0 base */
    movq %rdx, %r14              /* s base */
    movq %rcx, %r15              /* flux base */

.Lloop:
    movq %r8, %rax
    imulq $6, %rax
    leaq (%r13,%rax,8), %r9      /* a = s0 + 6*i */
    leaq (%r14,%rax,8), %r10     /* b = s + 6*i */

    movq %r8, %rax
    imulq $5, %rax
    leaq (%r15,%rax,8), %r11     /* fl */
    leaq 40(%r11), %r12          /* fr */

    /* u0[0] = a_dens */
    movsd 0(%r9), %xmm0
    movsd %xmm0, 48(%rsp)
    /* u0[1] = a_dens * a_velx */
    movsd 8(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)
    /* u0[2] = a_dens * a_vely */
    movsd 16(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)
    /* u0[3] = a_dens * a_velz */
    movsd 24(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    /* u0[4] = a_dens * a_ener */
    movsd 32(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 80(%rsp)

    /* us[0] = b_dens */
    movsd 0(%r10), %xmm0
    movsd %xmm0, 88(%rsp)
    /* us[1] = b_dens * b_velx */
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 96(%rsp)
    /* us[2] = b_dens * b_vely */
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 104(%rsp)
    /* us[3] = b_dens * b_velz */
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 112(%rsp)
    /* us[4] = b_dens * b_ener */
    movsd 32(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 120(%rsp)

    movsd 0(%rsp), %xmm7         /* r */
    movsd 8(%rsp), %xmm5         /* c1 */
    movsd 16(%rsp), %xmm6        /* c2 */

    /* v = 0 -> xmm8 */
    movsd 0(%r12), %xmm2
    subsd 0(%r11), %xmm2
    mulsd %xmm7, %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 48(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    movapd %xmm0, %xmm8

    /* v = 1 -> xmm9 */
    movsd 8(%r12), %xmm2
    subsd 8(%r11), %xmm2
    mulsd %xmm7, %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 56(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    movapd %xmm0, %xmm9

    /* v = 2 -> xmm10 */
    movsd 16(%r12), %xmm2
    subsd 16(%r11), %xmm2
    mulsd %xmm7, %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 64(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    movapd %xmm0, %xmm10

    /* v = 3 -> xmm11 */
    movsd 24(%r12), %xmm2
    subsd 24(%r11), %xmm2
    mulsd %xmm7, %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 72(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 112(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    movapd %xmm0, %xmm11

    /* v = 4 -> xmm12 */
    movsd 32(%r12), %xmm2
    subsd 32(%r11), %xmm2
    mulsd %xmm7, %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 80(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 120(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    movapd %xmm0, %xmm12

    /* xmm8=u0(mass), xmm9=u1(xmom), xmm10=u2(ymom), xmm11=u3(zmom), xmm12=u4(energy) */

    /* rho = max(u0, smalldens) */
    movsd 32(%rsp), %xmm0         /* smalldens */
    movapd %xmm8, %xmm1
    maxsd %xmm0, %xmm1            /* rho */

    movapd %xmm9, %xmm2
    divsd %xmm1, %xmm2             /* vx */
    movapd %xmm10, %xmm3
    divsd %xmm1, %xmm3             /* vy */
    movapd %xmm11, %xmm4
    divsd %xmm1, %xmm4             /* vz */
    movapd %xmm12, %xmm13
    divsd %xmm1, %xmm13            /* e (pre-clamp) */

    movsd 40(%rsp), %xmm6          /* smalle */
    movapd %xmm13, %xmm5
    maxsd %xmm6, %xmm5              /* e = max(e, smalle) */

    /* ei = e - 0.5*(vx*vx+vy*vy+vz*vz) */
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7              /* vx*vx */
    movapd %xmm3, %xmm0
    mulsd %xmm3, %xmm0              /* vy*vy */
    addsd %xmm0, %xmm7
    movapd %xmm4, %xmm0
    mulsd %xmm4, %xmm0              /* vz*vz */
    addsd %xmm0, %xmm7               /* sumsq */
    movsd 128(%rsp), %xmm0           /* 0.5 */
    mulsd %xmm7, %xmm0                /* 0.5*sumsq */
    movapd %xmm5, %xmm7                /* e */
    subsd %xmm0, %xmm7                  /* ei = e - 0.5*sumsq */

    movapd %xmm7, %xmm0
    maxsd %xmm6, %xmm0                   /* eint = max(ei, smalle) */

    /* store results */
    movsd %xmm1, 0(%r10)           /* DENS */
    movsd %xmm2, 8(%r10)           /* VELX */
    movsd %xmm3, 16(%r10)          /* VELY */
    movsd %xmm4, 24(%r10)          /* VELZ */
    movsd %xmm5, 32(%r10)          /* ENER */
    movsd %xmm0, 40(%r10)          /* EINT */

    incq %r8
    cmpq %rdi, %r8
    jl .Lloop

.Ldone:
    addq $144, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spark_rkupdate, . - spark_rkupdate
