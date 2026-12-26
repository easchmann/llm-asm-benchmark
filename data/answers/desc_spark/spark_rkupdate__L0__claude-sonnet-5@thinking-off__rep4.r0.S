/* spark_rkupdate - x86-64 AT&T syntax, SSE2 scalar double implementation
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args: n(rdi), s0(rsi), s(rdx), flux(rcx)
 * XMM args: dt(xmm0), dx(xmm1), c1(xmm2), c2(xmm3), c3(xmm4),
 *           smalldens(xmm5), smalle(xmm6)
 */

.text
.globl spark_rkupdate
.type spark_rkupdate,@function

#define OFF_R         0
#define OFF_C1        8
#define OFF_C2        16
#define OFF_C3        24
#define OFF_SMALLDEN  32
#define OFF_SMALLE    40
#define OFF_U0        48    /* 5 doubles */
#define OFF_US        88    /* 5 doubles */
#define OFF_U         128   /* 5 doubles */
#define OFF_TMP       168   /* 1 double  */
#define FRAME_SIZE    176   /* multiple of 16 */

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Lret_noframe

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $FRAME_SIZE, %rsp

    /* r = dt / dx */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_R(%rsp)
    movsd   %xmm2, OFF_C1(%rsp)
    movsd   %xmm3, OFF_C2(%rsp)
    movsd   %xmm4, OFF_C3(%rsp)
    movsd   %xmm5, OFF_SMALLDEN(%rsp)
    movsd   %xmm6, OFF_SMALLE(%rsp)

    movq    %rdi, %r8      /* n */
    movq    %rsi, %r9      /* s0 */
    movq    %rdx, %r10     /* s  */
    movq    %rcx, %r11     /* flux */

    xorq    %rax, %rax     /* i = 0 */

.Lloop:
    cmpq    %r8, %rax
    jge     .Lloopend

    /* a = s0 + 6*i -> r13; b = s + 6*i -> r14 */
    movq    %rax, %r12
    leaq    (%r12,%r12,2), %r12   /* 3*i */
    addq    %r12, %r12            /* 6*i */
    leaq    (%r9,%r12,8), %r13    /* a */
    leaq    (%r10,%r12,8), %r14   /* b */

    /* fl = flux + 5*i -> r15; fr = fl + 5 doubles -> rbp */
    movq    %rax, %r12
    leaq    (%r12,%r12,4), %r12   /* 5*i */
    leaq    (%r11,%r12,8), %r15   /* fl */
    leaq    40(%r15), %rbp        /* fr */

    /* ---- u0[0..4] from a[] ---- */
    movsd   0(%r13), %xmm0        /* dens */
    movsd   8(%r13), %xmm1        /* velx */
    movsd   16(%r13), %xmm2       /* vely */
    movsd   24(%r13), %xmm3       /* velz */
    movsd   32(%r13), %xmm4       /* ener */
    movsd   %xmm0, OFF_U0+0(%rsp)
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_U0+8(%rsp)
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, OFF_U0+16(%rsp)
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, OFF_U0+24(%rsp)
    mulsd   %xmm0, %xmm4
    movsd   %xmm4, OFF_U0+32(%rsp)

    /* ---- us[0..4] from b[] ---- */
    movsd   0(%r14), %xmm0        /* dens */
    movsd   8(%r14), %xmm1        /* velx */
    movsd   16(%r14), %xmm2       /* vely */
    movsd   24(%r14), %xmm3       /* velz */
    movsd   32(%r14), %xmm4       /* ener */
    movsd   %xmm0, OFF_US+0(%rsp)
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_US+8(%rsp)
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, OFF_US+16(%rsp)
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, OFF_US+24(%rsp)
    mulsd   %xmm0, %xmm4
    movsd   %xmm4, OFF_US+32(%rsp)

    /* ---- u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v]-fl[v]), v = 0..4 ---- */
    movsd   OFF_R(%rsp), %xmm15
    movsd   OFF_C1(%rsp), %xmm13
    movsd   OFF_C2(%rsp), %xmm14

    xorl    %ecx, %ecx
.Lvloop:
    movsd   (%rbp,%rcx,8), %xmm0  /* fr[v] */
    subsd   (%r15,%rcx,8), %xmm0  /* fr[v]-fl[v] */
    mulsd   %xmm15, %xmm0         /* r*(fr-fl) */
    movsd   OFF_C3(%rsp), %xmm1
    mulsd   %xmm1, %xmm0          /* c3*r*(fr-fl) */

    movsd   OFF_U0(%rsp,%rcx,8), %xmm2
    mulsd   %xmm13, %xmm2         /* c1*u0[v] */
    movsd   OFF_US(%rsp,%rcx,8), %xmm3
    mulsd   %xmm14, %xmm3         /* c2*us[v] */
    addsd   %xmm3, %xmm2
    subsd   %xmm0, %xmm2          /* u[v] */
    movsd   %xmm2, OFF_U(%rsp,%rcx,8)

    incl    %ecx
    cmpl    $5, %ecx
    jl      .Lvloop

    /* ---- post-process ---- */
    movsd   OFF_U+0(%rsp), %xmm0
    movsd   OFF_SMALLDEN(%rsp), %xmm1
    maxsd   %xmm1, %xmm0           /* rho */
    movapd  %xmm0, %xmm8            /* rho kept */

    movsd   OFF_U+8(%rsp), %xmm1
    divsd   %xmm8, %xmm1            /* vx */
    movsd   OFF_U+16(%rsp), %xmm2
    divsd   %xmm8, %xmm2            /* vy */
    movsd   OFF_U+24(%rsp), %xmm3
    divsd   %xmm8, %xmm3            /* vz */
    movsd   OFF_U+32(%rsp), %xmm4
    divsd   %xmm8, %xmm4            /* e pre-clamp */

    movsd   OFF_SMALLE(%rsp), %xmm6
    minsd   %xmm6, %xmm4            /* e = min(e, smalle) */

    /* ke = vx*vx+vy*vy+vz*vz */
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9           /* xmm9 = ke */

    movsd   .LC_HALF(%rip), %xmm10
    mulsd   %xmm10, %xmm9           /* 0.5*ke */
    movapd  %xmm4, %xmm11
    subsd   %xmm9, %xmm11           /* ei = e - 0.5*ke */
    maxsd   %xmm6, %xmm11           /* max(ei, smalle) */

    /* store results into b[] */
    movsd   %xmm8, 0(%r14)          /* DENS */
    movsd   %xmm1, 8(%r14)          /* VELX */
    movsd   %xmm2, 16(%r14)         /* VELY */
    movsd   %xmm3, 24(%r14)         /* VELZ */
    movsd   %xmm4, 32(%r14)         /* ENER */
    movsd   %xmm11, 40(%r14)        /* EINT */

    incq    %rax
    jmp     .Lloop

.Lloopend:
    add     $FRAME_SIZE, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.Lret_noframe:
    ret

.section .rodata
.align 8
.LC_HALF:
    .double 0.5

.size spark_rkupdate, .-spark_rkupdate
