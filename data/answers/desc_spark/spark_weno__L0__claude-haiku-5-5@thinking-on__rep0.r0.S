    .text
    .globl spark_weno
    .type spark_weno, @function

# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# Register usage:
#   rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
#   xmm0 = smalldens (saved in xmm13), xmm1 = smallpres (saved in xmm14)
#   r10 = i, r9 = 7*i+v (element index), r11 = v
#   xmm11 = f, xmm12 = 1-f
#   xmm8/9/10 = b1/b2/b3
#   xmm15 = up

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    movapd  %xmm0, %xmm13           # smalldens
    movapd  %xmm1, %xmm14           # smallpres
    xorq    %r10, %r10              # i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    movsd   (%rdx,%r10,8), %xmm11   # f = flat[i]
    movsd   ONE(%rip), %xmm12
    subsd   %xmm11, %xmm12          # 1 - f
    imulq   $7, %r10, %r9           # r9 = 7*i
    xorq    %r11, %r11              # v = 0

.Linner:
    # ---------- smoothness indicator b1 ----------
    movsd   56(%rsi,%r9,8), %xmm0   # s1
    addsd   %xmm0, %xmm0            # 2*s1
    movsd   0(%rsi,%r9,8), %xmm1    # s0
    subsd   %xmm0, %xmm1            # s0 - 2*s1
    addsd   112(%rsi,%r9,8), %xmm1  # t = s0 - 2*s1 + s2
    movsd   56(%rsi,%r9,8), %xmm2   # s1
    mulsd   FOUR(%rip), %xmm2       # 4*s1
    movsd   0(%rsi,%r9,8), %xmm3    # s0
    subsd   %xmm2, %xmm3            # s0 - 4*s1
    movsd   112(%rsi,%r9,8), %xmm4  # s2
    mulsd   THREE(%rip), %xmm4      # 3*s2
    addsd   %xmm4, %xmm3            # u = s0 - 4*s1 + 3*s2
    mulsd   %xmm1, %xmm1            # t*t
    mulsd   C13(%rip), %xmm1
    mulsd   %xmm3, %xmm3            # u*u
    mulsd   C025(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movapd  %xmm1, %xmm8            # b1

    # ---------- smoothness indicator b2 ----------
    movsd   112(%rsi,%r9,8), %xmm0  # s2
    addsd   %xmm0, %xmm0            # 2*s2
    movsd   56(%rsi,%r9,8), %xmm1   # s1
    subsd   %xmm0, %xmm1            # s1 - 2*s2
    addsd   168(%rsi,%r9,8), %xmm1  # t = s1 - 2*s2 + s3
    movsd   56(%rsi,%r9,8), %xmm2   # s1
    subsd   168(%rsi,%r9,8), %xmm2  # u = s1 - s3
    mulsd   %xmm1, %xmm1
    mulsd   C13(%rip), %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   C025(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm1, %xmm9            # b2

    # ---------- smoothness indicator b3 ----------
    movsd   168(%rsi,%r9,8), %xmm0  # s3
    addsd   %xmm0, %xmm0            # 2*s3
    movsd   112(%rsi,%r9,8), %xmm1  # s2
    subsd   %xmm0, %xmm1            # s2 - 2*s3
    addsd   224(%rsi,%r9,8), %xmm1  # t = s2 - 2*s3 + s4
    movsd   112(%rsi,%r9,8), %xmm2  # s2
    mulsd   THREE(%rip), %xmm2      # 3*s2
    movsd   168(%rsi,%r9,8), %xmm3  # s3
    mulsd   FOUR(%rip), %xmm3       # 4*s3
    subsd   %xmm3, %xmm2            # 3*s2 - 4*s3
    addsd   224(%rsi,%r9,8), %xmm2  # u = 3*s2 - 4*s3 + s4
    mulsd   %xmm1, %xmm1
    mulsd   C13(%rip), %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   C025(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm1, %xmm10           # b3

    # ---------- tau = |b1 - b3| ----------
    movapd  %xmm8, %xmm0
    subsd   %xmm10, %xmm0
    andpd   ABSMASK(%rip), %xmm0    # xmm0 = tau

    # b1 = 1 + tau/(b1 + 1e-36), etc.
    movapd  %xmm8, %xmm1
    addsd   EPS(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   ONE(%rip), %xmm2
    movapd  %xmm2, %xmm8

    movapd  %xmm9, %xmm1
    addsd   EPS(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   ONE(%rip), %xmm2
    movapd  %xmm2, %xmm9

    movapd  %xmm10, %xmm1
    addsd   EPS(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   ONE(%rip), %xmm2
    movapd  %xmm2, %xmm10

    # ---------- up (right-biased reconstruction at face i+1/2, left state) ----------
    movapd  %xmm8, %xmm1
    mulsd   C01(%rip), %xmm1        # a1 = 0.1*b1
    movapd  %xmm9, %xmm2
    mulsd   C06(%rip), %xmm2        # a2 = 0.6*b2
    movapd  %xmm10, %xmm3
    mulsd   C03(%rip), %xmm3        # a3 = 0.3*b3
    movapd  %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0            # a1+a2+a3
    movsd   ONE(%rip), %xmm4
    divsd   %xmm0, %xmm4            # inv
    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5            # w1 = inv*a1
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6            # w2 = inv*a2
    movapd  %xmm4, %xmm7
    mulsd   %xmm3, %xmm7            # w3 = inv*a3

    # P1 = (2/6*s0 + -7/6*s1) + 11/6*s2
    movsd   0(%rsi,%r9,8), %xmm0
    mulsd   T13(%rip), %xmm0
    movsd   56(%rsi,%r9,8), %xmm1
    mulsd   TM76(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rsi,%r9,8), %xmm1
    mulsd   T116(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0            # term1

    # P2 = (-1/6*s1 + 5/6*s2) + 2/6*s3
    movsd   56(%rsi,%r9,8), %xmm1
    mulsd   TM16(%rip), %xmm1
    movsd   112(%rsi,%r9,8), %xmm2
    mulsd   T56(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   168(%rsi,%r9,8), %xmm2
    mulsd   T13(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1            # term2

    # P3 = (2/6*s2 + 5/6*s3) + -1/6*s4
    movsd   112(%rsi,%r9,8), %xmm2
    mulsd   T13(%rip), %xmm2
    movsd   168(%rsi,%r9,8), %xmm3
    mulsd   T56(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   224(%rsi,%r9,8), %xmm3
    mulsd   TM16(%rip), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2            # term3

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0            # weighted sum
    mulsd   %xmm11, %xmm0           # f*up
    movsd   112(%rsi,%r9,8), %xmm1  # s2
    mulsd   %xmm12, %xmm1           # (1-f)*s2
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm15           # up

    # ---------- um (left-biased reconstruction, right state) ----------
    movapd  %xmm8, %xmm1
    mulsd   C03(%rip), %xmm1        # a1 = 0.3*b1
    movapd  %xmm9, %xmm2
    mulsd   C06(%rip), %xmm2        # a2 = 0.6*b2
    movapd  %xmm10, %xmm3
    mulsd   C01(%rip), %xmm3        # a3 = 0.1*b3
    movapd  %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   ONE(%rip), %xmm4
    divsd   %xmm0, %xmm4            # inv
    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5            # w1
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6            # w2
    movapd  %xmm4, %xmm7
    mulsd   %xmm3, %xmm7            # w3

    # Q1 = (-1/6*s0 + 5/6*s1) + 2/6*s2
    movsd   0(%rsi,%r9,8), %xmm0
    mulsd   TM16(%rip), %xmm0
    movsd   56(%rsi,%r9,8), %xmm1
    mulsd   T56(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rsi,%r9,8), %xmm1
    mulsd   T13(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0            # term1

    # Q2 = (2/6*s1 + 5/6*s2) + -1/6*s3
    movsd   56(%rsi,%r9,8), %xmm1
    mulsd   T13(%rip), %xmm1
    movsd   112(%rsi,%r9,8), %xmm2
    mulsd   T56(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   168(%rsi,%r9,8), %xmm2
    mulsd   TM16(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1            # term2

    # Q3 = (11/6*s2 + -7/6*s3) + 2/6*s4
    movsd   112(%rsi,%r9,8), %xmm2
    mulsd   T116(%rip), %xmm2
    movsd   168(%rsi,%r9,8), %xmm3
    mulsd   TM76(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   224(%rsi,%r9,8), %xmm3
    mulsd   T13(%rip), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2            # term3

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0            # weighted sum
    mulsd   %xmm11, %xmm0           # f*um
    movsd   112(%rsi,%r9,8), %xmm1  # s2
    mulsd   %xmm12, %xmm1           # (1-f)*s2
    addsd   %xmm1, %xmm0            # um in xmm0

    # ---------- monotonicity check: if (up-s2)*(s2-um) <= 0 ----------
    movsd   112(%rsi,%r9,8), %xmm1  # s2
    movapd  %xmm15, %xmm2
    subsd   %xmm1, %xmm2            # up - s2
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3            # s2 - um
    mulsd   %xmm3, %xmm2            # product
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2            # compare product with 0
    jp      .Lstore                 # unordered: C comparison is false
    ja      .Lstore                 # product > 0: no change
    movapd  %xmm1, %xmm15           # up = s2
    movapd  %xmm1, %xmm0            # um = s2

.Lstore:
    movsd   %xmm15, (%r8,%r9,8)     # qp[7i+v] = up
    movsd   %xmm0, (%rcx,%r9,8)     # qm[7i+v] = um

    incq    %r9
    incq    %r11
    cmpq    $7, %r11
    jb      .Linner

    # ---------- positivity clamps for cell i ----------
    subq    $7, %r9                 # r9 = 7*i

    # qp DENS (index 0) vs smalldens
    ucomisd (%r8,%r9,8), %xmm13
    jbe     .Lc1
    movsd   %xmm13, (%r8,%r9,8)
.Lc1:
    # qp PRES (index 4) vs smallpres
    ucomisd 32(%r8,%r9,8), %xmm14
    jbe     .Lc2
    movsd   %xmm14, 32(%r8,%r9,8)
.Lc2:
    # qm DENS vs smalldens
    ucomisd (%rcx,%r9,8), %xmm13
    jbe     .Lc3
    movsd   %xmm13, (%rcx,%r9,8)
.Lc3:
    # qm PRES vs smallpres
    ucomisd 32(%rcx,%r9,8), %xmm14
    jbe     .Lc4
    movsd   %xmm14, 32(%rcx,%r9,8)
.Lc4:
    incq    %r10
    jmp     .Louter

.Ldone:
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
ABSMASK:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
ONE:
    .double 1.0
FOUR:
    .double 4.0
THREE:
    .double 3.0
C13:
    .double 1.0833333333333333      # 13/12
C025:
    .double 0.25
EPS:
    .double 1.0e-36
C01:
    .double 0.1
C06:
    .double 0.6
C03:
    .double 0.3
T13:
    .double 0.3333333333333333      # 2/6
TM76:
    .double -1.1666666666666667     # -7/6
T116:
    .double 1.8333333333333333      # 11/6
TM16:
    .double -0.16666666666666666    # -1/6
T56:
    .double 0.8333333333333334      # 5/6

    .section .note.GNU-stack,"",@progbits
