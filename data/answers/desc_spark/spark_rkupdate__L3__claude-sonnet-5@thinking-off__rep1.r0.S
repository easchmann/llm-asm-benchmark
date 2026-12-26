/* call-id: 231789 */
.text
.globl spark_rkupdate
.type spark_rkupdate,@function

/*
void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                     double dt, double dx, double c1, double c2, double c3,
                     double smalldens, double smalle)

Integer args:
  rdi = n, rsi = s0, rdx = s, rcx = flux
Double args:
  xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

Stack layout (after sub, 16-byte aligned), offsets from rsp:
  0  : c1       (8 bytes)
  8  : c2
  16 : factor  (c3*dt/dx)
  24 : smalldens
  32 : smalle
  40 : padding
*/

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    mulsd   %xmm0, %xmm4      /* xmm4 = c3*dt */
    divsd   %xmm1, %xmm4      /* xmm4 = factor = c3*dt/dx */

    movsd   %xmm2, 0(%rsp)    /* c1 */
    movsd   %xmm3, 8(%rsp)    /* c2 */
    movsd   %xmm4, 16(%rsp)   /* factor */
    movsd   %xmm5, 24(%rsp)   /* smalldens */
    movsd   %xmm6, 32(%rsp)   /* smalle */

    movq    %rdi, %r8         /* n */
    movq    %rsi, %r9         /* s0 ptr */
    movq    %rdx, %r10        /* s ptr */
    movq    %rcx, %r11        /* flux ptr */
    xorq    %r12, %r12        /* i = 0 */

.Lloop:
    movq    %r12, %rax
    imulq   $48, %rax
    leaq    (%r9,%rax), %r13      /* s0 cell ptr */
    leaq    (%r10,%rax), %r14     /* s cell ptr */

    movq    %r12, %rax
    imulq   $40, %rax
    leaq    (%r11,%rax), %r15     /* flux left face ptr */
    leaq    40(%r15), %rbx        /* flux right face ptr */

    /* ---- compute new mass (density) ---- */
    movsd   (%r13), %xmm0         /* dens0 */
    movsd   (%r14), %xmm1         /* dens */
    movsd   0(%rsp), %xmm2        /* c1 */
    movsd   8(%rsp), %xmm3        /* c2 */
    mulsd   %xmm2, %xmm0          /* c1*dens0 */
    mulsd   %xmm3, %xmm1          /* c2*dens */
    addsd   %xmm1, %xmm0          /* c1*dens0 + c2*dens */
    movsd   (%rbx), %xmm4         /* fluxR mass */
    subsd   (%r15), %xmm4         /* fluxR - fluxL */
    movsd   16(%rsp), %xmm5       /* factor */
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm0          /* new mass */
    movsd   24(%rsp), %xmm6       /* smalldens */
    maxsd   %xmm6, %xmm0          /* clamp -> new density, keep in xmm0 */
    movsd   %xmm0, %xmm15         /* stash newdens */

    /* ---- compute new momentum x, then velocity x ---- */
    movsd   8(%r13), %xmm1        /* vx0 */
    movsd   (%r13), %xmm2         /* dens0 */
    mulsd   %xmm2, %xmm1          /* mom0x = dens0*vx0 */
    movsd   0(%rsp), %xmm3        /* c1 */
    mulsd   %xmm3, %xmm1          /* c1*mom0x */

    movsd   8(%r14), %xmm4        /* vx */
    movsd   (%r14), %xmm5         /* dens */
    mulsd   %xmm5, %xmm4          /* momx = dens*vx */
    movsd   8(%rsp), %xmm6        /* c2 */
    mulsd   %xmm6, %xmm4          /* c2*momx */
    addsd   %xmm4, %xmm1          /* c1*mom0x + c2*momx */

    movsd   8(%rbx), %xmm7        /* fluxR momx */
    subsd   8(%r15), %xmm7        /* diff */
    movsd   16(%rsp), %xmm8       /* factor */
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm1          /* new momx */

    movsd   %xmm15, %xmm9         /* newdens copy */
    divsd   %xmm9, %xmm1          /* new vx */
    movsd   %xmm1, %xmm12         /* stash new vx */

    /* ---- momentum y / velocity y ---- */
    movsd   16(%r13), %xmm1       /* vy0 */
    movsd   (%r13), %xmm2         /* dens0 */
    mulsd   %xmm2, %xmm1
    movsd   0(%rsp), %xmm3
    mulsd   %xmm3, %xmm1

    movsd   16(%r14), %xmm4       /* vy */
    movsd   (%r14), %xmm5         /* dens */
    mulsd   %xmm5, %xmm4
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%rbx), %xmm7
    subsd   16(%r15), %xmm7
    movsd   16(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm1

    movsd   %xmm15, %xmm9
    divsd   %xmm9, %xmm1
    movsd   %xmm1, %xmm13         /* stash new vy */

    /* ---- momentum z / velocity z ---- */
    movsd   24(%r13), %xmm1       /* vz0 */
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%rsp), %xmm3
    mulsd   %xmm3, %xmm1

    movsd   24(%r14), %xmm4       /* vz */
    movsd   (%r14), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm1

    movsd   24(%rbx), %xmm7
    subsd   24(%r15), %xmm7
    movsd   16(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm1

    movsd   %xmm15, %xmm9
    divsd   %xmm9, %xmm1
    movsd   %xmm1, %xmm14         /* stash new vz */

    /* ---- energy / total energy per mass ---- */
    movsd   32(%r13), %xmm1       /* etot0 */
    movsd   (%r13), %xmm2         /* dens0 */
    mulsd   %xmm2, %xmm1          /* en0 */
    movsd   0(%rsp), %xmm3
    mulsd   %xmm3, %xmm1          /* c1*en0 */

    movsd   32(%r14), %xmm4       /* etot */
    movsd   (%r14), %xmm5         /* dens */
    mulsd   %xmm5, %xmm4          /* en */
    movsd   8(%rsp), %xmm6
    mulsd   %xmm6, %xmm4          /* c2*en */
    addsd   %xmm4, %xmm1

    movsd   32(%rbx), %xmm7
    subsd   32(%r15), %xmm7
    movsd   16(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm1          /* new energy (unclamped mass-weighted) */

    movsd   %xmm15, %xmm9
    divsd   %xmm9, %xmm1          /* new etot = energy/newdens */
    movsd   32(%rsp), %xmm10      /* smalle */
    maxsd   %xmm10, %xmm1         /* clamp new total energy per mass */
    movsd   %xmm1, %xmm11         /* stash new etot */

    /* ---- compute kinetic energy: 0.5*(vx^2+vy^2+vz^2) ---- */
    movsd   %xmm12, %xmm2         /* vx */
    mulsd   %xmm12, %xmm2         /* vx^2 */
    movsd   %xmm13, %xmm3         /* vy */
    mulsd   %xmm13, %xmm3         /* vy^2 */
    addsd   %xmm3, %xmm2
    movsd   %xmm14, %xmm4         /* vz */
    mulsd   %xmm14, %xmm4         /* vz^2 */
    addsd   %xmm4, %xmm2          /* sum of squares */
    mulsd   .Lhalf(%rip), %xmm2   /* * 0.5 */

    movsd   %xmm11, %xmm5         /* etot */
    subsd   %xmm2, %xmm5          /* eint = etot - kinetic */
    movsd   32(%rsp), %xmm6       /* smalle */
    maxsd   %xmm6, %xmm5          /* clamp */

    /* ---- store results into s[i] ---- */
    movsd   %xmm15, (%r14)        /* density */
    movsd   %xmm12, 8(%r14)       /* vx */
    movsd   %xmm13, 16(%r14)      /* vy */
    movsd   %xmm14, 24(%r14)      /* vz */
    movsd   %xmm11, 32(%r14)      /* etot */
    movsd   %xmm5, 40(%r14)       /* eint */

    incq    %r12
    cmpq    %r8, %r12
    jl      .Lloop

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret
.size spark_rkupdate, .-spark_rkupdate

.section .rodata
.align 8
.Lhalf:
    .double 0.5
