# spark_faceflux - x86-64, GNU assembler, AT&T syntax, System V ABI
# Uses only SSE2 scalar double instructions.

    .text
    .p2align 4
    .globl spark_faceflux
    .type  spark_faceflux, @function

    .section .rodata
    .p2align 4
LCABM:    .quad 0x7fffffffffffffff       # |x| mask
          .quad 0x7fffffffffffffff
LCSGM:    .quad 0x8000000000000000       # sign flip mask
          .quad 0x8000000000000000
LCON1:    .double 1.0
LCHALF:   .double 0.5
LCQUART:  .double 0.25
LCTHREE:  .double 3.0
LCFOUR:   .double 4.0
LCFIVE:   .double 5.0
LCSIX:    .double 6.0
LCSEVEN:  .double 7.0
LCELEVEN: .double 11.0
LC13_12:  .double 1.0833333333333333     # 13/12
LC01:     .double 0.1
LC06:     .double 0.6
LC03:     .double 0.3
LCP085:   .double 0.85
LCP075:   .double 0.75
LCE36:    .double 1.0e-36
LCE99:    .double 1.0e-99

    .text

# CE ptr, u : %xmm6 = 0.5*rho*(u^2+v^2+w^2) + e   (uses %xmm6,%xmm7,%xmm8)
.macro CE ptr, u
    movsd    (\ptr), %xmm6
    movsd    LCHALF(%rip), %xmm7
    mulsd    %xmm7, %xmm6               # 0.5*rho
    movsd    \u, %xmm7
    mulsd    %xmm7, %xmm7               # u^2
    movsd    16(\ptr), %xmm8
    mulsd    %xmm8, %xmm8               # v^2
    addsd    %xmm8, %xmm7
    movsd    24(\ptr), %xmm8
    mulsd    %xmm8, %xmm8               # w^2
    addsd    %xmm8, %xmm7
    mulsd    %xmm7, %xmm6               # 0.5*rho*(...)
    addsd    48(\ptr), %xmm6            # + e
.endm

# PFLUX ptr, u : store physical flux (5 doubles) at (%r11)...32(%r11)
.macro PFLUX ptr, u
    CE       \ptr, \u
    movsd    (\ptr), %xmm7
    mulsd    8(\ptr), %xmm7             # rho*u
    movsd    %xmm7, (%r11)
    mulsd    \u, %xmm7                  # rho*u*u
    addsd    32(\ptr), %xmm7            # + p
    movsd    %xmm7, 8(%r11)
    movsd    (\ptr), %xmm7
    mulsd    8(\ptr), %xmm7
    mulsd    16(\ptr), %xmm7            # rho*u*v
    movsd    %xmm7, 16(%r11)
    movsd    (\ptr), %xmm7
    mulsd    8(\ptr), %xmm7
    mulsd    24(\ptr), %xmm7            # rho*u*w
    movsd    %xmm7, 24(%r11)
    movapd   %xmm6, %xmm7
    addsd    32(\ptr), %xmm7            # E+p
    mulsd    \u, %xmm7
    movsd    %xmm7, 32(%r11)
.endm

# SV ptr, u, foff, uoff : F(0..4) -> rbx+foff, U(0..4) -> rbx+uoff
.macro SV ptr, u, foff, uoff
    CE       \ptr, \u
    movsd    (\ptr), %xmm7
    mulsd    8(\ptr), %xmm7             # rho*u
    movsd    %xmm7, \foff(%rbx)         # F0
    movsd    %xmm7, 8+\uoff(%rbx)       # U1
    movsd    (\ptr), %xmm10
    movsd    %xmm10, \uoff(%rbx)        # U0
    mulsd    \u, %xmm7
    addsd    32(\ptr), %xmm7
    movsd    %xmm7, 8+\foff(%rbx)       # F1
    movsd    (\ptr), %xmm7
    mulsd    8(\ptr), %xmm7
    mulsd    16(\ptr), %xmm7
    movsd    %xmm7, 16+\foff(%rbx)      # F2
    movsd    (\ptr), %xmm10
    mulsd    16(\ptr), %xmm10
    movsd    %xmm10, 16+\uoff(%rbx)     # U2
    movsd    (\ptr), %xmm7
    mulsd    8(\ptr), %xmm7
    mulsd    24(\ptr), %xmm7
    movsd    %xmm7, 24+\foff(%rbx)      # F3
    movsd    (\ptr), %xmm10
    mulsd    24(\ptr), %xmm10
    movsd    %xmm10, 24+\uoff(%rbx)     # U3
    movapd   %xmm6, %xmm7
    addsd    32(\ptr), %xmm7
    mulsd    \u, %xmm7
    movsd    %xmm7, 32+\foff(%rbx)      # F4
    movsd    %xmm6, 32+\uoff(%rbx)      # U4
.endm

# STAR ptr, u, S, qs, ps : star-state flux at (%r11)...32(%r11)
# preserves %xmm7 (qs) and %xmm8 (ps)
.macro STAR ptr, u, S, qsV, psV
    movsd    (\ptr), %xmm6
    movsd    LCHALF(%rip), %xmm11
    mulsd    %xmm11, %xmm6              # 0.5*rho
    movsd    \u, %xmm11
    mulsd    %xmm11, %xmm11
    movsd    16(\ptr), %xmm12
    mulsd    %xmm12, %xmm12
    addsd    %xmm12, %xmm11
    movsd    24(\ptr), %xmm12
    mulsd    %xmm12, %xmm12
    addsd    %xmm12, %xmm11
    mulsd    %xmm11, %xmm6
    addsd    48(\ptr), %xmm6            # E
    movsd    \S, %xmm9
    subsd    \u, %xmm9                  # S - u
    movsd    \S, %xmm13
    subsd    \qsV, %xmm13               # S - qs
    divsd    %xmm13, %xmm9              # r
    movsd    (\ptr), %xmm10
    mulsd    8(\ptr), %xmm10            # rho*u
    movsd    (\ptr), %xmm14
    mulsd    %xmm9, %xmm14              # rho*r
    movapd   %xmm14, %xmm15
    subsd    %xmm10, %xmm15
    mulsd    \S, %xmm15
    addsd    %xmm10, %xmm15
    movsd    %xmm15, (%r11)             # flux0
    movapd   %xmm14, %xmm15
    mulsd    \qsV, %xmm15               # rho*r*qs
    subsd    %xmm10, %xmm15
    mulsd    \S, %xmm15
    movapd   %xmm10, %xmm14
    mulsd    \u, %xmm14
    addsd    32(\ptr), %xmm14
    addsd    %xmm15, %xmm14
    movsd    %xmm14, 8(%r11)            # flux1
    movsd    (\ptr), %xmm13
    mulsd    16(\ptr), %xmm13           # rho*v
    movapd   %xmm13, %xmm15
    mulsd    %xmm9, %xmm15
    subsd    %xmm13, %xmm15
    mulsd    \S, %xmm15
    movapd   %xmm10, %xmm14
    mulsd    16(\ptr), %xmm14
    addsd    %xmm15, %xmm14
    movsd    %xmm14, 16(%r11)           # flux2
    movsd    (\ptr), %xmm13
    mulsd    24(\ptr), %xmm13           # rho*w
    movapd   %xmm13, %xmm15
    mulsd    %xmm9, %xmm15
    subsd    %xmm13, %xmm15
    mulsd    \S, %xmm15
    movapd   %xmm10, %xmm14
    mulsd    24(\ptr), %xmm14
    addsd    %xmm15, %xmm14
    movsd    %xmm14, 24(%r11)           # flux3
    movapd   %xmm6, %xmm13
    mulsd    %xmm9, %xmm13              # E*r
    movapd   \psV, %xmm14
    mulsd    \qsV, %xmm14               # ps*qs
    movapd   \u, %xmm15
    mulsd    32(\ptr), %xmm15           # p*u
    subsd    %xmm15, %xmm14
    movapd   \S, %xmm15
    subsd    \qsV, %xmm15               # S-qs
    divsd    %xmm15, %xmm14
    addsd    %xmm14, %xmm13             # star4
    subsd    %xmm6, %xmm13
    mulsd    \S, %xmm13
    movapd   %xmm6, %xmm14
    addsd    32(\ptr), %xmm14
    mulsd    \u, %xmm14
    addsd    %xmm13, %xmm14
    movsd    %xmm14, 32(%r11)           # flux4
.endm

# UV ptr, uoff : conserved cell vector (5 doubles) at rbx+uoff
.macro UV ptr, uoff
    movsd    (\ptr), %xmm1
    movsd    %xmm1, \uoff(%rbx)         # rho
    movsd    (\ptr), %xmm2
    mulsd    8(\ptr), %xmm2
    movsd    %xmm2, 8+\uoff(%rbx)       # rho*u
    movsd    (\ptr), %xmm2
    mulsd    16(\ptr), %xmm2
    movsd    %xmm2, 16+\uoff(%rbx)      # rho*v
    movsd    (\ptr), %xmm2
    mulsd    24(\ptr), %xmm2
    movsd    %xmm2, 24+\uoff(%rbx)      # rho*w
    movsd    (\ptr), %xmm6
    movsd    LCHALF(%rip), %xmm7
    mulsd    %xmm7, %xmm6
    movsd    8(\ptr), %xmm7
    mulsd    %xmm7, %xmm7
    movsd    16(\ptr), %xmm8
    mulsd    %xmm8, %xmm8
    addsd    %xmm8, %xmm7
    movsd    24(\ptr), %xmm8
    mulsd    %xmm8, %xmm8
    addsd    %xmm8, %xmm7
    mulsd    %xmm7, %xmm6
    addsd    48(\ptr), %xmm6
    movsd    %xmm6, 32+\uoff(%rbx)      # E
.endm

spark_faceflux:
    push     %rbp
    mov      %rsp, %rbp
    push     %rbx
    push     %r12
    push     %r13
    push     %r14
    push     %r15
    sub      $48, %rsp                  # spill area [rbp-88, rbp-40)
    movsd    %xmm0, -72(%rbp)           # tiny
    movsd    %xmm1, -64(%rbp)           # smalldens
    movsd    %xmm2, -56(%rbp)           # smallpres
    movsd    %xmm3, -48(%rbp)           # cvisc
    movsd    LCP085(%rip), %xmm4
    movsd    LCP075(%rip), %xmm5
    subsd    %xmm5, %xmm4               # 0.85 - 0.75
    movsd    %xmm4, -80(%rbp)
    mov      %rdi, %rax
    add      $2, %rax
    imul     $120, %rax, %rax           # 120*(n+2) bytes of per-cell data
    add      $272, %rax                 # + scratch
    add      $15, %rax
    and      $-16, %rax
    sub      %rax, %rsp
    mov      %rsp, %rbx                 # buffer base
    imul     $56, %rdi, %r12
    add      $112, %r12                 # %r12 = 56*(n+2)
    lea      2(%rdi), %r14              # %r14 = n+2

# --------------------------- STEP 1: flattening ------------------------------
# buffer: Rst at rbx+272+56t, Lst at rbx+272+r12+56t, coef at rbx+272+2*r12+8t
    xor      %r15, %r15                 # t = 0  (cell c = t-1)
.Lflatt:
    mov      %r15, %r13
    dec      %r13                       # J = t-1 (t-index of j)
    xor      %r9, %r9                   # k = 0
.Lflj:
    imul     $56, %r13, %rax
    add      $168, %rax
    add      %rsi, %rax                 # &q[7*(j+4)]
    movsd    64(%rax), %xmm0            # u(j+1)
    movsd    -48(%rax), %xmm1           # u(j-1)
    comisd   %xmm0, %xmm1               # compare u(j-1) with u(j+1)
    jbe      .Lflatone                  # u(j-1) <= u(j+1): expanding -> value 1
                                        # (flattening applies when u(j+1) < u(j-1))
    movsd    88(%rax), %xmm2            # p(j+1)
    movsd    -24(%rax), %xmm3           # p(j-1)
    subsd    %xmm3, %xmm2
    andpd    LCABM(%rip), %xmm2         # d = |p(j+1)-p(j-1)|
    movsd    40(%rax), %xmm3            # gamma_j
    mulsd    32(%rax), %xmm3            # gamma_j*p_j
    movapd   %xmm2, %xmm5
    divsd    %xmm3, %xmm5               # z
    movsd    144(%rax), %xmm3           # p(j+2)
    movsd    -80(%rax), %xmm4           # p(j-2)
    subsd    %xmm4, %xmm3
    andpd    LCABM(%rip), %xmm3
    movsd    LCE99(%rip), %xmm4
    maxsd    %xmm4, %xmm3               # max(|dp|, 1e-99)
    divsd    %xmm3, %xmm2               # beta
    movsd    LCP085(%rip), %xmm3
    subsd    %xmm2, %xmm3               # 0.85 - beta
    divsd    -80(%rbp), %xmm3           # /(0.85-0.75)
    movsd    LCON1(%rip), %xmm4
    minsd    %xmm4, %xmm3
    pxor     %xmm4, %xmm4
    maxsd    %xmm4, %xmm3               # a clamped to [0,1]
    movsd    LCP075(%rip), %xmm4
    subsd    %xmm5, %xmm4               # 0.75 - z
    movsd    LCHALF(%rip), %xmm5
    divsd    %xmm5, %xmm4               # /(0.75-0.25)
    movsd    LCON1(%rip), %xmm5
    minsd    %xmm5, %xmm4               # b capped at 1
    maxsd    %xmm4, %xmm3               # val = max(a,b)
    jmp      .Lflatupd
.Lflatone:
    movsd    LCON1(%rip), %xmm3
.Lflatupd:
    test     %r9, %r9
    jnz      .Lflatminu
    movapd   %xmm3, %xmm15
    jmp      .Lflatnext
.Lflatminu:
    minsd    %xmm3, %xmm15
.Lflatnext:
    inc      %r9
    inc      %r13
    cmp      $2, %r9
    jb       .Lflj
    lea      272(%rbx,%r12,2), %rax
    movsd    %xmm15, (%rax,%r15,8)      # coef[t]
    inc      %r15
    cmp      %r14, %r15
    jb       .Lflatt

# ------------------------ STEP 2: reconstruction -----------------------------
    lea      272(%rbx), %r10            # Rst base (t=0)
    lea      (%r10,%r12), %r11          # Lst base (t=0)
    lea      56(%rsi), %rax             # &q[7*1] = s0 of cell c-2 at t=0
    lea      272(%rbx,%r12,2), %r13     # coef base
    xor      %r15, %r15
.Lrec:
    movsd    (%r13,%r15,8), %xmm0       # load coefficient of cell c
    movsd    %xmm0, -88(%rbp)
    xor      %r9, %r9                   # v = 0
.Lrecv:
    movsd    (%rax,%r9,8), %xmm0        # s0
    movsd    56(%rax,%r9,8), %xmm1      # s1
    movsd    112(%rax,%r9,8), %xmm2     # s2
    movsd    168(%rax,%r9,8), %xmm3     # s3
    movsd    224(%rax,%r9,8), %xmm4     # s4
    # b1
    movapd   %xmm1, %xmm5
    addsd    %xmm5, %xmm5               # 2*s1
    movapd   %xmm0, %xmm6
    subsd    %xmm5, %xmm6
    addsd    %xmm2, %xmm6               # d1
    movsd    LCFOUR(%rip), %xmm7
    mulsd    %xmm1, %xmm7               # 4*s1
    movsd    LCTHREE(%rip), %xmm8
    mulsd    %xmm2, %xmm8               # 3*s2
    movapd   %xmm0, %xmm9
    subsd    %xmm7, %xmm9
    addsd    %xmm8, %xmm9               # a1
    mulsd    %xmm6, %xmm6
    mulsd    %xmm9, %xmm9
    movsd    LC13_12(%rip), %xmm10
    mulsd    %xmm10, %xmm6
    movsd    LCQUART(%rip), %xmm10
    mulsd    %xmm10, %xmm9
    addsd    %xmm9, %xmm6               # b1
    # b2
    movapd   %xmm2, %xmm5
    addsd    %xmm5, %xmm5               # 2*s2
    movapd   %xmm1, %xmm7
    subsd    %xmm5, %xmm7
    addsd    %xmm3, %xmm7               # d2
    movapd   %xmm1, %xmm8
    subsd    %xmm3, %xmm8               # a2
    mulsd    %xmm7, %xmm7
    mulsd    %xmm8, %xmm8
    movsd    LC13_12(%rip), %xmm10
    mulsd    %xmm10, %xmm7
    movsd    LCQUART(%rip), %xmm10
    mulsd    %xmm10, %xmm8
    addsd    %xmm8, %xmm7               # b2
    # b3
    movapd   %xmm3, %xmm5
    addsd    %xmm5, %xmm5               # 2*s3
    movapd   %xmm2, %xmm8
    subsd    %xmm5, %xmm8
    addsd    %xmm4, %xmm8               # d3
    movsd    LCTHREE(%rip), %xmm9
    mulsd    %xmm2, %xmm9               # 3*s2
    movsd    LCFOUR(%rip), %xmm10
    mulsd    %xmm3, %xmm10              # 4*s3
    subsd    %xmm10, %xmm9
    addsd    %xmm4, %xmm9               # a3
    mulsd    %xmm8, %xmm8
    mulsd    %xmm9, %xmm9
    movsd    LC13_12(%rip), %xmm10
    mulsd    %xmm10, %xmm8
    movsd    LCQUART(%rip), %xmm10
    mulsd    %xmm10, %xmm9
    addsd    %xmm9, %xmm8               # b3
    # tau and c1..c3
    movapd   %xmm6, %xmm9
    subsd    %xmm8, %xmm9
    andpd    LCABM(%rip), %xmm9         # tau
    movapd   %xmm6, %xmm10
    addsd    LCE36(%rip), %xmm10
    movapd   %xmm9, %xmm11
    divsd    %xmm10, %xmm11
    movsd    LCON1(%rip), %xmm10
    addsd    %xmm10, %xmm11             # c1
    movapd   %xmm7, %xmm10
    addsd    LCE36(%rip), %xmm10
    movapd   %xmm9, %xmm12
    divsd    %xmm10, %xmm12
    movsd    LCON1(%rip), %xmm10
    addsd    %xmm10, %xmm12             # c2
    movapd   %xmm8, %xmm10
    addsd    LCE36(%rip), %xmm10
    movapd   %xmm9, %xmm13
    divsd    %xmm10, %xmm13
    movsd    LCON1(%rip), %xmm10
    addsd    %xmm10, %xmm13             # c3
    # right-face weights (0.1,0.6,0.3)
    movapd   %xmm11, %xmm5
    movsd    LC01(%rip), %xmm10
    mulsd    %xmm10, %xmm5
    movapd   %xmm12, %xmm6
    movsd    LC06(%rip), %xmm10
    mulsd    %xmm10, %xmm6
    movapd   %xmm13, %xmm7
    movsd    LC03(%rip), %xmm10
    mulsd    %xmm10, %xmm7
    movapd   %xmm5, %xmm8
    addsd    %xmm6, %xmm8
    addsd    %xmm7, %xmm8               # weight sum R
    # pr1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd   %xmm0, %xmm9
    addsd    %xmm9, %xmm9
    movsd    LCSEVEN(%rip), %xmm10
    mulsd    %xmm1, %xmm10
    subsd    %xmm10, %xmm9
    movsd    LCELEVEN(%rip), %xmm10
    mulsd    %xmm2, %xmm10
    addsd    %xmm10, %xmm9
    movsd    LCSIX(%rip), %xmm10
    divsd    %xmm10, %xmm9
    movapd   %xmm9, %xmm14
    # pr2 = (-s1 + 5*s2 + 2*s3)/6
    movapd   %xmm1, %xmm9
    xorpd    LCSGM(%rip), %xmm9
    movsd    LCFIVE(%rip), %xmm10
    mulsd    %xmm2, %xmm10
    addsd    %xmm10, %xmm9
    movapd   %xmm3, %xmm10
    addsd    %xmm10, %xmm10
    addsd    %xmm10, %xmm9
    movsd    LCSIX(%rip), %xmm10
    divsd    %xmm10, %xmm9
    movapd   %xmm9, %xmm15
    # pr3 = (2*s2 + 5*s3 - s4)/6
    movapd   %xmm2, %xmm9
    addsd    %xmm9, %xmm9
    movsd    LCFIVE(%rip), %xmm10
    mulsd    %xmm3, %xmm10
    addsd    %xmm10, %xmm9
    subsd    %xmm4, %xmm9
    movsd    LCSIX(%rip), %xmm10
    divsd    %xmm10, %xmm9
    divsd    %xmm8, %xmm5               # normalized weights R
    divsd    %xmm8, %xmm6
    divsd    %xmm8, %xmm7
    mulsd    %xmm14, %xmm5
    mulsd    %xmm15, %xmm6
    mulsd    %xmm9, %xmm7
    addsd    %xmm6, %xmm5
    addsd    %xmm7, %xmm5               # right-face value
    # left-face weights (0.3,0.6,0.1)
    movapd   %xmm11, %xmm6
    movsd    LC03(%rip), %xmm10
    mulsd    %xmm10, %xmm6
    movapd   %xmm12, %xmm7
    movsd    LC06(%rip), %xmm10
    mulsd    %xmm10, %xmm7
    movapd   %xmm13, %xmm8
    movsd    LC01(%rip), %xmm10
    mulsd    %xmm10, %xmm8
    movapd   %xmm6, %xmm9
    addsd    %xmm7, %xmm9
    addsd    %xmm8, %xmm9               # weight sum L
    # pl1 = (-s0 + 5*s1 + 2*s2)/6
    movapd   %xmm0, %xmm14
    xorpd    LCSGM(%rip), %xmm14
    movsd    LCFIVE(%rip), %xmm10
    mulsd    %xmm1, %xmm10
    addsd    %xmm10, %xmm14
    movapd   %xmm2, %xmm10
    addsd    %xmm10, %xmm10
    addsd    %xmm10, %xmm14
    movsd    LCSIX(%rip), %xmm10
    divsd    %xmm10, %xmm14
    # pl2 = (2*s1 + 5*s2 - s3)/6
    movapd   %xmm1, %xmm15
    addsd    %xmm15, %xmm15
    movsd    LCFIVE(%rip), %xmm10
    mulsd    %xmm2, %xmm10
    addsd    %xmm10, %xmm15
    subsd    %xmm3, %xmm15
    movsd    LCSIX(%rip), %xmm10
    divsd    %xmm10, %xmm15
    # pl3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd   %xmm2, %xmm10
    movsd    LCELEVEN(%rip), %xmm11
    mulsd    %xmm11, %xmm10
    movsd    LCSEVEN(%rip), %xmm11
    mulsd    %xmm11, %xmm3
    subsd    %xmm11, %xmm10
    movapd   %xmm4, %xmm11
    addsd    %xmm11, %xmm11
    addsd    %xmm11, %xmm10
    movsd    LCSIX(%rip), %xmm11
    divsd    %xmm11, %xmm10
    divsd    %xmm9, %xmm6               # normalized weights L
    divsd    %xmm9, %xmm7
    divsd    %xmm9, %xmm8
    mulsd    %xmm14, %xmm6
    mulsd    %xmm15, %xmm7
    mulsd    %xmm10, %xmm8
    addsd    %xmm7, %xmm6
    addsd    %xmm8, %xmm6               # left-face value
    # mix with flattening coefficient
    movsd    -88(%rbp), %xmm11
    movsd    LCON1(%rip), %xmm12
    subsd    %xmm11, %xmm12             # 1 - coef
    mulsd    %xmm11, %xmm5              # coef*valR
    movapd   %xmm12, %xmm14
    mulsd    %xmm2, %xmm14              # (1-coef)*s2
    addsd    %xmm14, %xmm5
    mulsd    %xmm11, %xmm6              # coef*valL
    movapd   %xmm12, %xmm14
    mulsd    %xmm2, %xmm14
    addsd    %xmm14, %xmm6
    # limiter: if (R-s2)*(s2-L) <= 0 -> both = s2
    movapd   %xmm5, %xmm15
    subsd    %xmm2, %xmm15
    movapd   %xmm2, %xmm14
    subsd    %xmm6, %xmm14
    mulsd    %xmm14, %xmm15
    pxor     %xmm0, %xmm0
    comisd   %xmm0, %xmm15
    jbe      .Lreclim
    jmp      .Lrecstore
.Lreclim:
    movapd   %xmm2, %xmm5
    movapd   %xmm2, %xmm6
.Lrecstore:
    movsd    %xmm5, (%r10,%r9,8)        # Rst[t][v]
    movsd    %xmm6, (%r11,%r9,8)        # Lst[t][v]
    inc      %r9
    cmp      $6, %r9
    jbe      .Lrecv
    # clamp density and pressure of both face states
    movsd    -64(%rbp), %xmm0
    movsd    (%r10), %xmm1
    maxsd    %xmm0, %xmm1
    movsd    %xmm1, (%r10)
    movsd    (%r11), %xmm1
    maxsd    %xmm0, %xmm1
    movsd    %xmm1, (%r11)
    movsd    -56(%rbp), %xmm0
    movsd    32(%r10), %xmm1
    maxsd    %xmm0, %xmm1
    movsd    %xmm1, 32(%r10)
    movsd    32(%r11), %xmm1
    maxsd    %xmm0, %xmm1
    movsd    %xmm1, 32(%r11)
    add      $56, %rax
    add      $56, %r10
    lea      (%r10,%r12), %r11
    inc      %r15
    cmp      %r14, %r15
    jb       .Lrec

# ------------------- STEP 3: Riemann + STEP 4: viscosity ---------------------
# per face: left state = Rst[f], right state = Lst[f+1]
    xor      %r15, %r15                 # f = 0
    mov      %r8, %r11                  # flux face pointer
    xor      %r10, %r10                 # 56*f
.Lface:
    lea      272(%rbx,%r10), %rax       # left state
    lea      56(%rax,%r12), %r9         # right state
    # zero-flux test: any of rhoL,rhoR,pL,pR in (0, tiny)
    movsd    -72(%rbp), %xmm1           # tiny
    pxor     %xmm2, %xmm2
    movsd    (%rax), %xmm0
    comisd   %xmm2, %xmm0
    jbe      .Lz2
    comisd   %xmm0, %xmm1
    ja       .LZF
.Lz2:
    movsd    (%r9), %xmm0
    comisd   %xmm2, %xmm0
    jbe      .Lz3
    comisd   %xmm0, %xmm1
    ja       .LZF
.Lz3:
    movsd    32(%rax), %xmm0
    comisd   %xmm2, %xmm0
    jbe      .Lz4
    comisd   %xmm0, %xmm1
    ja       .LZF
.Lz4:
    movsd    32(%r9), %xmm0
    comisd   %xmm2, %xmm0
    jbe      .Lsolve
    comisd   %xmm0, %xmm1
    ja       .LZF
.Lsolve:
    movsd    40(%rax), %xmm0
    mulsd    32(%rax), %xmm0
    divsd    (%rax), %xmm0
    sqrtsd   %xmm0, %xmm0               # csL
    movsd    40(%r9), %xmm1
    mulsd    32(%r9), %xmm1
    divsd    (%r9), %xmm1
    sqrtsd   %xmm1, %xmm1               # csR
    movsd    8(%rax), %xmm2             # uL
    movsd    8(%r9), %xmm3              # uR
    movapd   %xmm2, %xmm4
    subsd    %xmm0, %xmm4               # uL-csL
    movapd   %xmm3, %xmm5
    subsd    %xmm1, %xmm5               # uR-csR
    minsd    %xmm5, %xmm4               # SL
    movapd   %xmm2, %xmm5
    addsd    %xmm0, %xmm5               # uL+csL
    movapd   %xmm3, %xmm6
    addsd    %xmm1, %xmm6               # uR+csR
    maxsd    %xmm6, %xmm5               # SR
    test     %rcx, %rcx                 # hybrid?
    jz       .Lnonhybrid
    mov      (%rdx,%r15,8), %r13        # shock[f]   (cell f-1)
    or       8(%rdx,%r15,8), %r13       # shock[f+1] (cell f)
    jz       .Lnonhybrid
    pxor     %xmm7, %xmm7
    comisd   %xmm7, %xmm4
    ja       .LfluxL                    # SL > 0 -> FL
    comisd   %xmm7, %xmm5
    jb       .LfluxR                    # SR < 0 -> FR
    # HLL
    SV       %rax, %xmm2, 32, 112
    SV       %r9, %xmm3, 72, 152
    movapd   %xmm5, %xmm10
    mulsd    %xmm4, %xmm10              # SR*SL
    movapd   %xmm5, %xmm11
    subsd    %xmm4, %xmm11              # SR-SL
    xor      %r14, %r14
.Lhllcomb:
    movsd    32(%rbx,%r14,8), %xmm6
    mulsd    %xmm5, %xmm6               # SR*FL[i]
    movsd    72(%rbx,%r14,8), %xmm7
    mulsd    %xmm4, %xmm7               # SL*FR[i]
    subsd    %xmm7, %xmm6
    movsd    152(%rbx,%r14,8), %xmm7
    subsd    112(%rbx,%r14,8), %xmm7    # UR[i]-UL[i]
    mulsd    %xmm10, %xmm7
    addsd    %xmm7, %xmm6
    divsd    %xmm11, %xmm6
    movsd    %xmm6, (%r11,%r14,8)
    inc      %r14
    cmp      $5, %r14
    jb       .Lhllcomb
    jmp      .Lvisc
.Lnonhybrid:
    pxor     %xmm7, %xmm7
    comisd   %xmm7, %xmm4
    jae      .LfluxL                    # SL >= 0 -> FL
    # qs and ps
    movapd   %xmm5, %xmm7
    subsd    %xmm3, %xmm7               # SR-uR
    movsd    (%r9), %xmm8
    mulsd    %xmm7, %xmm8               # rhoR*(SR-uR)
    movapd   %xmm4, %xmm9
    subsd    %xmm2, %xmm9               # SL-uL
    movsd    (%rax), %xmm10
    mulsd    %xmm9, %xmm10              # rhoL*(SL-uL)
    subsd    %xmm10, %xmm8              # denominator
    movsd    (%r9), %xmm11
    mulsd    %xmm3, %xmm11              # rhoR*uR
    mulsd    %xmm7, %xmm11
    movsd    (%rax), %xmm12
    mulsd    %xmm2, %xmm12              # rhoL*uL
    mulsd    %xmm9, %xmm12
    subsd    %xmm12, %xmm11
    addsd    32(%rax), %xmm11
    subsd    32(%r9), %xmm11
    divsd    %xmm8, %xmm11              # qs
    movapd   %xmm11, %xmm12
    subsd    %xmm2, %xmm12              # qs-uL
    mulsd    %xmm12, %xmm10
    addsd    32(%rax), %xmm10           # ps
    movapd   %xmm11, %xmm7              # qs -> %xmm7
    movapd   %xmm10, %xmm8              # ps -> %xmm8
    pxor     %xmm9, %xmm9
    comisd   %xmm9, %xmm7
    jae      .LstarL                    # qs >= 0 -> left star
    comisd   %xmm9, %xmm5
    jae      .LstarR                    # SR >= 0 -> right star
.LfluxR:
    PFLUX    %r9, %xmm3
    jmp      .Lvisc
.LfluxL:
    PFLUX    %rax, %xmm2
    jmp      .Lvisc
.LstarL:
    STAR     %rax, %xmm2, %xmm4, %xmm7, %xmm8
    jmp      .Lvisc
.LstarR:
    STAR     %r9, %xmm3, %xmm5, %xmm7, %xmm8
    jmp      .Lvisc
.LZF:
    pxor     %xmm0, %xmm0
    movsd    %xmm0, (%r11)
    movsd    %xmm0, 8(%r11)
    movsd    %xmm0, 16(%r11)
    movsd    %xmm0, 24(%r11)
    movsd    %xmm0, 32(%r11)
.Lvisc:
    imul     $56, %r15, %r13
    lea      168(%rsi,%r13), %rax       # cell A = cell f-1
    lea      56(%rax), %r9              # cell B = cell f
    movsd    8(%rax), %xmm0
    movsd    8(%r9), %xmm1
    subsd    %xmm1, %xmm0               # uA - uB
    pxor     %xmm1, %xmm1
    maxsd    %xmm1, %xmm0
    movsd    -48(%rbp), %xmm1           # cvisc
    mulsd    %xmm1, %xmm0               # nu
    UV       %rax, 0
    UV       %r9, 40
    xor      %r13, %r13
.Lviscd:
    movsd    (%rbx,%r13,8), %xmm1
    movsd    40(%rbx,%r13,8), %xmm2
    subsd    %xmm2, %xmm1               # UA[i]-UB[i]
    mulsd    %xmm0, %xmm1               # *nu
    addsd    (%r11,%r13,8), %xmm1
    movsd    %xmm1, (%r11,%r13,8)
    inc      %r13
    cmp      $4, %r13
    jbe      .Lviscd
    add      $56, %r10
    add      $40, %r11
    inc      %r15
    cmp      %rdi, %r15
    jle      .Lface
    lea      -40(%rbp), %rsp
    pop      %r15
    pop      %r14
    pop      %r13
    pop      %r12
    pop      %rbx
    pop      %rbp
    ret

.LFE:
    .size spark_faceflux, .-spark_faceflux
    .section .note.GNU-stack, "", @progbits
