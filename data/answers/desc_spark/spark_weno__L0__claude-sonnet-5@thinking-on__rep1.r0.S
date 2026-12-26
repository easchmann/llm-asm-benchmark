# spark_weno.S
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp);
#
# SysV AMD64 argument mapping:
#   rdi = n
#   rsi = q
#   rdx = flat
#   xmm0 = smalldens
#   xmm1 = smallpres
#   rcx = qm
#   r8  = qp

    .section .rodata
    .align 8
c1312:   .double 1.0833333333333333   # 13.0/12.0
c025:    .double 0.25
ceps:    .double 1e-36
cone:    .double 1.0
c01:     .double 0.1
c06:     .double 0.6
c03:     .double 0.3
c3:      .double 3.0
c4:      .double 4.0
cv26:    .double 0.3333333333333333    # 2.0/6.0
cvn16:   .double -0.16666666666666666  # -1.0/6.0
cv56:    .double 0.8333333333333334    # 5.0/6.0
cvn76:   .double -1.1666666666666667   # -7.0/6.0
cv116:   .double 1.8333333333333333    # 11.0/6.0

    .align 16
absmask: .quad 0x7fffffffffffffff
         .quad 0x7fffffffffffffff

    .text
    .globl spark_weno
    .type spark_weno,@function

# -----------------------------------------------------------------
# Macro: process one variable (offset OFF bytes = v*8) for current i.
# Persistent registers across invocations within an i-iteration:
#   rsi = q base pointer for this i (s0 location)
#   r8  = qp pointer for this i
#   rcx = qm pointer for this i
#   xmm15 = f (flat[i])
#   xmm13 = smalldens, xmm14 = smallpres (not used here, used later)
# Scratch: xmm0-xmm12
# -----------------------------------------------------------------
    .macro WENO_VAR OFF
    movsd   \OFF(%rsi), %xmm0
    movsd   56+\OFF(%rsi), %xmm1
    movsd   112+\OFF(%rsi), %xmm2
    movsd   168+\OFF(%rsi), %xmm3
    movsd   224+\OFF(%rsi), %xmm4

    # ---- b1 ----
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5          # t
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   c4(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm8
    mulsd   c3(%rip), %xmm8
    addsd   %xmm8, %xmm7          # u
    mulsd   %xmm5, %xmm5
    mulsd   c1312(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   c025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm9          # b1

    # ---- b2 ----
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5          # t
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7          # u
    mulsd   %xmm5, %xmm5
    mulsd   c1312(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   c025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm10         # b2

    # ---- b3 ----
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5          # t
    movsd   %xmm2, %xmm7
    mulsd   c3(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   c4(%rip), %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7          # u
    mulsd   %xmm5, %xmm5
    mulsd   c1312(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   c025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm11         # b3

    # ---- tau = |b1 - b3| ----
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    andpd   absmask(%rip), %xmm12

    # ---- b1 = 1 + tau/(b1+eps) ----
    movsd   %xmm9, %xmm5
    addsd   ceps(%rip), %xmm5
    movsd   %xmm12, %xmm6
    divsd   %xmm5, %xmm6
    addsd   cone(%rip), %xmm6
    movsd   %xmm6, %xmm9

    movsd   %xmm10, %xmm5
    addsd   ceps(%rip), %xmm5
    movsd   %xmm12, %xmm6
    divsd   %xmm5, %xmm6
    addsd   cone(%rip), %xmm6
    movsd   %xmm6, %xmm10

    movsd   %xmm11, %xmm5
    addsd   ceps(%rip), %xmm5
    movsd   %xmm12, %xmm6
    divsd   %xmm5, %xmm6
    addsd   cone(%rip), %xmm6
    movsd   %xmm6, %xmm11

    # ================= up =================
    movsd   %xmm9, %xmm5
    mulsd   c01(%rip), %xmm5      # a1 = 0.1*b1
    movsd   %xmm10, %xmm6
    mulsd   c06(%rip), %xmm6      # a2 = 0.6*b2
    movsd   %xmm11, %xmm7
    mulsd   c03(%rip), %xmm7      # a3 = 0.3*b3
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8          # sum
    movsd   cone(%rip), %xmm12
    divsd   %xmm8, %xmm12
    movsd   %xmm12, %xmm8         # inv

    mulsd   %xmm8, %xmm5          # prod1 = inv*a1
    mulsd   %xmm8, %xmm6          # prod2 = inv*a2
    mulsd   %xmm8, %xmm7          # prod3 = inv*a3

    movsd   %xmm0, %xmm8
    mulsd   cv26(%rip), %xmm8
    movsd   %xmm1, %xmm12
    mulsd   cvn76(%rip), %xmm12
    addsd   %xmm12, %xmm8
    movsd   %xmm2, %xmm12
    mulsd   cv116(%rip), %xmm12
    addsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm5          # term1

    movsd   %xmm1, %xmm8
    mulsd   cvn16(%rip), %xmm8
    movsd   %xmm2, %xmm12
    mulsd   cv56(%rip), %xmm12
    addsd   %xmm12, %xmm8
    movsd   %xmm3, %xmm12
    mulsd   cv26(%rip), %xmm12
    addsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm6          # term2

    movsd   %xmm2, %xmm8
    mulsd   cv26(%rip), %xmm8
    movsd   %xmm3, %xmm12
    mulsd   cv56(%rip), %xmm12
    addsd   %xmm12, %xmm8
    movsd   %xmm4, %xmm12
    mulsd   cvn16(%rip), %xmm12
    addsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm7          # term3

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5          # up_raw

    mulsd   %xmm15, %xmm5         # f*up_raw
    movsd   cone(%rip), %xmm6
    subsd   %xmm15, %xmm6         # 1-f
    mulsd   %xmm2, %xmm6          # (1-f)*s2
    addsd   %xmm6, %xmm5          # up
    movsd   %xmm5, -8(%rsp)       # spill up (red zone)

    # ================= um =================
    movsd   %xmm9, %xmm5
    mulsd   c03(%rip), %xmm5      # a1 = 0.3*b1
    movsd   %xmm10, %xmm6
    mulsd   c06(%rip), %xmm6      # a2 = 0.6*b2
    movsd   %xmm11, %xmm7
    mulsd   c01(%rip), %xmm7      # a3 = 0.1*b3
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   cone(%rip), %xmm12
    divsd   %xmm8, %xmm12
    movsd   %xmm12, %xmm8

    mulsd   %xmm8, %xmm5
    mulsd   %xmm8, %xmm6
    mulsd   %xmm8, %xmm7

    movsd   %xmm0, %xmm8
    mulsd   cvn16(%rip), %xmm8
    movsd   %xmm1, %xmm12
    mulsd   cv56(%rip), %xmm12
    addsd   %xmm12, %xmm8
    movsd   %xmm2, %xmm12
    mulsd   cv26(%rip), %xmm12
    addsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm5

    movsd   %xmm1, %xmm8
    mulsd   cv26(%rip), %xmm8
    movsd   %xmm2, %xmm12
    mulsd   cv56(%rip), %xmm12
    addsd   %xmm12, %xmm8
    movsd   %xmm3, %xmm12
    mulsd   cvn16(%rip), %xmm12
    addsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm6

    movsd   %xmm2, %xmm8
    mulsd   cv116(%rip), %xmm8
    movsd   %xmm3, %xmm12
    mulsd   cvn76(%rip), %xmm12
    addsd   %xmm12, %xmm8
    movsd   %xmm4, %xmm12
    mulsd   cv26(%rip), %xmm12
    addsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm7

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5          # um_raw

    mulsd   %xmm15, %xmm5
    movsd   cone(%rip), %xmm6
    subsd   %xmm15, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5          # um  (in xmm5)

    # ---- monotonicity check ----
    movsd   -8(%rsp), %xmm6       # up
    movsd   %xmm6, %xmm7
    subsd   %xmm2, %xmm7          # up - s2
    movsd   %xmm2, %xmm8
    subsd   %xmm5, %xmm8          # s2 - um
    mulsd   %xmm8, %xmm7          # product
    xorpd   %xmm8, %xmm8
    comisd  %xmm8, %xmm7
    ja      2f
    movsd   %xmm2, %xmm6          # up = s2
    movsd   %xmm2, %xmm5          # um = s2
2:
    movsd   %xmm6, \OFF(%r8)      # qp
    movsd   %xmm5, \OFF(%rcx)     # qm
    .endm

# -----------------------------------------------------------------
spark_weno:
    movsd   %xmm0, %xmm13         # smalldens
    movsd   %xmm1, %xmm14         # smallpres

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   (%rdx), %xmm15        # f = flat[i]

    WENO_VAR 0
    WENO_VAR 8
    WENO_VAR 16
    WENO_VAR 24
    WENO_VAR 32
    WENO_VAR 40
    WENO_VAR 48

    # clamp DENS/PRES on qp and qm
    movsd   (%r8), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 32(%r8)

    movsd   (%rcx), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   32(%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 32(%rcx)

    addq    $56, %rsi
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_weno, .-spark_weno
