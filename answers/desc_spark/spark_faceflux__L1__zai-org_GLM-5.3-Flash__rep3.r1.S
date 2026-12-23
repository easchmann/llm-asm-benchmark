/* spark_faceflux — WENO5 face flux with flattening, hybrid HLL/HLLC Riemann
   solver and artificial viscosity.  GNU as, AT&T syntax, x86-64 SysV.      */

    .text
    .p2align 4
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* stack locals (rbp-relative; live between the saved regs and the arrays) */
LN     = -48
LTINY  = -56
LSD    = -64
LSPP   = -72
LCV    = -80
LFLAT  = -88
LSTATE = -96
LFLUX  = -104
LSHOCK = -112
LHYB   = -120

/* one flattening j-term; %r15 = &q[cell j], m kept in %xmm6 */
    .macro FLATJ
    movsd  88(%r15), %xmm0
    subsd -24(%r15), %xmm0
    andpd  C_ABS(%rip), %xmm0          /* d1 = |p[j+1]-p[j-1]|          */
    movsd  144(%r15), %xmm1
    subsd -80(%r15), %xmm1
    andpd  C_ABS(%rip), %xmm1          /* d2 = |p[j+2]-p[j-2]|          */
    movsd  C_1E99(%rip), %xmm2
    maxsd  %xmm1, %xmm2
    movsd  %xmm0, %xmm3
    divsd  %xmm2, %xmm0                /* beta                          */
    movsd  C_085(%rip), %xmm1
    subsd  %xmm0, %xmm1
    movsd  C_085(%rip), %xmm2
    subsd  C_075(%rip), %xmm2
    divsd  %xmm2, %xmm1
    movsd  C_one(%rip), %xmm2
    minsd  %xmm2, %xmm1
    movsd  C_zero(%rip), %xmm2
    maxsd  %xmm2, %xmm1                /* pressure clamped slope        */
    movsd  %xmm1, %xmm4
    movsd  40(%r15), %xmm1             /* gamma[j]                      */
    mulsd  32(%r15), %xmm1             /* gamma[j]*p[j]                 */
    divsd  %xmm1, %xmm3                /* z                             */
    movsd  C_075(%rip), %xmm1
    subsd  %xmm3, %xmm1
    movsd  C_075(%rip), %xmm2
    subsd  C_025(%rip), %xmm2
    divsd  %xmm2, %xmm1
    movsd  C_one(%rip), %xmm2
    minsd  %xmm2, %xmm1                /* min(1, (0.75-z)/(0.75-0.25))  */
    movsd  64(%r15), %xmm2             /* u[j+1]                        */
    comisd -48(%r15), %xmm2            /* u[j+1] vs u[j-1]              */
    jb 2f
    movsd  C_one(%rip), %xmm4          /* else: g = 1                   */
    jmp 3f
2:  maxsd  %xmm1, %xmm4                /* g = max(g, ...)               */
3:  minsd  %xmm4, %xmm6                /* m = min(m, g)                 */
    add $56, %r15
    .endm

/* zero-flux trigger test: x = *(m) must NOT be in (0,tiny) */
    .macro TINYCHECK m
    movsd  \m, %xmm0
    xorpd  %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jna    .Lzeroflux
    comisd LTINY(%rbp), %xmm0
    jb     .Lzeroflux
    .endm

spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, LN(%rbp)                /* n                             */
    mov  %rsi, %r12                    /* q                             */
    mov  %rdx, LSHOCK(%rbp)
    mov  %rcx, LHYB(%rbp)
    mov  %r8,  LFLUX(%rbp)
    movsd %xmm0, LTINY(%rbp)
    movsd %xmm1, LSD(%rbp)
    movsd %xmm2, LSPP(%rbp)
    movsd %xmm3, LCV(%rbp)

    /* stack: flat[n+2] doubles + state[2][7][n+2] doubles, 16-aligned */
    imul $120, %rdi, %rax
    add  $240, %rax
    add  $15,  %rax
    and  $-16, %rax
    add  $128, %rax                    /* room for locals */
    sub  %rax, %rsp
    mov  %rsp, LFLAT(%rbp)
    mov  LN(%rbp), %rcx
    lea  16(%rsp,%rcx,8), %rcx
    mov  %rcx, LSTATE(%rbp)

/* ------------------------------------------------------------------ */
/* phase 1: flattening coefficients for cells -1 .. n                 */
/* ------------------------------------------------------------------ */
    mov  LFLAT(%rbp), %r13
    xor  %rbx, %rbx
    lea  112(%r12), %r15               /* &q[cell c-1], c=-1            */
.Lp1:
    movsd C_one(%rip), %xmm6           /* m = 1                         */
    FLATJ                              /* j = c-1                       */
    FLATJ                              /* j = c                         */
    FLATJ                              /* j = c+1   (r15 now &q[c+2])   */
    movsd %xmm6, (%r13,%rbx,8)
    sub  $112, %r15                    /* back to &q[c] = &q[(c+1)-1]   */
    inc  %rbx
    mov  LN(%rbp), %rax
    lea  2(%rax), %rax
    cmp  %rax, %rbx
    jl   .Lp1

/* ------------------------------------------------------------------ */
/* phase 2: WENO face states for cells -1 .. n                        */
/* state block (112 bytes): right[0..6] at +0..+48, left[0..6] at +56  */
/* ------------------------------------------------------------------ */
    mov  LSTATE(%rbp), %r14
    xor  %rbx, %rbx
.Lp2c:
    imul $56, %rbx, %rcx
    add  %r12, %rcx
    add  $56, %rcx                     /* rcx = &q[cell c-2]            */
    xor  %r15, %r15
.Lp2k:
    /* b1 */
    movsd  56(%rcx,%r15,8), %xmm0
    addsd  56(%rcx,%r15,8), %xmm0      /* 2*s1                          */
    movsd  (%rcx,%r15,8), %xmm1
    subsd  %xmm0, %xmm1
    addsd  112(%rcx,%r15,8), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  112(%rcx,%r15,8), %xmm2
    mulsd  C_3(%rip), %xmm2
    movsd  (%rcx,%r15,8), %xmm3
    movsd  56(%rcx,%r15,8), %xmm4
    mulsd  C_4(%rip), %xmm4
    subsd  %xmm4, %xmm3
    addsd  %xmm2, %xmm3
    mulsd  %xmm3, %xmm3
    movsd  %xmm1, %xmm5
    mulsd  C_1312(%rip), %xmm5
    mulsd  C_025(%rip), %xmm3
    addsd  %xmm3, %xmm5                /* b1                            */
    /* b2 */
    movsd  112(%rcx,%r15,8), %xmm0
    addsd  112(%rcx,%r15,8), %xmm0
    movsd  56(%rcx,%r15,8), %xmm1
    subsd  %xmm0, %xmm1
    addsd  168(%rcx,%r15,8), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  56(%rcx,%r15,8), %xmm2
    subsd  168(%rcx,%r15,8), %xmm2
    mulsd  %xmm2, %xmm2
    movsd  %xmm1, %xmm6
    mulsd  C_1312(%rip), %xmm6
    mulsd  C_025(%rip), %xmm2
    addsd  %xmm2, %xmm6                /* b2                            */
    /* b3 */
    movsd  168(%rcx,%r15,8), %xmm0
    addsd  168(%rcx,%r15,8), %xmm0
    movsd  112(%rcx,%r15,8), %xmm1
    subsd  %xmm0, %xmm1
    addsd  224(%rcx,%r15,8), %xmm1
    mulsd  %xmm1, %xmm1
    movsd  112(%rcx,%r15,8), %xmm2
    mulsd  C_3(%rip), %xmm2
    movsd  168(%rcx,%r15,8), %xmm3
    mulsd  C_4(%rip), %xmm3
    subsd  %xmm3, %xmm2
    addsd  224(%rcx,%r15,8), %xmm2
    mulsd  %xmm2, %xmm2
    movsd  %xmm1, %xmm7
    mulsd  C_1312(%rip), %xmm7
    mulsd  C_025(%rip), %xmm2
    addsd  %xmm2, %xmm7                /* b3                            */
    /* tau */
    movsd  %xmm5, %xmm0
    subsd  %xmm7, %xmm0
    andpd  C_ABS(%rip), %xmm0          /* tau = |b1-b3|                 */
    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd  %xmm5, %xmm1
    addsd  C_1E36(%rip), %xmm1
    movapd %xmm0, %xmm4
    divsd  %xmm1, %xmm4
    movsd  %xmm4, %xmm1
    addsd  C_one(%rip), %xmm1          /* c1                            */
    movsd  %xmm6, %xmm2
    addsd  C_1E36(%rip), %xmm2
    movapd %xmm0, %xmm4
    divsd  %xmm2, %xmm4
    movsd  %xmm4, %xmm2
    addsd  C_one(%rip), %xmm2          /* c2                            */
    movsd  %xmm7, %xmm3
    addsd  C_1E36(%rip), %xmm3
    movapd %xmm0, %xmm4
    divsd  %xmm3, %xmm4
    movsd  %xmm4, %xmm3
    addsd  C_one(%rip), %xmm3          /* c3                            */
    /* right-state polynomials e1,e2,e3 */
    movsd  (%rcx,%r15,8), %xmm4
    mulsd  C_2(%rip), %xmm4
    movsd  56(%rcx,%r15,8), %xmm5
    mulsd  C_7(%rip), %xmm5
    movsd  112(%rcx,%r15,8), %xmm6
    mulsd  C_11(%rip), %xmm6
    subsd  %xmm5, %xmm4
    addsd  %xmm6, %xmm4                /* 2*s0 - 7*s1 + 11*s2           */
    movsd  112(%rcx,%r15,8), %xmm5
    mulsd  C_5(%rip), %xmm5
    subsd  56(%rcx,%r15,8), %xmm5
    movsd  168(%rcx,%r15,8), %xmm6
    addsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5                /* -s1 + 5*s2 + 2*s3             */
    movsd  112(%rcx,%r15,8), %xmm6
    addsd  %xmm6, %xmm6
    movsd  168(%rcx,%r15,8), %xmm7
    mulsd  C_5(%rip), %xmm7
    addsd  %xmm7, %xmm6
    subsd  224(%rcx,%r15,8), %xmm6     /* 2*s2 + 5*s3 - s4              */
    /* right weights  d=(0.1,0.6,0.3) */
    movsd  %xmm1, %xmm8
    mulsd  C_01(%rip), %xmm8
    movsd  %xmm2, %xmm9
    mulsd  C_06(%rip), %xmm9
    movsd  %xmm3, %xmm10
    mulsd  C_03(%rip), %xmm10
    movsd  %xmm8, %xmm11
    addsd  %xmm9, %xmm11
    addsd  %xmm10, %xmm11
    divsd  %xmm11, %xmm8
    divsd  %xmm11, %xmm9
    divsd  %xmm11, %xmm10
    /* right state */
    mulsd  %xmm8, %xmm4
    divsd  C_6(%rip), %xmm4
    mulsd  %xmm9, %xmm5
    divsd  C_6(%rip), %xmm5
    mulsd  %xmm10, %xmm6
    divsd  C_6(%rip), %xmm6
    addsd  %xmm5, %xmm4
    addsd  %xmm6, %xmm4                /* r                             */
    movsd  %xmm4, %xmm11
    /* left weights  d=(0.3,0.6,0.1) */
    movsd  %xmm1, %xmm8
    mulsd  C_03(%rip), %xmm8
    movsd  %xmm2, %xmm9
    mulsd  C_06(%rip), %xmm9
    movsd  %xmm3, %xmm10
    mulsd  C_01(%rip), %xmm10
    movsd  %xmm8, %xmm0
    addsd  %xmm9, %xmm0
    addsd  %xmm10, %xmm0
    divsd  %xmm0, %xmm8
    divsd  %xmm0, %xmm9
    divsd  %xmm0, %xmm10
    /* left-state polynomials f1,f2,f3 */
    movsd  56(%rcx,%r15,8), %xmm4
    mulsd  C_5(%rip), %xmm4
    subsd  (%rcx,%r15,8), %xmm4
    movsd  112(%rcx,%r15,8), %xmm5
    addsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4                /* -s0 + 5*s1 + 2*s2             */
    movsd  56(%rcx,%r15,8), %xmm5
    addsd  %xmm5, %xmm5
    movsd  112(%rcx,%r15,8), %xmm6
    mulsd  C_5(%rip), %xmm6
    addsd  %xmm5, %xmm6
    subsd  168(%rcx,%r15,8), %xmm6     /* 2*s1 + 5*s2 - s3              */
    movsd  112(%rcx,%r15,8), %xmm5
    mulsd  C_11(%rip), %xmm5
    movsd  168(%rcx,%r15,8), %xmm7
    mulsd  C_7(%rip), %xmm7
    subsd  %xmm7, %xmm5
    movsd  224(%rcx,%r15,8), %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm7, %xmm5                /* 11*s2 - 7*s3 + 2*s4           */
    /* left state */
    mulsd  %xmm8, %xmm4
    divsd  C_6(%rip), %xmm4
    mulsd  %xmm9, %xmm6
    divsd  C_6(%rip), %xmm6
    mulsd  %xmm10, %xmm5
    divsd  C_6(%rip), %xmm5
    addsd  %xmm6, %xmm4
    addsd  %xmm5, %xmm4                /* l                             */
    /* flattener blend + TVD limiter */
    movsd  (%r13,%rbx,8), %xmm6        /* flat[c]                       */
    movsd  C_one(%rip), %xmm9
    subsd  %xmm6, %xmm9
    movsd  112(%rcx,%r15,8), %xmm5     /* s2                            */
    movsd  %xmm11, %xmm7
    mulsd  %xmm6, %xmm7
    movsd  %xmm5, %xmm8
    mulsd  %xmm9, %xmm8
    addsd  %xmm8, %xmm7                /* r'                            */
    movsd  %xmm4, %xmm0
    mulsd  %xmm6, %xmm0
    movsd  %xmm5, %xmm10
    mulsd  %xmm9, %xmm10
    addsd  %xmm10, %xmm0               /* l'                            */
    movsd  %xmm7, %xmm1
    subsd  %xmm5, %xmm1
    movsd  %xmm5, %xmm2
    subsd  %xmm0, %xmm2
    mulsd  %xmm2, %xmm1                /* (r-s2)*(s2-l)                 */
    comisd C_zero(%rip), %xmm1
    ja 1f
    movsd  %xmm5, %xmm7
    movsd  %xmm5, %xmm0
1:
    movsd  %xmm7, (%r14,%r15,8)
    movsd  %xmm0, 56(%r14,%r15,8)
    inc %r15
    cmp $7, %r15
    jl .Lp2k
    /* floors on rho and p of both states */
    movsd LSD(%rbp), %xmm0
    movsd LSPP(%rbp), %xmm1
    movsd (%r14), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r14)
    movsd 32(%r14), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%r14)
    movsd 56(%r14), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, 56(%r14)
    movsd 88(%r14), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 88(%r14)
    add  $112, %r14
    inc  %rbx
    mov  LN(%rbp), %rax
    lea  2(%rax), %rax
    cmp  %rax, %rbx
    jl   .Lp2c

/* ------------------------------------------------------------------ */
/* phase 3: Riemann flux + artificial viscosity, faces 0 .. n         */
/* %r14 = state block of face (L block); R = block+56                 */
/* ------------------------------------------------------------------ */
    mov LSTATE(%rbp), %r14
    mov LFLUX(%rbp), %r13
    xor %rbx, %rbx
.Lp3:
    TINYCHECK (%r14)
    TINYCHECK 56(%r14)
    TINYCHECK 32(%r14)
    TINYCHECK 88(%r14)

    /* sound speeds */
    movsd 32(%r14), %xmm0
    mulsd 40(%r14), %xmm0
    divsd (%r14), %xmm0
    sqrtsd %xmm0, %xmm0                /* cL                            */
    movsd 88(%r14), %xmm1
    mulsd 96(%r14), %xmm1
    divsd 56(%r14), %xmm1
    sqrtsd %xmm1, %xmm1                /* cR                            */
    movsd 8(%r14), %xmm8               /* uL                            */
    movsd 64(%r14), %xmm9              /* uR                            */
    movsd %xmm8, %xmm4
    subsd %xmm0, %xmm4
    movsd %xmm9, %xmm5
    subsd %xmm1, %xmm5
    minsd %xmm5, %xmm4                 /* SL                            */
    movsd %xmm8, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm9, %xmm7
    addsd %xmm1, %xmm7
    maxsd %xmm7, %xmm6                 /* SR                            */
    /* energies */
    movsd (%r14), %xmm0
    mulsd C_half(%rip), %xmm0
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    movsd 16(%r14), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd 24(%r14), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm10, %xmm0
    addsd 48(%r14), %xmm0              /* EL                            */
    movsd %xmm0, %xmm12
    movsd 56(%r14), %xmm1
    mulsd C_half(%rip), %xmm1
    movsd %xmm9, %xmm10
    mulsd %xmm9, %xmm10
    movsd 72(%r14), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd 80(%r14), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm10, %xmm1
    addsd 104(%r14), %xmm1             /* ER                            */
    movsd %xmm1, %xmm13

    /* hybrid / shock detection */
    mov LHYB(%rbp), %rax
    test %rax, %rax
    jz .Lnohll
    mov LSHOCK(%rbp), %rcx
    mov (%rcx,%rbx,8), %rax            /* shock[cell f-1]               */
    test %rax, %rax
    jnz .Lhyes
    mov 8(%rcx,%rbx,8), %rax           /* shock[cell f]                 */
    test %rax, %rax
    jz .Lnohll
.Lhyes:
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm4               /* SL > 0 -> F_L                 */
    ja .Lflleft
    comisd %xmm10, %xmm6               /* SR < 0 -> F_R                 */
    jb .LfaceFR
    jmp .Lhll
.Lnohll:
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm4               /* SL >= 0 -> F_L                */
    jae .Lflleft
    /* fall into HLLC */
.Lhllc:
    /* ---- HLLC: star-state quantities ---- */
    movsd %xmm6, %xmm5
    subsd %xmm9, %xmm5                 /* SR-uR                         */
    movsd 56(%r14), %xmm2
    mulsd %xmm5, %xmm2                 /* rhoR*(SR-uR)                  */
    movsd %xmm4, %xmm7
    subsd %xmm8, %xmm7                 /* SL-uL                         */
    movsd (%r14), %xmm3
    mulsd %xmm7, %xmm3                 /* rhoL*(SL-uL)                  */
    subsd %xmm3, %xmm2                 /* denominator                   */
    movsd %xmm6, %xmm10
    subsd %xmm9, %xmm10
    movsd 56(%r14), %xmm11
    mulsd %xmm10, %xmm11
    mulsd %xmm9, %xmm11                /* rhoR*uR*(SR-uR)               */
    movsd (%r14), %xmm12
    mulsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12                /* rhoL*uL*(SL-uL)               */
    subsd %xmm12, %xmm11
    addsd 32(%r14), %xmm11
    subsd 88(%r14), %xmm11             /* numerator                     */
    divsd %xmm2, %xmm11                /* qs                            */
    movsd %xmm11, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm13, %xmm3
    addsd 32(%r14), %xmm3              /* ps                            */
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm11              /* qs >= 0 ?                     */
    jae .LselL
    comisd %xmm10, %xmm6               /* SR >= 0 ?                     */
    jae .LselR
.LfaceFR:                              /* F = F_R (xmm1 = ER)           */
    movsd %xmm1, %xmm5
    addsd 88(%r14), %xmm5
    mulsd %xmm9, %xmm5
    movsd %xmm5, 32(%r13)
    movsd 56(%r14), %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r13)
    movsd 56(%r14), %xmm1
    mulsd %xmm9, %xmm1
    mulsd %xmm9, %xmm1
    addsd 88(%r14), %xmm1
    movsd %xmm1, 8(%r13)
    movsd 56(%r14), %xmm2
    mulsd %xmm9, %xmm2
    mulsd 72(%r14), %xmm2
    movsd %xmm2, 16(%r13)
    movsd 56(%r14), %xmm3
    mulsd %xmm9, %xmm3
    mulsd 80(%r14), %xmm3
    movsd %xmm3, 24(%r13)
    jmp .Lvisc
.LselL:
    mov %r14, %r15
    jmp .Lustail
.LselR:
    lea 56(%r14), %r15
    movsd %xmm6, %xmm4                 /* S = SR                        */
.Lustail:
    /* %xmm4 = S, %xmm11 = qs, %xmm3 = ps, %r15 = chosen state */
    movsd %xmm4, %xmm5
    subsd %xmm11, %xmm5                /* d = S - qs                    */
    movsd %xmm4, %xmm6
    subsd 8(%r15), %xmm6               /* S - uK                        */
    movsd (%r15), %xmm0
    mulsd %xmm6, %xmm0
    divsd %xmm5, %xmm0                 /* t1 = rho*(S-u)/d              */
    /* E_K */
    movsd 8(%r15), %xmm7
    mulsd %xmm7, %xmm7
    movsd 16(%r15), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm7
    movsd 24(%r15), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm7
    movsd (%r15), %xmm10
    mulsd C_half(%rip), %xmm10
    mulsd %xmm7, %xmm10
    addsd 48(%r15), %xmm10             /* EK                            */
    /* mass */
    movsd %xmm0, %xmm13
    subsd (%r15), %xmm13
    mulsd %xmm4, %xmm13
    movsd (%r15), %xmm7
    mulsd 8(%r15), %xmm7
    addsd %xmm7, %xmm13
    movsd %xmm13, (%r13)
    /* x-momentum */
    movsd %xmm0, %xmm7
    mulsd %xmm11, %xmm7                /* t1*qs                         */
    movsd (%r15), %xmm13
    mulsd 8(%r15), %xmm13              /* rho*u                         */
    subsd %xmm13, %xmm7
    mulsd %xmm4, %xmm7
    movsd (%r15), %xmm13
    mulsd 8(%r15), %xmm13
    mulsd 8(%r15), %xmm13
    addsd 32(%r15), %xmm13
    addsd %xmm13, %xmm7
    movsd %xmm7, 8(%r13)
    /* y-momentum */
    movsd 16(%r15), %xmm7
    mulsd %xmm0, %xmm7
    movsd (%r15), %xmm13
    mulsd 16(%r15), %xmm13
    subsd %xmm13, %xmm7
    mulsd %xmm4, %xmm7
    movsd (%r15), %xmm13
    mulsd 8(%r15), %xmm13
    mulsd 16(%r15), %xmm13
    addsd %xmm13, %xmm7
    movsd %xmm7, 16(%r13)
    /* z-momentum */
    movsd 24(%r15), %xmm7
    mulsd %xmm0, %xmm7
    movsd (%r15), %xmm13
    mulsd 24(%r15), %xmm13
    subsd %xmm13, %xmm7
    mulsd %xmm4, %xmm7
    movsd (%r15), %xmm13
    mulsd 8(%r15), %xmm13
    mulsd 24(%r15), %xmm13
    addsd %xmm13, %xmm7
    movsd %xmm7, 24(%r13)
    /* energy */
    movsd %xmm10, %xmm7
    mulsd %xmm6, %xmm7
    divsd %xmm5, %xmm7                 /* E*(S-u)/d                     */
    movsd %xmm3, %xmm13
    mulsd %xmm11, %xmm13               /* ps*qs                         */
    movsd 32(%r15), %xmm14
    mulsd 8(%r15), %xmm14              /* p*u                           */
    subsd %xmm14, %xmm13
    divsd %xmm5, %xmm13
    addsd %xmm13, %xmm7                /* Us4                           */
    subsd %xmm10, %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm10, %xmm14
    addsd 32(%r15), %xmm14
    mulsd 8(%r15), %xmm14              /* (E+p)*u                       */
    addsd %xmm14, %xmm7
    movsd %xmm7, 32(%r13)
    jmp .Lvisc

.Lflleft:                              /* F = F_L  (%xmm0 = EL)         */
    movsd %xmm0, %xmm5
    addsd 32(%r14), %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm5, 32(%r13)
    movsd (%r14), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%r13)
    movsd (%r14), %xmm1
    mulsd %xmm8, %xmm1
    mulsd %xmm8, %xmm1
    addsd 32(%r14), %xmm1
    movsd %xmm1, 8(%r13)
    movsd (%r14), %xmm2
    mulsd %xmm8, %xmm2
    mulsd 16(%r14), %xmm2
    movsd %xmm2, 16(%r13)
    movsd (%r14), %xmm3
    mulsd %xmm8, %xmm3
    mulsd 24(%r14), %xmm3
    movsd %xmm3, 24(%r13)
    jmp .Lvisc

.Lhll:                                 /* %xmm12 = EL, %xmm13 = ER      */
    movsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5                 /* SR*SL                         */
    /* mass */
    movsd (%r14), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm6, %xmm0
    movsd 56(%r14), %xmm1
    mulsd %xmm9, %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%r14), %xmm1
    subsd (%r14), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm4, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13)
    /* x-momentum */
    movsd (%r14), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0
    addsd 32(%r14), %xmm0
    mulsd %xmm6, %xmm0
    movsd 56(%r14), %xmm1
    mulsd %xmm9, %xmm1
    mulsd %xmm9, %xmm1
    addsd 88(%r14), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%r14), %xmm1
    mulsd %xmm9, %xmm1
    movsd (%r14), %xmm2
    mulsd %xmm8, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm4, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%r13)
    /* y-momentum */
    movsd (%r14), %xmm0
    mulsd %xmm8, %xmm0
    mulsd 16(%r14), %xmm0
    mulsd %xmm6, %xmm0
    movsd 56(%r14), %xmm1
    mulsd %xmm9, %xmm1
    mulsd 72(%r14), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%r14), %xmm1
    mulsd 72(%r14), %xmm1
    movsd (%r14), %xmm2
    mulsd 16(%r14), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm4, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%r13)
    /* z-momentum */
    movsd (%r14), %xmm0
    mulsd %xmm8, %xmm0
    mulsd 24(%r14), %xmm0
    mulsd %xmm6, %xmm0
    movsd 56(%r14), %xmm1
    mulsd %xmm9, %xmm1
    mulsd 80(%r14), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%r14), %xmm1
    mulsd 80(%r14), %xmm1
    movsd (%r14), %xmm2
    mulsd 24(%r14), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm4, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%r13)
    /* energy */
    movsd %xmm12, %xmm2
    addsd 32(%r14), %xmm2
    mulsd %xmm8, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm13, %xmm3
    addsd 88(%r14), %xmm3
    mulsd %xmm9, %xmm3
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm13, %xmm0
    subsd %xmm12, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm6, %xmm0
    subsd %xmm4, %xmm0
    divsd %xmm0, %xmm2
    movsd %xmm2, 32(%r13)
    jmp .Lvisc

.Lzeroflux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r13)
    movsd %xmm0, 8(%r13)
    movsd %xmm0, 16(%r13)
    movsd %xmm0, 24(%r13)
    movsd %xmm0, 32(%r13)
.Lvisc:
    /* artificial viscosity, A = cell f-1, B = cell f */
    mov %rbx, %rax
    shl $3, %rax
    sub %rbx, %rax                     /* 7*f                           */
    lea 168(%r12,%rax,8), %r10         /* &q[cell f-1]                  */
    lea 224(%r12,%rax,8), %r11         /* &q[cell f]                    */
    movsd 8(%r10), %xmm0
    subsd 8(%r11), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd LCV(%rbp), %xmm0             /* nu                            */
    /* mass */
    movsd (%r10), %xmm2
    subsd (%r11), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%r13), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r13)
    /* x-momentum */
    movsd (%r10), %xmm2
    mulsd 8(%r10), %xmm2
    movsd (%r11), %xmm3
    mulsd 8(%r11), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd 8(%r13), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%r13)
    /* y-momentum */
    movsd (%r10), %xmm2
    mulsd 16(%r10), %xmm2
    movsd (%r11), %xmm3
    mulsd 16(%r11), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd 16(%r13), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%r13)
    /* z-momentum */
    movsd (%r10), %xmm2
    mulsd 24(%r10), %xmm2
    movsd (%r11), %xmm3
    mulsd 24(%r11), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd 24(%r13), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%r13)
    /* energy */
    movsd 8(%r10), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%r10), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd 24(%r10), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd (%r10), %xmm4
    mulsd C_half(%rip), %xmm4
    mulsd %xmm2, %xmm4
    addsd 48(%r10), %xmm4
    movsd 8(%r11), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%r11), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm2
    movsd 24(%r11), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm2
    movsd (%r11), %xmm5
    mulsd C_half(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd 48(%r11), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    movsd 32(%r13), %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, 32(%r13)

    add $112, %r14
    add $40, %r13
    inc %rbx
    mov LN(%rbp), %rax
    lea 1(%rax), %rax
    cmp %rax, %rbx
    jl .Lp3

    mov LN(%rbp), %rax
    imul $120, %rax, %rax
    add  $240, %rax
    add  $15,  %rax
    and  $-16, %rax
    add  $128, %rax
    add  %rax, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
C_ABS:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
C_one:
    .double 1.0
C_zero:
    .double 0.0
C_half:
    .double 0.5
C_025:
    .double 0.25
C_1312:
    .double 1.0833333333333333        /* 13/12 */
C_6:
    .double 6.0
C_2:
    .double 2.0
C_3:
    .double 3.0
C_4:
    .double 4.0
C_5:
    .double 5.0
C_7:
    .double 7.0
C_11:
    .double 11.0
C_01:
    .double 0.1
C_06:
    .double 0.6
C_03:
    .double 0.3
C_085:
    .double 0.85
C_075:
    .double 0.75
C_1E99:
    .double 1e-99
C_1E36:
    .double 1e-36
