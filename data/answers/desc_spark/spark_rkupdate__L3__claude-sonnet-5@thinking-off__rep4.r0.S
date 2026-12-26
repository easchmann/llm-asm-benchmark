/* call-id: 030069 */
.text
.globl spark_rkupdate
.type spark_rkupdate,@function

/*
void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                     double dt, double dx, double c1, double c2, double c3,
                     double smalldens, double smalle)

SysV AMD64 ABI:
  Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
  FP args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

Cell (6 doubles): density, u, v, w, etot, eint
Flux (5 doubles per face): mass, xmom, ymom, zmom, energy

Per cell i:
  factor = c3*dt/dx
  cons0[k] = dens0 * (1,u0,v0,w0,etot0)[k]      k=0..4
  conss[k] = denss * (1,us,vs,ws,etots)[k]
  cons[k]  = c1*cons0[k] + c2*conss[k] - factor*(fluxR[k]-fluxL[k])
  newdens = max(cons[0], smalldens)
  newu = cons[1]/newdens, newv = cons[2]/newdens, neww = cons[3]/newdens
  newetot = max(cons[4]/newdens, smalle)
  newe = max(newetot - 0.5*(newu^2+newv^2+neww^2), smalle)
  s[i] = (newdens, newu, newv, neww, newetot, newe)

Stack layout (after sub $96,%rsp), relative to rsp:
  0..39   : cons0[0..4]  (5 doubles, 40 bytes)
  40..79  : conss[0..4]  (5 doubles, 40 bytes)
  80      : c1
  88      : c2
  96      : factor
  (we actually only need 104 bytes; round to 112 for alignment safety)
  Additionally smalldens, smalle kept in xmm regs across the whole loop
  since nothing else needs those specific registers persistently if we're
  careful; to be safe we also stash them on stack.
  104 : smalldens
  112 : smalle
total: 120 bytes -> round up to 128
*/

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $128, %rsp

    testq   %rdi, %rdi
    jle     .Ldone

    /* factor = c3 * dt / dx */
    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    mulsd   %xmm0, %xmm4        /* xmm4 = factor */

    movsd   %xmm2, 80(%rsp)     /* c1 */
    movsd   %xmm3, 88(%rsp)     /* c2 */
    movsd   %xmm4, 96(%rsp)     /* factor */
    movsd   %xmm5, 104(%rsp)    /* smalldens */
    movsd   %xmm6, 112(%rsp)    /* smalle */

    movq    %rdi, %r8           /* n */
    xorq    %r9, %r9            /* i */

.Lloop:
    cmpq    %r8, %r9
    jge     .Ldone

    movq    %r9, %rax
    imulq   $6, %rax, %rax
    leaq    (%rsi,%rax,8), %r10   /* &s0[6*i] */
    leaq    (%rdx,%rax,8), %r11   /* &s[6*i]  */

    movq    %r9, %rax
    imulq   $5, %rax, %rax
    leaq    (%rcx,%rax,8), %r12   /* left face flux ptr */
    leaq    40(%r12), %r13        /* right face flux ptr */

    /* ---- compute cons0[0..4] ---- */
    movsd   (%r10), %xmm8          /* dens0 */
    movsd   8(%r10), %xmm9         /* u0 */
    movsd   16(%r10), %xmm10       /* v0 */
    movsd   24(%r10), %xmm11       /* w0 */
    movsd   32(%r10), %xmm12       /* etot0 */
    mulsd   %xmm8, %xmm9
    mulsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm12
    movsd   %xmm8, 0(%rsp)
    movsd   %xmm9, 8(%rsp)
    movsd   %xmm10, 16(%rsp)
    movsd   %xmm11, 24(%rsp)
    movsd   %xmm12, 32(%rsp)

    /* ---- compute conss[0..4] (read from s before any write) ---- */
    movsd   (%r11), %xmm8          /* dens_s */
    movsd   8(%r11), %xmm9         /* u_s */
    movsd   16(%r11), %xmm10       /* v_s */
    movsd   24(%r11), %xmm11       /* w_s */
    movsd   32(%r11), %xmm12       /* etot_s */
    mulsd   %xmm8, %xmm9
    mulsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm11
    mulsd   %xmm8, %xmm12
    movsd   %xmm8, 40(%rsp)
    movsd   %xmm9, 48(%rsp)
    movsd   %xmm10, 56(%rsp)
    movsd   %xmm11, 64(%rsp)
    movsd   %xmm12, 72(%rsp)

    /* ---- combine: cons[k] = c1*cons0[k] + c2*conss[k] - factor*(fluxR[k]-fluxL[k]) ---- */
    movsd   80(%rsp), %xmm2        /* c1 */
    movsd   88(%rsp), %xmm3        /* c2 */
    movsd   96(%rsp), %xmm4        /* factor */

    xorq    %rax, %rax
.Lcomp_loop:
    movsd   (%rsp,%rax,8), %xmm8       /* cons0[k] */
    mulsd   %xmm2, %xmm8
    movsd   40(%rsp,%rax,8), %xmm9     /* conss[k] */
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movsd   (%r13,%rax,8), %xmm10      /* fluxR[k] */
    movsd   (%r12,%rax,8), %xmm11      /* fluxL[k] */
    subsd   %xmm11, %xmm10
    mulsd   %xmm4, %xmm10
    subsd   %xmm10, %xmm8
    movsd   %xmm8, (%rsp,%rax,8)       /* store cons[k] over cons0 slot */
    incq    %rax
    cmpq    $5, %rax
    jl      .Lcomp_loop

    /* ---- finalize ---- */
    movsd   104(%rsp), %xmm5           /* smalldens */
    movsd   112(%rsp), %xmm6           /* smalle */

    movsd   (%rsp), %xmm8              /* mass */
    maxsd   %xmm5, %xmm8                /* newdens */

    movsd   8(%rsp), %xmm9             /* xmom */
    divsd   %xmm8, %xmm9                /* newu */
    movsd   16(%rsp), %xmm10           /* ymom */
    divsd   %xmm8, %xmm10               /* newv */
    movsd   24(%rsp), %xmm11           /* zmom */
    divsd   %xmm8, %xmm11               /* neww */

    movsd   32(%rsp), %xmm12           /* energy */
    divsd   %xmm8, %xmm12               /* etot candidate */
    maxsd   %xmm6, %xmm12               /* newetot */

    movapd  %xmm9, %xmm13
    mulsd   %xmm9, %xmm13               /* u^2 */
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14              /* v^2 */
    addsd   %xmm14, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14              /* w^2 */
    addsd   %xmm14, %xmm13               /* u^2+v^2+w^2 */
    mulsd   .Lhalf(%rip), %xmm13         /* 0.5 * (u^2+v^2+w^2) */

    movapd  %xmm12, %xmm14
    subsd   %xmm13, %xmm14               /* etot - ke */
    maxsd   %xmm6, %xmm14                /* newe */

    /* store results to s[6*i..6*i+5] */
    movsd   %xmm8, (%r11)
    movsd   %xmm9, 8(%r11)
    movsd   %xmm10, 16(%r11)
    movsd   %xmm11, 24(%r11)
    movsd   %xmm12, 32(%r11)
    movsd   %xmm14, 40(%r11)

    incq    %r9
    jmp     .Lloop

.Ldone:
    movq    %rbp, %rsp
    popq    %rbp
    ret
.size spark_rkupdate, .-spark_rkupdate

.section .rodata
.align 8
.Lhalf:
    .double 0.5
