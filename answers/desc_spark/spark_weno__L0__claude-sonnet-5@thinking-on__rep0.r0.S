# spark_weno: WENO5 reconstruction with flattening, x86-64 SysV ABI
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
# Register usage (all caller-saved GP regs, no callee-saved regs touched):
#   rdi = remaining cell count (n), decremented each outer iteration
#   rsi = running pointer into q, advances by 56 bytes (7 doubles) per i
#   rdx = running pointer into flat, advances by 8 bytes per i
#   rcx = running pointer into qm, advances by 56 bytes per i
#   r8  = running pointer into qp, advances by 56 bytes per i
#   r9  = inner variable offset v*8 (0..48), 7 iterations per i
#   xmm13 = f (flat[i]) for the whole inner loop
#   xmm14 = smalldens, xmm15 = smallpres (kept for whole function)

    .section .rodata
    .align 16
.LCABS:
    .quad 0x7fffffffffffffff, 0
.LC1312:
    .double 1.0833333333333333
.LC025:
    .double 0.25
.LCEPS:
    .double 1e-36
.LCONE:
    .double 1.0
.LC01:
    .double 0.1
.LC06:
    .double 0.6
.LC03:
    .double 0.3
.LC2_6:
    .double 0.3333333333333333
.LCm7_6:
    .double -1.1666666666666667
.LC11_6:
    .double 1.8333333333333333
.LCm1_6:
    .double -0.16666666666666666
.LC5_6:
    .double 0.8333333333333334

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    movsd   %xmm0, %xmm14          # smalldens
    movsd   %xmm1, %xmm15          # smallpres

.Louter:
    movsd   (%rdx), %xmm13         # f = flat[i]
    xorl    %r9d, %r9d             # v offset = 0

.Linner:
    # ---- b1 : t=s0-2*s1+s2 , u=s0-4*s1+3*s2 ----
    movsd   56(%rsi,%r9,1), %xmm1  # s1
    movsd   0(%rsi,%r9,1), %xmm0   # s0
    movsd   112(%rsi,%r9,1), %xmm2 # s2

    movsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm3           # 2*s1
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4           # s0-2*s1
    addsd   %xmm2, %xmm4           # t

    movsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm3           # 4*s1
    movsd   %xmm0, %xmm6
    subsd   %xmm3, %xmm6           # s0-4*s1
    movsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm3           # 3*s2
    addsd   %xmm3, %xmm6           # u

    mulsd   %xmm4, %xmm4
    mulsd   .LC1312(%rip), %xmm4
    mulsd   %xmm6, %xmm6
    mulsd   .LC025(%rip), %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, %xmm5           # b1

    # ---- b2 : t=s1-2*s2+s3 , u=s1-s3 ----
    movsd   56(%rsi,%r9,1), %xmm0  # s1
    movsd   112(%rsi,%r9,1), %xmm1 # s2
    movsd   168(%rsi,%r9,1), %xmm2 # s3

    movsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm3           # 2*s2
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4           # s1-2*s2
    addsd   %xmm2, %xmm4           # t

    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3           # u = s1-s3

    mulsd   %xmm4, %xmm4
    mulsd   .LC1312(%rip), %xmm4
    mulsd   %xmm3, %xmm3
    mulsd   .LC025(%rip), %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, %xmm6           # b2

    # ---- b3 : t=s2-2*s3+s4 , u=3*s2-4*s3+s4 ----
    movsd   112(%rsi,%r9,1), %xmm0 # s2
    movsd   168(%rsi,%r9,1), %xmm1 # s3
    movsd   224(%rsi,%r9,1), %xmm2 # s4

    movsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm3           # 2*s3
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4           # s2-2*s3
    addsd   %xmm2, %xmm4           # t

    movsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm3
    addsd   %xmm0, %xmm3           # 3*s2
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7           # 4*s3
    subsd   %xmm7, %xmm3           # 3*s2-4*s3
    addsd   %xmm2, %xmm3           # u

    mulsd   %xmm4, %xmm4
    mulsd   .LC1312(%rip), %xmm4
    mulsd   %xmm3, %xmm3
    mulsd   .LC025(%rip), %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, %xmm7           # b3

    # tau = |b1 - b3|
    movsd   %xmm5, %xmm0
    subsd   %xmm7, %xmm0
    andpd   .LCABS(%rip), %xmm0    # tau

    # finalize b1,b2,b3 = 1 + tau/(b+eps)
    movsd   %xmm5, %xmm1
    addsd   .LCEPS(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .LCONE(%rip), %xmm2
    movsd   %xmm2, %xmm5

    movsd   %xmm6, %xmm1
    addsd   .LCEPS(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .LCONE(%rip), %xmm2
    movsd   %xmm2, %xmm6

    movsd   %xmm7, %xmm1
    addsd   .LCEPS(%rip), %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   .LCONE(%rip), %xmm2
    movsd   %xmm2, %xmm7

    # ---------------- up ----------------
    movsd   %xmm5, %xmm0
    mulsd   .LC01(%rip), %xmm0     # a1 = 0.1*b1
    movsd   %xmm6, %xmm1
    mulsd   .LC06(%rip), %xmm1     # a2 = 0.6*b2
    movsd   %xmm7, %xmm2
    mulsd   .LC03(%rip), %xmm2     # a3 = 0.3*b3

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           # sum
    movsd   .LCONE(%rip), %xmm4
    divsd   %xmm3, %xmm4           # inv
    mulsd   %xmm4, %xmm0           # inv*a1
    mulsd   %xmm4, %xmm1           # inv*a2
    mulsd   %xmm4, %xmm2           # inv*a3

    movsd   0(%rsi,%r9,1), %xmm3   # s0
    mulsd   .LC2_6(%rip), %xmm3
    movsd   56(%rsi,%r9,1), %xmm4  # s1
    mulsd   .LCm7_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   112(%rsi,%r9,1), %xmm4 # s2
    mulsd   .LC11_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, %xmm8           # up accumulator

    movsd   56(%rsi,%r9,1), %xmm3  # s1
    mulsd   .LCm1_6(%rip), %xmm3
    movsd   112(%rsi,%r9,1), %xmm4 # s2
    mulsd   .LC5_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   168(%rsi,%r9,1), %xmm4 # s3
    mulsd   .LC2_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm8

    movsd   112(%rsi,%r9,1), %xmm3 # s2
    mulsd   .LC2_6(%rip), %xmm3
    movsd   168(%rsi,%r9,1), %xmm4 # s3
    mulsd   .LC5_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   224(%rsi,%r9,1), %xmm4 # s4
    mulsd   .LCm1_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm8           # up raw

    movsd   112(%rsi,%r9,1), %xmm3 # s2
    movsd   %xmm8, %xmm4
    subsd   %xmm3, %xmm4           # up-s2
    mulsd   %xmm13, %xmm4          # f*(up-s2)
    addsd   %xmm4, %xmm3           # s2 + f*(up-s2)
    movsd   %xmm3, %xmm8           # up final

    # ---------------- um ----------------
    movsd   %xmm5, %xmm0
    mulsd   .LC03(%rip), %xmm0     # a1 = 0.3*b1
    movsd   %xmm6, %xmm1
    mulsd   .LC06(%rip), %xmm1     # a2 = 0.6*b2
    movsd   %xmm7, %xmm2
    mulsd   .LC01(%rip), %xmm2     # a3 = 0.1*b3

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   .LCONE(%rip), %xmm4
    divsd   %xmm3, %xmm4           # inv
    mulsd   %xmm4, %xmm0
    mulsd   %xmm4, %xmm1
    mulsd   %xmm4, %xmm2

    movsd   0(%rsi,%r9,1), %xmm3   # s0
    mulsd   .LCm1_6(%rip), %xmm3
    movsd   56(%rsi,%r9,1), %xmm4  # s1
    mulsd   .LC5_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   112(%rsi,%r9,1), %xmm4 # s2
    mulsd   .LC2_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, %xmm9           # um accumulator

    movsd   56(%rsi,%r9,1), %xmm3  # s1
    mulsd   .LC2_6(%rip), %xmm3
    movsd   112(%rsi,%r9,1), %xmm4 # s2
    mulsd   .LC5_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   168(%rsi,%r9,1), %xmm4 # s3
    mulsd   .LCm1_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm9

    movsd   112(%rsi,%r9,1), %xmm3 # s2
    mulsd   .LC11_6(%rip), %xmm3
    movsd   168(%rsi,%r9,1), %xmm4 # s3
    mulsd   .LCm7_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movsd   224(%rsi,%r9,1), %xmm4 # s4
    mulsd   .LC2_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm9           # um raw

    movsd   112(%rsi,%r9,1), %xmm3 # s2
    movsd   %xmm9, %xmm4
    subsd   %xmm3, %xmm4           # um-s2
    mulsd   %xmm13, %xmm4          # f*(um-s2)
    addsd   %xmm4, %xmm3           # s2 + f*(um-s2)
    movsd   %xmm3, %xmm9           # um final

    # ---------------- monotonicity check ----------------
    movsd   112(%rsi,%r9,1), %xmm3 # s2
    movsd   %xmm8, %xmm4
    subsd   %xmm3, %xmm4           # up-s2
    movsd   %xmm3, %xmm10
    subsd   %xmm9, %xmm10          # s2-um
    mulsd   %xmm10, %xmm4          # (up-s2)*(s2-um)

    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm4
    jbe     .Lclamp
    jmp     .Lstorevals
.Lclamp:
    movsd   %xmm3, %xmm8           # up = s2
    movsd   %xmm3, %xmm9           # um = s2
.Lstorevals:
    movsd   %xmm8, 0(%r8,%r9,1)    # qp[7*i+v] = up
    movsd   %xmm9, 0(%rcx,%r9,1)   # qm[7*i+v] = um

    addq    $8, %r9
    cmpq    $56, %r9
    jl      .Linner

    # ---------------- clamp dens / pres ----------------
    movsd   0(%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%r8)

    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)

    movsd   0(%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%rcx)

    movsd   32(%rcx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rcx)

    addq    $56, %rsi
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jnz     .Louter

.Lret:
    ret
    .size spark_weno, .-spark_weno
