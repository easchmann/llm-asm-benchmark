/* spark_faceflux -- x86-64 GNU as, AT&T syntax, System V ABI. SSE2 scalar.

   Fixed-size frame: 6 saved regs + 8 pad + 768 bytes scratch.
   Scratch map (relative to %rbp = %rsp after prologue):
      0: b1   8: b2  16: b3
     32: c1  40: c2  48: c3
     56: a1  64: a2  72: a3
     80: r   88: l   (flattened + limited pair for current cell/k)
     96: w1 104: w2 112: w3
    128: flatA      136: flatB
    160: L state = right[f-1]  (rho,u,v,w,p,g,re @ 160..208)
    224: R state = left[f]     (rho,u,v,w,p,g,re @ 224..272)
    288: EL   296: ER
    304: UL(5)  352: UR(5)
    400: FL(5)  448: FR(5)
    496: F(5) (Riemann result)
    544: uL-cL 552: uL+cL 560: uR-cR 568: uR+cR
    576: SL   584: SR   592: qs   600: ps   608: S
*/
    .section .rodata
    .align 16
.Lone:    .double 1.0
.Lzero:   .double 0.0
.L1e99:   .double 1e-99
.L1e36:   .double 1e-36
.Lp85:    .double 0.85
.Lp75:    .double 0.75
.Lquart:  .double 0.25
.Lfive:   .double 5.0
.Lseven:  .double 7.0
.Leleven: .double 11.0
.Lsix:    .double 6.0
.Lv12:    .double 12.0
.Lv13:    .double 13.0
.Lhalf:   .double 0.5
.Lw01:    .double 0.1
.Lw06:    .double 0.6
.Lw03:    .double 0.3
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* FLAT dest : flat[c] for the cell whose (c-1) is in %rdx -> rbp+dest.
   clobbers rax, rcx, rdx, xmm0-7, xmm12 */
    .macro FLAT dest
    movsd  .Lone(%rip), %xmm12          /* m = 1 */
    xorl   %ecx, %ecx
9:
    imulq  $56, %rdx, %rax
    addq   %r13, %rax
    addq   $224, %rax                   /* rax = &q[7j+28] = cell j base */
    movsd  88(%rax), %xmm0              /* p[j+1] */
    subsd  -24(%rax), %xmm0             /* - p[j-1] */
    andpd  .Labs(%rip), %xmm0           /* d1 */
    movsd  144(%rax), %xmm1             /* p[j+2] */
    subsd  -80(%rax), %xmm1             /* - p[j-2] */
    andpd  .Labs(%rip), %xmm1           /* d2 */
    movsd  .L1e99(%rip), %xmm2
    maxsd  %xmm1, %xmm2                 /* max(d2, 1e-99) */
    movsd  %xmm0, %xmm3
    divsd  %xmm2, %xmm3                 /* beta */
    movsd  40(%rax), %xmm4              /* gamma[j] */
    mulsd  32(%rax), %xmm4              /* * p[j] */
    divsd  %xmm4, %xmm0                 /* z */
    movsd  .Lp85(%rip), %xmm5
    subsd  %xmm3, %xmm5                 /* 0.85 - beta */
    movsd  .Lp85(%rip), %xmm6
    subsd  .Lp75(%rip), %xmm6           /* 0.85 - 0.75 */
    divsd  %xmm6, %xmm5
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm5
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm5
    movsd  64(%rax), %xmm6              /* u[j+1] */
    comisd -48(%rax), %xmm6             /* u[j+1] < u[j-1] ? */
    jae    1f
    movsd  .Lp75(%rip), %xmm6
    subsd  %xmm0, %xmm6                 /* 0.75 - z */
    addsd  %xmm6, %xmm6                 /* /(0.75-0.25) */
    movsd  .Lone(%rip), %xmm7
    minsd  %xmm7, %xmm6
    movsd  .Lzero(%rip), %xmm7
    maxsd  %xmm7, %xmm6
    maxsd  %xmm6, %xmm5                 /* g = max(g, ...) */
    jmp    2f
1:
    movsd  .Lone(%rip), %xmm5           /* g = 1 */
2:
    minsd  %xmm5, %xmm12                /* m = min(m, g) */
    incq   %rdx
    incl   %ecx
    cmpl   $3, %ecx
    jl     9b
    movsd  %xmm12, \dest(%rbp)          /* flat[c] */
    .endm

/* WENOBC : smoothness measures and beta-like c_k for s0..s4 in xmm0..4.
   b1@0, b2@8, b3@16; c1@32 (uses b1), c2@40 (b2), c3@48 (b3). tau -> xmm5 */
    .macro WENOBC
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6                 /* 2s1 (copy) */
    subsd  %xmm6, %xmm5
    addsd  %xmm2, %xmm5                 /* s0-2s1+s2 */
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5                /* *13/12 */
    movsd  %xmm0, %xmm7
    movsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm6                 /* 4s1 (copy) */
    subsd  %xmm6, %xmm7
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6                 /* 2s2 */
    addsd  %xmm2, %xmm6                 /* 3s2 */
    addsd  %xmm6, %xmm7                 /* s0-4s1+3s2 */
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, (%rbp)                /* b1 */
    movsd  %xmm1, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6                 /* 2s2 */
    subsd  %xmm6, %xmm5
    addsd  %xmm3, %xmm5                 /* s1-2s2+s3 */
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm1, %xmm7
    subsd  %xmm3, %xmm7                 /* s1-s3 */
    mulsd  %xmm7, %xmm7
    mulsd  .Lquart(%rip), %xmm7
    addsd  %xmm7, %xmm5
    movsd  %xmm5, 8(%rbp)               /* b2 */
    movsd  %xmm2, %xmm5
    movsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm6                 /* 2s3 */
    subsd  %xmm6, %xmm5
    addsd  %xmm4, %xmm5                 /* s2-2s3+s4 */
    mulsd  %xmm5, %xmm5
    mulsd  %xmm15, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm6                 /* 2s2 */
    addsd  %xmm2, %xmm6                 /* 3s2 */
    movsd  %xmm3, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm7                 /* 4s3 */
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6                 /* 3s2-4s3+s4 */
    mulsd  %xmm6, %xmm6
    mulsd  .Lquart(%rip), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 16(%rbp)              /* b3 */
    movsd  (%rbp), %xmm5                /* b1 */
    subsd  16(%rbp), %xmm5              /* - b3 */
    andpd  .Labs(%rip), %xmm5           /* tau */
    movsd  (%rbp), %xmm6                /* b1 */
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 32(%rbp)              /* c1 = 1 + tau/(b1+1e-36) */
    movsd  8(%rbp), %xmm6               /* b2 */
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 40(%rbp)              /* c2 = 1 + tau/(b2+1e-36) */
    movsd  16(%rbp), %xmm6              /* b3 */
    addsd  .L1e36(%rip), %xmm6
    movsd  %xmm5, %xmm7
    divsd  %xmm6, %xmm7
    addsd  .Lone(%rip), %xmm7
    movsd  %xmm7, 48(%rbp)              /* c3 = 1 + tau/(b3+1e-36) */
    .endm

/* WENO_W w1,w2,w3 : a_k = w_k*c_k, w_k = a_k/sum -> 96,104,112 */
    .macro WENO_W wa1, wa2, wa3
    movsd  32(%rbp), %xmm5
    mulsd  \wa1(%rip), %xmm5
    movsd  40(%rbp), %xmm6
    mulsd  \wa2(%rip), %xmm6
    movsd  48(%rbp), %xmm7
    mulsd  \wa3(%rip), %xmm7
    movsd  %xmm5, 56(%rbp)
    movsd  %xmm6, 64(%rbp)
    movsd  %xmm7, 72(%rbp)
    addsd  %xmm6, %xmm5
    addsd  %xmm7, %xmm5                 /* asum */
    movsd  56(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 96(%rbp)              /* w1 */
    movsd  64(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 104(%rbp)             /* w2 */
    movsd  72(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  %xmm6, 112(%rbp)             /* w3 */
    .endm

/* RIGHTC : r = (w1*(2s0-7s1+11s2) + w2*(-s1+5s2+2s3) + w3*(2s2+5s3-s4))/6 */
    .macro RIGHTC
    movsd  %xmm0, %xmm5
    addsd  %xmm0, %xmm5                 /* 2s0 */
    movsd  %xmm1, %xmm6
    mulsd  .Lseven(%rip), %xmm6         /* 7s1 */
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6        /* 11s2 */
    addsd  %xmm6, %xmm5
    mulsd  96(%rbp), %xmm5              /* w1*T1 */
    movsd  %xmm2, %xmm6
    mulsd  .Lfive(%rip), %xmm6          /* 5s2 */
    movsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7                 /* 2s3 */
    addsd  %xmm7, %xmm6
    subsd  %xmm1, %xmm6                 /* -s1+5s2+2s3 */
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6                 /* 2s2 */
    movsd  %xmm3, %xmm7
    mulsd  .Lfive(%rip), %xmm7          /* 5s3 */
    addsd  %xmm7, %xmm6
    subsd  %xmm4, %xmm6                 /* 2s2+5s3-s4 */
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm14, %xmm5                /* /6 */
    .endm

/* LEFTC : l = (w1*(-s0+5s1+2s2) + w2*(2s1+5s2-s3) + w3*(11s2-7s3+2s4))/6 */
    .macro LEFTC
    movsd  %xmm1, %xmm5
    mulsd  .Lfive(%rip), %xmm5          /* 5s1 */
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7                 /* 2s2 */
    addsd  %xmm7, %xmm5
    subsd  %xmm0, %xmm5                 /* -s0+5s1+2s2 */
    mulsd  96(%rbp), %xmm5
    movsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6                 /* 2s1 */
    movsd  %xmm2, %xmm7
    mulsd  .Lfive(%rip), %xmm7          /* 5s2 */
    addsd  %xmm7, %xmm6
    subsd  %xmm3, %xmm6                 /* 2s1+5s2-s3 */
    mulsd  104(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  .Leleven(%rip), %xmm6        /* 11s2 */
    movsd  %xmm3, %xmm7
    mulsd  .Lseven(%rip), %xmm7         /* 7s3 */
    subsd  %xmm7, %xmm6
    movsd  %xmm4, %xmm7
    addsd  %xmm4, %xmm7                 /* 2s4 */
    addsd  %xmm7, %xmm6                 /* 11s2-7s3+2s4 */
    mulsd  112(%rbp), %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm14, %xmm5                /* /6 */
    .endm

/* BLEND foff,dest : v = flat*v + (1-flat)*s2  (raw in %xmm5, s2 in %xmm2) */
    .macro BLEND foff, dest
    movsd  \foff(%rbp), %xmm6
    mulsd  %xmm5, %xmm6                 /* flat*raw */
    movsd  .Lone(%rip), %xmm7
    subsd  \foff(%rbp), %xmm7           /* 1-flat */
    mulsd  %xmm2, %xmm7                 /* (1-flat)*s2 */
    addsd  %xmm7, %xmm6
    movsd  %xmm6, \dest(%rbp)
    .endm

/* LIMITER : if (r-s2)*(s2-l) <= 0 then r=l=s2  (80/88) */
    .macro LIMITER
    movsd  80(%rbp), %xmm5
    subsd  %xmm2, %xmm5                 /* r - s2 */
    movsd  %xmm2, %xmm6
    subsd  88(%rbp), %xmm6              /* s2 - l */
    mulsd  %xmm6, %xmm5
    movsd  .Lzero(%rip), %xmm6
    comisd %xmm6, %xmm5
    ja     3f
    movsd  %xmm2, 80(%rbp)
    movsd  %xmm2, 88(%rbp)
3:
    .endm

/* RICOMPUTE sb,eb,ub,fb : E -> eb, U[5] -> ub, F[5] -> fb for state @ sb */
    .macro RICOMPUTE sb, eb, ub, fb
    movsd  \sb(\rbp), %xmm6             /* rho */
    movsd  \sb+8(\rbp), %xmm0           /* u */
    movsd  \sb+16(\rbp), %xmm1          /* v */
    movsd  \sb+24(\rbp), %xmm2          /* w */
    movsd  %xmm0, %xmm3
    mulsd  %xmm0, %xmm3                 /* u^2 */
    movsd  %xmm1, %xmm4
    mulsd  %xmm1, %xmm4                 /* v^2 */
    addsd  %xmm4, %xmm3
    movsd  %xmm2, %xmm4
    mulsd  %xmm2, %xmm4                 /* w^2 */
    addsd  %xmm4, %xmm3                 /* ke */
    movsd  .Lhalf(%rip), %xmm5
    mulsd  %xmm6, %xmm5
    mulsd  %xmm3, %xmm5
    addsd  \sb+48(\rbp), %xmm5          /* E */
    movsd  %xmm5, \eb(\rbp)
    movsd  %xmm6, \ub(\rbp)             /* U0 = rho */
    movsd  %xmm6, %xmm7
    mulsd  %xmm0, %xmm7                 /* rho*u */
    movsd  %xmm7, \ub+8(\rbp)
    movsd  %xmm7, \fb(\rbp)
    mulsd  %xmm0, %xmm7                 /* rho*u^2 */
    addsd  \sb+32(\rbp), %xmm7          /* + p */
    movsd  %xmm7, \fb+8(\rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm1, %xmm7                 /* rho*v */
    movsd  %xmm7, \ub+16(\rbp)
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, \fb+16(\rbp)
    movsd  %xmm6, %xmm7
    mulsd  %xmm2, %xmm7                 /* rho*w */
    movsd  %xmm7, \ub+24(\rbp)
    mulsd  %xmm0, %xmm7
    movsd  %xmm7, \fb+24(\rbp)
    movsd  %xmm5, \ub+32(\rbp)          /* U4 = E */
    addsd  \sb+32(\rbp), %xmm5          /* E+p */
    mulsd  %xmm0, %xmm5
    movsd  %xmm5, \fb+32(\rbp)
    .endm

/* RSPEED sb,cm,cp : u-c -> cm, u+c -> cp */
    .macro RSPEED sb, cm, cp
    movsd  \sb+40(\rbp), %xmm0          /* gamma */
    mulsd  \sb+32(\rbp), %xmm0          /* * p */
    divsd  \sb(\rbp), %xmm0             /* / rho */
    sqrtsd %xmm0, %xmm0
    movsd  \sb+8(\rbp), %xmm1           /* u */
    movsd  %xmm1, %xmm2
    subsd  %xmm0, %xmm2                 /* u-c */
    addsd  %xmm0, %xmm1                 /* u+c */
    movsd  %xmm2, \cm(\rbp)
    movsd  %xmm1, \cp(\rbp)
    .endm

    .macro COPY5 s, d
    movsd  \s(\rbp), %xmm0
    movsd  %xmm0, \d(\rbp)
    movsd  \s+8(\rbp), %xmm0
    movsd  %xmm0, \d+8(\rbp)
    movsd  \s+16(\rbp), %xmm0
    movsd  %xmm0, \d+16(\rbp)
    movsd  \s+24(\rbp), %xmm0
    movsd  %xmm0, \d+24(\rbp)
    movsd  \s+32(\rbp), %xmm0
    movsd  %xmm0, \d+32(\rbp)
    .endm

/* TINYTEST off : if 0 < x < tiny -> zero flux */
    .macro TINYTEST off
    movsd  \off(\rbp), %xmm0
    comisd %xmm10, %xmm0
    jae    8f
    comisd .Lzero(%rip), %xmm0
    jbe    8f
    jmp    .LzeroF
8:
    .endm

/* HLLFACE off : F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]))/(SR-SL) */
    .macro HLLFACE off
    movsd  584(\rbp), %xmm0             /* SR */
    mulsd  400+\off(\rbp), %xmm0        /* SR*FL[v] */
    movsd  576(\rbp), %xmm1             /* SL */
    mulsd  448+\off(\rbp), %xmm1        /* SL*FR[v] */
    subsd  %xmm1, %xmm0
    movsd  584(\rbp), %xmm1
    mulsd  576(\rbp), %xmm1             /* SR*SL */
    movsd  352+\off(\rbp), %xmm2        /* UR[v] */
    subsd  304+\off(\rbp), %xmm2        /* - UL[v] */
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    movsd  584(\rbp), %xmm1
    subsd  576(\rbp), %xmm1             /* SR-SL */
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 496+\off(\rbp)
    .endm

/* HLLCCORE sb,ub,fb : F[v] = F_K[v] + S*(Us_K[v] - U_K[v]) */
    .macro HLLCCORE sb, ub, fb
    movsd  608(\rbp), %xmm3             /* S */
    movsd  %xmm3, %xmm2
    subsd  592(\rbp), %xmm2             /* d = S - qs */
    movsd  %xmm3, %xmm4
    subsd  \sb+8(\rbp), %xmm4           /* S - uK */
    divsd  %xmm2, %xmm4                 /* (S-uK)/d */
    movsd  \sb(\rbp), %xmm5             /* rhoK */
    mulsd  %xmm4, %xmm5                 /* x0 = rhoK*(S-uK)/d */
    movsd  %xmm5, %xmm6
    subsd  \ub(\rbp), %xmm6
    mulsd  %xmm3, %xmm6
    addsd  \fb(\rbp), %xmm6
    movsd  %xmm6, 496(\rbp)             /* F0 */
    movsd  %xmm5, %xmm6
    mulsd  592(\rbp), %xmm6             /* x0*qs */
    movsd  \sb(\rbp), %xmm7
    mulsd  \sb+8(\rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  \fb+8(\rbp), %xmm6
    movsd  %xmm6, 504(\rbp)             /* F1 */
    movsd  %xmm5, %xmm6
    mulsd  \sb+16(\rbp), %xmm6          /* x0*v */
    movsd  \sb(\rbp), %xmm7
    mulsd  \sb+16(\rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  \fb+16(\rbp), %xmm6
    movsd  %xmm6, 512(\rbp)             /* F2 */
    movsd  %xmm5, %xmm6
    mulsd  \sb+24(\rbp), %xmm6          /* x0*w */
    movsd  \sb(\rbp), %xmm7
    mulsd  \sb+24(\rbp), %xmm7
    subsd  %xmm7, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  \fb+24(\rbp), %xmm6
    movsd  %xmm6, 520(\rbp)             /* F3 */
    movsd  \ub+32(\rbp), %xmm5          /* E_K */
    movsd  %xmm3, %xmm6
    subsd  \sb+8(\rbp), %xmm6           /* S-u */
    mulsd  %xmm6, %xmm5
    movsd  600(\rbp), %xmm6             /* ps */
    mulsd  592(\rbp), %xmm6             /* * qs */
    addsd  %xmm6, %xmm5
    movsd  \sb+32(\rbp), %xmm6          /* p */
    mulsd  \sb+8(\rbp), %xmm6           /* * u */
    subsd  %xmm6, %xmm5
    divsd  %xmm2, %xmm5                 /* /d */
    subsd  \ub+32(\rbp), %xmm5
    mulsd  %xmm3, %xmm5
    addsd  \fb+32(\rbp), %xmm5
    movsd  %xmm5, 528(\rbp)             /* F4 */
    .endm

spark_faceflux:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    movsd  %xmm0, %xmm10                /* tiny */
    movsd  %xmm1, %xmm8                 /* smalldens */
    movsd  %xmm2, %xmm9                 /* smallpres */
    movsd  %xmm3, %xmm11                /* cvisc */
    movq   %rdi, %r12                   /* n */
    movq   %rsi, %r13                   /* q */
    movq   %rdx, %r14                   /* shock */
    movq   %rcx, %r15                   /* hybrid */
    movq   %r8,  %rbx                   /* flux */

    movsd  .Lsix(%rip), %xmm14          /* 6.0 */
    movsd  .Lv13(%rip), %xmm15          /* 13.0 */
    divsd  .Lv12(%rip), %xmm15          /* xmm15 = 13/12 */

    subq   $768, %rsp
    movq   %rsp, %rbp                   /* scratch base */

    xorl   %r10d, %r10d                 /* f = 0 */
.Lface:
    leaq   (%r10,%r10,4), %rdi          /* rdi = 5f, flux index */

    /* ---------- cell A = f-1 : flattening ---------- */
    leaq   -2(%r10), %rdx
    FLAT   128

    /* ---------- cell A : right-biased state -> L block ---------- */
    imulq  $56, %r10, %rax
    leaq   56(%rax,%r13), %rdx          /* &s0 = cell f-3, var 0 */
    xorl   %r11d, %r11d
.LkA:
    movq   %r11, %rcx
    shlq   $3, %rcx
    movsd  (%rdx,%rcx), %xmm0           /* s0 */
    movsd  56(%rdx,%rcx), %xmm1         /* s1 */
    movsd  112(%rdx,%rcx), %xmm2        /* s2 */
    movsd  168(%rdx,%rcx), %xmm3        /* s3 */
    movsd  224(%rdx,%rcx), %xmm4        /* s4 */
    WENOBC
    WENO_W .Lw01, .Lw06, .Lw03
    RIGHTC
    BLEND   128, 80
    WENO_W .Lw03, .Lw06, .Lw01
    LEFTC
    BLEND   128, 88
    LIMITER
    movsd  80(%rbp), %xmm5
    movsd  %xmm5, 160(%rbp,%rcx,1)      /* right[f-1] */
    incl   %r11d
    cmpl   $7, %r11d
    jl     .LkA
    movsd  160(%rbp), %xmm5
    maxsd  %xmm8, %xmm5
    movsd  %xmm5, 160(%rbp)             /* rho_L >= smalldens */
    movsd  192(%rbp), %xmm5
    maxsd  %xmm9, %xmm5
    movsd  %xmm5, 192(%rbp)             /* p_L >= smallpres */

    /* ---------- cell B = f : flattening ---------- */
    leaq   -1(%r10), %rdx
    FLAT   136

    /* ---------- cell B : left-biased state -> R block ---------- */
    imulq  $56, %r10, %rax
    leaq   112(%rax,%r13), %rdx         /* &s0 = cell f-2, var 0 */
    xorl   %r11d, %r11d
.LkB:
    movq   %r11, %rcx
    shlq   $3, %rcx
    movsd  (%rdx,%rcx), %xmm0           /* s0 */
    movsd  56(%rdx,%rcx), %xmm1         /* s1 */
    movsd  112(%rdx,%rcx), %xmm2        /* s2 */
    movsd  168(%rdx,%rcx), %xmm3        /* s3 */
    movsd  224(%rdx,%rcx), %xmm4        /* s4 */
    WENOBC
    WENO_W .Lw01, .Lw06, .Lw03
    RIGHTC
    BLEND   136, 80
    WENO_W .Lw03, .Lw06, .Lw01
    LEFTC
    BLEND   136, 88
    LIMITER
    movsd  88(%rbp), %xmm5
    movsd  %xmm5, 224(%rbp,%rcx,1)      /* left[f] */
    incl   %r11d
    cmpl   $7, %r11d
    jl     .LkB
    movsd  224(%rbp), %xmm5
    maxsd  %xmm8, %xmm5
    movsd  %xmm5, 224(%rbp)             /* rho_R >= smalldens */
    movsd  256(%rbp), %xmm5
    maxsd  %xmm9, %xmm5
    movsd  %xmm5, 256(%rbp)             /* p_R >= smallpres */

    /* ---------- Riemann flux ---------- */
    RICOMPUTE 160, 288, 304, 400        /* E_L, U_L, F_L */
    RICOMPUTE 224, 296, 352, 448        /* E_R, U_R, F_R */
    RSPEED 160, 544, 552                /* uL-cL, uL+cL */
    RSPEED 224, 560, 568                /* uR-cR, uR+cR */
    movsd  544(%rbp), %xmm0
    minsd  560(%rbp), %xmm0
    movsd  %xmm0, 576(%rbp)             /* SL */
    movsd  552(%rbp), %xmm0
    maxsd  568(%rbp), %xmm0
    movsd  %xmm0, 584(%rbp)             /* SR */

    TINYTEST 160
    TINYTEST 192
    TINYTEST 224
    TINYTEST 256

    testq  %r15, %r15                   /* hybrid != 0 ? */
    jz     .LcheckSL
    cmpq   $0, (%r14,%r10,8)            /* shock of cell f-1 */
    jne    .Lhll
    cmpq   $0, 8(%r14,%r10,8)           /* shock of cell f */
    jne    .Lhll
.LcheckSL:
    movsd  576(%rbp), %xmm0             /* SL */
    comisd .Lzero(%rip), %xmm0
    jae    .LuseFL                      /* SL >= 0 -> F_L */
    /* HLLC */
    movsd  224(%rbp), %xmm0             /* rhoR */
    mulsd  232(%rbp), %xmm0             /* *uR */
    movsd  584(%rbp), %xmm1             /* SR */
    subsd  232(%rbp), %xmm1             /* SR-uR */
    mulsd  %xmm1, %xmm0
    movsd  160(%rbp), %xmm2             /* rhoL */
    mulsd  168(%rbp), %xmm2             /* *uL */
    movsd  576(%rbp), %xmm3             /* SL */
    subsd  168(%rbp), %xmm3             /* SL-uL */
    mulsd  %xmm3, %xmm2                 /* rhoL*uL*(SL-uL) */
    subsd  %xmm2, %xmm0
    addsd  192(%rbp), %xmm0             /* + pL */
    subsd  256(%rbp), %xmm0             /* - pR */
    movsd  584(%rbp), %xmm4
    subsd  232(%rbp), %xmm4
    mulsd  224(%rbp), %xmm4             /* rhoR*(SR-uR) */
    movsd  576(%rbp), %xmm5
    subsd  168(%rbp), %xmm5
    mulsd  160(%rbp), %xmm5             /* rhoL*(SL-uL) */
    subsd  %xmm5, %xmm4
    divsd  %xmm4, %xmm0                 /* qs */
    movsd  160(%rbp), %xmm6
    mulsd  %xmm5, %xmm6                 /* rhoL*(SL-uL) */
    movsd  %xmm0, %xmm7
    subsd  168(%rbp), %xmm7             /* qs-uL */
    mulsd  %xmm6, %xmm7
    addsd  192(%rbp), %xmm7             /* ps */
    movsd  %xmm0, 592(%rbp)             /* qs */
    movsd  %xmm7, 600(%rbp)             /* ps */
    movsd  .Lzero(%rip), %xmm6
    comisd %xmm6, %xmm0                 /* qs < 0 ? */
    jb     .LtryR
    movsd  576(%rbp), %xmm1             /* S = SL */
    movsd  %xmm1, 608(%rbp)
    HLLCCORE 160, 304, 400
    jmp    .Lvisc
.LtryR:
    movsd  584(%rbp), %xmm1             /* SR */
    comisd .Lzero(%rip), %xmm1
    jb     .LuseFR                      /* SR < 0 -> F_R */
    movsd  %xmm1, 608(%rbp)             /* S = SR */
    HLLCCORE 224, 352, 448
    jmp    .Lvisc
.Lhll:
    movsd  576(%rbp), %xmm0             /* SL */
    comisd .Lzero(%rip), %xmm0
    ja     .LuseFL                      /* SL > 0 -> F_L */
    movsd  584(%rbp), %xmm0             /* SR */
    comisd .Lzero(%rip), %xmm0
    jb     .LuseFR                      /* SR < 0 -> F_R */
    HLLFACE 0
    HLLFACE 8
    HLLFACE 16
    HLLFACE 24
    HLLFACE 32
    jmp    .Lvisc
.LzeroF:
    movq   $0, 496(%rbp)
    movq   $0, 504(%rbp)
    movq   $0, 512(%rbp)
    movq   $0, 520(%rbp)
    movq   $0, 528(%rbp)
    jmp    .Lvisc
.LuseFL:
    COPY5 400, 496
    jmp    .Lvisc
.LuseFR:
    COPY5 448, 496
    /* fall through */

    /* ---------- artificial viscosity ---------- */
.Lvisc:
    imulq  $56, %r10, %rax
    leaq   168(%rax,%r13), %rcx         /* cell A = f-1 base */
    movsd  8(%rcx), %xmm0               /* uA */
    subsd  64(%rcx), %xmm0              /* uA - uB = -(uB-uA) */
    movsd  .Lzero(%rip), %xmm4
    maxsd  %xmm4, %xmm0
    mulsd  %xmm11, %xmm0                /* nu = cvisc*max(-(uB-uA),0) */
    /* mass */
    movsd  (%rcx), %xmm1
    subsd  56(%rcx), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  496(%rbp), %xmm1
    movsd  %xmm1, (%rbx,%rdi,8)
    /* x-momentum */
    movsd  (%rcx), %xmm1
    mulsd  8(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  64(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  504(%rbp), %xmm1
    movsd  %xmm1, 8(%rbx,%rdi,8)
    /* y-momentum */
    movsd  (%rcx), %xmm1
    mulsd  16(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  72(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  512(%rbp), %xmm1
    movsd  %xmm1, 16(%rbx,%rdi,8)
    /* z-momentum */
    movsd  (%rcx), %xmm1
    mulsd  24(%rcx), %xmm1
    movsd  56(%rcx), %xmm2
    mulsd  80(%rcx), %xmm2
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  520(%rbp), %xmm1
    movsd  %xmm1, 24(%rbx,%rdi,8)
    /* energy */
    movsd  8(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  16(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    movsd  24(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm1
    mulsd  .Lhalf(%rip), %xmm1
    mulsd  (%rcx), %xmm1
    addsd  48(%rcx), %xmm1              /* 0.5*rhoA*keA + reA */
    movsd  64(%rcx), %xmm2
    mulsd  %xmm2, %xmm2
    movsd  72(%rcx), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm2
    movsd  80(%rcx), %xmm3
    mulsd  %xmm3, %xmm3
    addsd  %xmm3, %xmm2
    mulsd  .Lhalf(%rip), %xmm2
    mulsd  56(%rcx), %xmm2
    addsd  104(%rcx), %xmm2             /* 0.5*rhoB*keB + reB */
    subsd  %xmm2, %xmm1
    mulsd  %xmm0, %xmm1
    addsd  528(%rbp), %xmm1
    movsd  %xmm1, 32(%rbx,%rdi,8)
    incq   %r10
    cmpq   %r12, %r10
    jle    .Lface

    addq   $776, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size spark_faceflux, .-spark_faceflux
