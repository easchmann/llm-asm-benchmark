# spark_shockdetect: flame shock detection kernel
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Per cell i (0 <= i < n), over ii in {i-1, i, i+1} (guard cells included in q):
#   p     = Q(ii, PRES)
#   c     = sqrt(GAMC(ii) * PRES(ii) / max(DENS(ii), tiny))
#   minp  = min over ii of p,    minc = min over ii of c
#   divv  = 0.5 * (VELX(i+1) - VELX(i-1))
#   gradp = |0.5 * (PRES(i+1) - PRES(i-1))|
#   shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
#
# Cell base address of cell j is q + 56*(j+1); with r10 = q + 56*i
# (base of cell i-1), the three cells i-1, i, i+1 are at r10, r10+56, r10+112.
# In-cell double offsets: DENS=0, VELX=8, VELY=16, VELZ=24, PRES=32, GAMC=40, RHOE=48.

    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    movq    %rdi, %r9               /* r9 = n                       */
    movq    %rsi, %r10              /* r10 = q (base of cell i-1)   */
    movq    %rdx, %rcx              /* rcx = shock                  */
    xorl    %r8d, %r8d              /* r8 = i = 0                   */
    movsd   .Lc_dblmax(%rip), %xmm1 /* xmm1 = DBL_MAX               */
    movsd   .Lc_half(%rip), %xmm2   /* xmm2 = 0.5                   */
    movsd   .Lc_negtenth(%rip), %xmm3 /* xmm3 = -0.1                */
    /* xmm0 = tiny (kept live throughout) */

.Louter:
    movapd  %xmm1, %xmm4            /* xmm4 = minp = DBL_MAX        */
    movapd  %xmm1, %xmm5            /* xmm5 = minc = DBL_MAX        */
    movq    %r10, %r11              /* r11 = address of cell ii     */
    movl    $3, %edx                /* 3 neighbour cells            */

.Linner:
    movsd   (%r11), %xmm6           /* rho = Q(ii, DENS)            */
    maxsd   %xmm0, %xmm6            /* rho > tiny ? rho : tiny      */
    movsd   32(%r11), %xmm8         /* p = Q(ii, PRES)              */
    movsd   40(%r11), %xmm7         /* gamma = Q(ii, GAMC)          */
    mulsd   %xmm8, %xmm7            /* gamma * p                    */
    divsd   %xmm6, %xmm7            /* / max(rho, tiny)             */
    sqrtsd  %xmm7, %xmm7            /* c                            */
    minsd   %xmm7, %xmm5            /* minc = minc < c ? minc : c   */
    minsd   %xmm8, %xmm4            /* minp = minp < p ? minp : p   */
    addq    $56, %r11
    decl    %edx
    jne     .Linner

    /* divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX)) */
    movsd   120(%r10), %xmm6        /* VELX of cell i+1 (112 + 8)   */
    subsd   8(%r10), %xmm6          /* - VELX of cell i-1           */
    mulsd   %xmm2, %xmm6            /* * 0.5  -> divv               */

    /* gradp = |0.5 * (Q(i+1, PRES) - Q(i-1, PRES))| */
    movsd   144(%r10), %xmm7        /* PRES of cell i+1 (112 + 32)  */
    subsd   32(%r10), %xmm7         /* - PRES of cell i-1           */
    andpd   .Lc_abs(%rip), %xmm7    /* |dp| (0.5*|x| == |0.5*x|)    */
    mulsd   %xmm2, %xmm7            /* gradp                        */

    /* condition 1: gradp >= 0.5 * minp */
    mulsd   %xmm2, %xmm4            /* 0.5 * minp                   */
    comisd  %xmm4, %xmm7
    setae   %al                     /* al = gradp >= 0.5*minp       */

    /* condition 2: -(0.1 * minc) >= divv */
    mulsd   %xmm3, %xmm5            /* -0.1 * minc                  */
    comisd  %xmm6, %xmm5            /* compare with divv            */
    setae   %dl
    andb    %dl, %al
    movzbq  %al, %rax
    movq    %rax, (%rcx)            /* shock[i] = result            */

    addq    $56, %r10
    addq    $8, %rcx
    addq    $1, %r8
    cmpq    %r9, %r8
    jl      .Louter
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lc_dblmax:   .quad 0x7fefffffffffffff      /* DBL_MAX            */
.Lc_half:     .quad 0x3fe0000000000000      /* 0.5                */
.Lc_negtenth: .quad 0xbfb999999999999a      /* -0.1               */
.Lc_abs:      .quad 0x7fffffffffffffff      /* abs mask (2 lanes) */
              .quad 0x7fffffffffffffff
