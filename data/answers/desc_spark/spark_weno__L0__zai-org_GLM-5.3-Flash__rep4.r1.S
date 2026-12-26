# spark_weno : vectorized WENO5-Z reconstruction (AVX2), GNU assembler, AT&T syntax.
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# Stack/ymm usage:
#   (%rsp)  = smalldens, 8(%rsp) = smallpres (saved from xmm0/xmm1)
#   ymm0 = 1.0, ymm1 = flat[i], ymm2 = 1-flat[i] (persist through cell)
#   ymm3..ymm7 = s0..s4, ymm8..ymm10 = weights b1..b3, ymm11..ymm15 temps
#   For each cell two 4-lane vectors cover variables v=0..6 (+1 dummy lane).
#   Vector A (v0..3) stores at cell offset 0; vector B (v4..6+dummy) at
#   offset 32.  Its 4th lane is garbage and is never stored for the final
#   cell (vector A always stores all 4 lanes).  The s4 load of vector B
#   uses a 4-double window starting one double earlier, permuted into
#   place; this keeps every memory access inside q even for i = n-1.

    .text
    .globl spark_weno
    .type  spark_weno, @function

# WENO_VEC LOFF, S4SHIFT, SOFF, FLROFF, TAIL
#   LOFF   : byte offset of the s0 (v = first var) load within the cell
#   S4SHIFT: 0 -> s4 direct at LOFF+224, 1 -> s4 from LOFF+216 + vpermq
#   SOFF   : store offset of this vector's results within the cell
#   FLROFF : 0 -> floor with smalldens, 8 -> floor with smallpres
#   TAIL   : 1 -> final cell, store only the 3 real doubles
.macro WENO_VEC LOFF, S4SHIFT, SOFF, FLROFF, TAIL
    # ---- load s0..s4 into ymm3..ymm7 (lane k = variable v0+k) ----
    vmovups \LOFF(%rsi), %ymm3
    vmovups \LOFF+56(%rsi), %ymm4
    vmovups \LOFF+112(%rsi), %ymm5
    vmovups \LOFF+168(%rsi), %ymm6
.if \S4SHIFT
    vmovups \LOFF+216(%rsi), %ymm7     # window [Q(i+2,3),Q(i+2,4),Q(i+2,5),Q(i+2,6)]
    vpermq $0x39, %ymm7, %ymm7         # -> [Q(i+2,4),Q(i+2,5),Q(i+2,6),junk]
.else
    vmovups \LOFF+224(%rsi), %ymm7
.endif

    # ---- t/u terms and smoothness indicators ----------------------
    # b1 : t = s0-2*s1+s2 , u = s0-4*s1+3*s2
    vaddpd %ymm4, %ymm4, %ymm11         # 2*s1 (exact)
    vsubpd %ymm11, %ymm3, %ymm11        # s0 - 2*s1
    vaddpd %ymm5, %ymm11, %ymm11        # t0
    vaddpd %ymm4, %ymm4, %ymm12         # 2*s1
    vaddpd %ymm12, %ymm12, %ymm12       # 4*s1 (exact, double doubling)
    vaddpd %ymm5, %ymm5, %ymm13         # 2*s2
    vaddpd %ymm5, %ymm13, %ymm13        # 3*s2
    vsubpd %ymm12, %ymm3, %ymm12        # s0 - 4*s1
    vaddpd %ymm13, %ymm12, %ymm12       # u0
    vmulpd %ymm11, %ymm11, %ymm8        # t0*t0
    vmulpd m_e1312(%rip), %ymm8, %ymm8
    vmulpd %ymm12, %ymm12, %ymm12       # u0*u0
    vmulpd m_quarter(%rip), %ymm12, %ymm12
    vaddpd %ymm12, %ymm8, %ymm8         # raw b1
    # b2 : t = s1-2*s2+s3 , u = s1-s3
    vaddpd %ymm5, %ymm5, %ymm11
    vsubpd %ymm11, %ymm4, %ymm11
    vaddpd %ymm6, %ymm11, %ymm11        # t1
    vsubpd %ymm6, %ymm4, %ymm12         # u1
    vmulpd %ymm11, %ymm11, %ymm9
    vmulpd m_e1312(%rip), %ymm9, %ymm9
    vmulpd %ymm12, %ymm12, %ymm12
    vmulpd m_quarter(%rip), %ymm12, %ymm12
    vaddpd %ymm12, %ymm9, %ymm9         # raw b2
    # b3 : t = s2-2*s3+s4 , u = 3*s2-4*s3+s4
    vaddpd %ymm6, %ymm6, %ymm11
    vsubpd %ymm11, %ymm5, %ymm11
    vaddpd %ymm7, %ymm11, %ymm11        # t2
    vaddpd %ymm5, %ymm5, %ymm12
    vaddpd %ymm5, %ymm12, %ymm12        # 3*s2
    vaddpd %ymm6, %ymm6, %ymm13
    vaddpd %ymm13, %ymm13, %ymm13       # 4*s3 (exact, double doubling)
    vsubpd %ymm13, %ymm12, %ymm12       # 3*s2 - 4*s3
    vaddpd %ymm7, %ymm12, %ymm12        # u2
    vmulpd %ymm11, %ymm11, %ymm10
    vmulpd m_e1312(%rip), %ymm10, %ymm10
    vmulpd %ymm12, %ymm12, %ymm12
    vmulpd m_quarter(%rip), %ymm12, %ymm12
    vaddpd %ymm12, %ymm10, %ymm10       # raw b3

    # ---- tau = |b1-b3|,  b_j = 1 + tau/(b_j + 1e-36) ---------------
    vsubpd %ymm10, %ymm8, %ymm11        # b1 - b3
    vandpd m_abs(%rip), %ymm11, %ymm11  # |tau|
    vaddpd m_eps(%rip), %ymm8, %ymm12
    vdivpd %ymm12, %ymm11, %ymm12       # tau / (b1+eps)
    vaddpd %ymm0, %ymm12, %ymm12        # 1 + ...
    vmovapd %ymm12, %ymm8
    vaddpd m_eps(%rip), %ymm9, %ymm12
    vdivpd %ymm12, %ymm11, %ymm12
    vaddpd %ymm0, %ymm12, %ymm12
    vmovapd %ymm12, %ymm9
    vaddpd m_eps(%rip), %ymm10, %ymm12
    vdivpd %ymm12, %ymm11, %ymm12
    vaddpd %ymm0, %ymm12, %ymm12
    vmovapd %ymm12, %ymm10

    # ---- up  (weights 0.1, 0.6, 0.3) -------------------------------
    vmulpd m_010(%rip), %ymm8, %ymm11   # a1 = 0.1*b1
    vmulpd m_060(%rip), %ymm9, %ymm14   # a2 = 0.6*b2
    vaddpd %ymm14, %ymm11, %ymm11       # a1 + a2
    vmulpd m_030(%rip), %ymm10, %ymm14  # a3 = 0.3*b3
    vaddpd %ymm14, %ymm11, %ymm11
    vdivpd %ymm11, %ymm0, %ymm12        # inv = 1/(a1+a2+a3)
    vmulpd m_010(%rip), %ymm8, %ymm14
    vmulpd %ymm12, %ymm14, %ymm14       # inv * a1
    vmulpd m_t26(%rip), %ymm3, %ymm15   # (2/6)*s0
    vmulpd m_n76(%rip), %ymm4, %ymm11   # (-7/6)*s1
    vaddpd %ymm11, %ymm15, %ymm15
    vmulpd m_e116(%rip), %ymm5, %ymm11  # (11/6)*s2
    vaddpd %ymm11, %ymm15, %ymm15
    vmulpd %ymm15, %ymm14, %ymm13       # term1
    vmulpd m_060(%rip), %ymm9, %ymm14
    vmulpd %ymm12, %ymm14, %ymm14       # inv * a2
    vmulpd m_n16(%rip), %ymm4, %ymm15   # (-1/6)*s1
    vmulpd m_56(%rip), %ymm5, %ymm11    # (5/6)*s2
    vaddpd %ymm11, %ymm15, %ymm15
    vmulpd m_t26(%rip), %ymm6, %ymm11   # (2/6)*s3
    vaddpd %ymm11, %ymm15, %ymm15
    vmulpd %ymm15, %ymm14, %ymm14       # term2
    vaddpd %ymm14, %ymm13, %ymm13
    vmulpd m_030(%rip), %ymm10, %ymm11
    vmulpd %ymm12, %ymm11, %ymm11       # inv * a3
    vmulpd m_t26(%rip), %ymm5, %ymm15   # (2/6)*s2
    vmulpd m_56(%rip), %ymm6, %ymm14    # (5/6)*s3
    vaddpd %ymm14, %ymm15, %ymm15
    vmulpd m_n16(%rip), %ymm7, %ymm14   # (-1/6)*s4
    vaddpd %ymm14, %ymm15, %ymm15
    vmulpd %ymm15, %ymm11, %ymm11       # term3
    vaddpd %ymm11, %ymm13, %ymm13       # linear part of up
    vmulpd %ymm1, %ymm13, %ymm14        # f * up
    vmulpd %ymm2, %ymm5, %ymm15         # (1-f) * s2
    vaddpd %ymm15, %ymm14, %ymm13       # up

    # ---- um  (weights 0.3, 0.6, 0.1) --------------------------------
    vmulpd m_030(%rip), %ymm8, %ymm11   # a1 = 0.3*b1
    vmulpd m_060(%rip), %ymm9, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    vmulpd m_010(%rip), %ymm10, %ymm14  # a3 = 0.1*b3
    vaddpd %ymm14, %ymm11, %ymm11
    vdivpd %ymm11, %ymm0, %ymm12
    vmulpd m_030(%rip), %ymm8, %ymm14
    vmulpd %ymm12, %ymm14, %ymm14       # inv * a1
    vmulpd m_n16(%rip), %ymm3, %ymm15   # (-1/6)*s0
    vmulpd m_56(%rip), %ymm4, %ymm11    # (5/6)*s1
    vaddpd %ymm11, %ymm15, %ymm15
    vmulpd m_t26(%rip), %ymm5, %ymm11   # (2/6)*s2
    vaddpd %ymm11, %ymm15, %ymm15
    vmulpd %ymm15, %ymm14, %ymm15       # term1 -> um accumulator
    vmulpd m_060(%rip), %ymm9, %ymm14
    vmulpd %ymm12, %ymm14, %ymm14       # inv * a2
    vmulpd m_t26(%rip), %ymm4, %ymm11   # (2/6)*s1
    vmulpd m_56(%rip), %ymm5, %ymm3     # (5/6)*s2   (s0 dead, ymm3 = temp)
    vaddpd %ymm3, %ymm11, %ymm11
    vmulpd m_n16(%rip), %ymm6, %ymm3    # (-1/6)*s3
    vaddpd %ymm3, %ymm11, %ymm11
    vmulpd %ymm11, %ymm14, %ymm14       # term2
    vaddpd %ymm14, %ymm15, %ymm15
    vmulpd m_010(%rip), %ymm10, %ymm14
    vmulpd %ymm12, %ymm14, %ymm14       # inv * a3
    vmulpd m_e116(%rip), %ymm5, %ymm11  # (11/6)*s2
    vmulpd m_n76(%rip), %ymm6, %ymm3    # (-7/6)*s3
    vaddpd %ymm3, %ymm11, %ymm11
    vmulpd m_t26(%rip), %ymm7, %ymm3    # (2/6)*s4
    vaddpd %ymm3, %ymm11, %ymm11
    vmulpd %ymm11, %ymm14, %ymm11       # term3
    vaddpd %ymm11, %ymm15, %ymm15       # linear part of um
    vmulpd %ymm1, %ymm15, %ymm11        # f * um
    vmulpd %ymm2, %ymm5, %ymm3          # (1-f) * s2
    vaddpd %ymm3, %ymm11, %ymm15        # um

    # ---- limiter: if (up-s2)*(s2-um) <= 0 -> both = s2 --------------
    vsubpd %ymm5, %ymm13, %ymm3         # up - s2
    vsubpd %ymm15, %ymm5, %ymm4         # s2 - um
    vmulpd %ymm4, %ymm3, %ymm3
    vcmppd $2, m_zero(%rip), %ymm3, %ymm4   # mask = <= 0
    vblendvpd %ymm4, %ymm5, %ymm13, %ymm13  # up  = mask ? s2 : up
    vblendvpd %ymm4, %ymm5, %ymm15, %ymm15  # um  = mask ? s2 : um

    # ---- positive-variable floors on lane 0 -------------------------
    vbroadcastsd \FLROFF(%rsp), %ymm7
    vmovapd %ymm13, %ymm3
    vmaxsd %xmm7, %xmm3, %xmm3
    vpblendd $0x03, %ymm3, %ymm13, %ymm13
    vmovapd %ymm15, %ymm3
    vmaxsd %xmm7, %xmm3, %xmm3
    vpblendd $0x03, %ymm3, %ymm15, %ymm15

    # ---- stores ------------------------------------------------------
.if \TAIL
    vextractf128 $0, %ymm13, %xmm3
    vmovsd %xmm3, \SOFF(%r8)
    vmovhpd %xmm3, \SOFF+8(%r8)
    vextractf128 $1, %ymm13, %xmm3
    vmovsd %xmm3, \SOFF+16(%r8)
    vextractf128 $0, %ymm15, %xmm3
    vmovsd %xmm3, \SOFF(%rcx)
    vmovhpd %xmm3, \SOFF+8(%rcx)
    vextractf128 $1, %ymm15, %xmm3
    vmovsd %xmm3, \SOFF+16(%rcx)
.else
    vmovups %ymm13, \SOFF(%r8)
    vmovups %ymm15, \SOFF(%rcx)
.endif
.endm

# -------------------------------------------------------------------
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#   rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
# -------------------------------------------------------------------
spark_weno:
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)                # save smalldens
    vmovsd %xmm1, 8(%rsp)               # save smallpres
    vmovaps m_one(%rip), %ymm0          # ymm0 = 1.0
    movq  %rdi, %r11                    # main-loop count = n-1
    subq  $1, %r11
    jz    .Ltail
.Lloop:
    vbroadcastsd (%rdx), %ymm1          # f = flat[i]
    vsubpd  %ymm1, %ymm0, %ymm2         # 1 - f
    WENO_VEC 0,  0, 0,  0, 0            # variables 0..3 (dens..velz)
    WENO_VEC 32, 1, 32, 8, 0            # variables 4..6 (+ dummy lane)
    addq $56, %rsi
    addq $8,  %rdx
    addq $56, %rcx                      # note: the 4th lane of the vector-B
    addq $56, %r8                       # store is rewritten by the next cell
    subq $1, %r11
    jne  .Lloop
.Ltail:
    vbroadcastsd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm2
    WENO_VEC 0,  0, 0,  0, 0
    WENO_VEC 32, 1, 32, 8, 1            # store only the 3 real doubles
    vzeroupper
    addq $32, %rsp
    ret
    .size spark_weno, .-spark_weno

# -------------------------------------------------------------------
# 32-byte broadcast constants
# -------------------------------------------------------------------
    .section .rodata
    .align 32
m_one:
    .double 1.0, 1.0, 1.0, 1.0
m_eps:
    .double 1e-36, 1e-36, 1e-36, 1e-36
m_abs:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
m_e1312:
    .double 1.0833333333333333, 1.0833333333333333
    .double 1.0833333333333333, 1.0833333333333333
m_quarter:
    .double 0.25, 0.25, 0.25, 0.25
m_t26:
    .double 0.3333333333333333, 0.3333333333333333
    .double 0.3333333333333333, 0.3333333333333333
m_n16:
    .double -0.16666666666666666, -0.16666666666666666
    .double -0.16666666666666666, -0.16666666666666666
m_56:
    .double 0.8333333333333334, 0.8333333333333334
    .double 0.8333333333333334, 0.8333333333333334
m_e116:
    .double 1.8333333333333333, 1.8333333333333333
    .double 1.8333333333333333, 1.8333333333333333
m_n76:
    .double -1.1666666666666667, -1.1666666666666667
    .double -1.1666666666666667, -1.1666666666666667
m_010:
    .double 0.1, 0.1, 0.1, 0.1
m_060:
    .double 0.6, 0.6, 0.6, 0.6
m_030:
    .double 0.3, 0.3, 0.3, 0.3
m_zero:
    .double 0.0, 0.0, 0.0, 0.0
