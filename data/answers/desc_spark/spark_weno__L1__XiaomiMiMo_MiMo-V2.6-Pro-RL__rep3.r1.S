#
# spark_weno  --  5th order WENO face reconstruction (x86-64, System V ABI)
#
#   void spark_weno(long n,
#                   const double *q,
#                   const double *flat,
#                   double smalldens,
#                   double smallpres,
#                   double *qm,
#                   double *qp);
#
# Register map:
#   rdi  = remaining cell count
#   rsi  = q   pointer for the current 5-cell block (cells i-2 .. i+2)
#   rdx  = flat pointer for the current cell
#   rcx  = qm  pointer for the current cell
#   r8   = qp  pointer for the current cell
#   r9d  = group counter (2 -> variables 0..3, 1 -> variables 3..6)
#
#   ymm0..ymm4 = s0..s4 (4 variables at a time)
#   ymm5       = flat[i],  ymm6 = 1 - flat[i]
#   ymm7..ymm9 = c1..c3
#   ymm10..12  = w1..w3
#   ymm13      = right face value,  ymm15 = left face value
#   ymm14      = scratch
#   (%rsp)     = smalldens,  8(%rsp) = smallpres
#
# A cell holds 7 doubles (56 bytes).  Two 4-wide vector passes per cell
# cover variables 0..3 and 3..6 (variable 3 is computed twice, identically).
#

    .section .rodata

    .p2align 5
.LCone:     .double 1.0, 1.0, 1.0, 1.0
    .p2align 5
.LC13_12:   .double 1.0833333333333333, 1.0833333333333333, \
                    1.0833333333333333, 1.0833333333333333
    .p2align 5
.LC1_4:     .double 0.25, 0.25, 0.25, 0.25
    .p2align 5
.LC3:       .double 3.0, 3.0, 3.0, 3.0
    .p2align 5
.LC4:       .double 4.0, 4.0, 4.0, 4.0
    .p2align 5
.LC5:       .double 5.0, 5.0, 5.0, 5.0
    .p2align 5
.LC6:       .double 6.0, 6.0, 6.0, 6.0
    .p2align 5
.LC7:       .double 7.0, 7.0, 7.0, 7.0
    .p2align 5
.LC11:      .double 11.0, 11.0, 11.0, 11.0
    .p2align 5
.LCeps:     .double 1e-36, 1e-36, 1e-36, 1e-36
    .p2align 5
.LC01:      .double 0.1, 0.1, 0.1, 0.1
    .p2align 5
.LC03:      .double 0.3, 0.3, 0.3, 0.3
    .p2align 5
.LC06:      .double 0.6, 0.6, 0.6, 0.6
    .p2align 5
.LCabs:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff, \
                   0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 5
.LCzero:    .double 0.0, 0.0, 0.0, 0.0
    .p2align 5
.LCones:    .quad -1, -1, -1, -1

    .text
    .p2align 4
    .globl  spark_weno
    .type   spark_weno, @function
spark_weno:
    # keep the two "small" values; xmm0/xmm1 are reused by scalar code
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)            # smalldens
    vmovsd  %xmm1, 8(%rsp)           # smallpres

    test    %rdi, %rdi
    jle     .Lret

.Lcell:
    # flat[i] and (1 - flat[i])
    vbroadcastsd (%rdx), %ymm5
    vmovapd .LCone(%rip), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6              # 1 - flat[i]

    movl    $2, %r9d                          # two variable groups

    # ---------------------------------------------------------------
.Lgroup:
    # s0..s4 : 4 variables of cells i-2 .. i+2
    vmovupd (%rsi),          %ymm0            # cell i-2
    vmovupd 56(%rsi),        %ymm1            # cell i-1
    vmovupd 112(%rsi),       %ymm2            # cell i
    vmovupd 168(%rsi),       %ymm3            # cell i+1
    vmovupd 224(%rsi),       %ymm4            # cell i+2

    # ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---------
    vaddpd  %ymm1, %ymm1, %ymm15             # 2*s1
    vsubpd  %ymm15, %ymm0, %ymm15            # s0 - 2*s1
    vaddpd  %ymm2, %ymm15, %ymm15            # s0 - 2*s1 + s2
    vmulpd  %ymm15, %ymm15, %ymm15
    vmulpd  .LC13_12(%rip), %ymm15, %ymm15
    vmulpd  .LC4(%rip), %ymm1, %ymm14        # 4*s1
    vsubpd  %ymm14, %ymm0, %ymm14            # s0 - 4*s1
    vmulpd  .LC3(%rip), %ymm2, %ymm13        # 3*s2
    vaddpd  %ymm13, %ymm14, %ymm14           # s0 - 4*s1 + 3*s2
    vmulpd  %ymm14, %ymm14, %ymm14
    vmulpd  .LC1_4(%rip), %ymm14, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm7            # b1

    # ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ----------------
    vaddpd  %ymm2, %ymm2, %ymm15             # 2*s2
    vsubpd  %ymm15, %ymm1, %ymm15            # s1 - 2*s2
    vaddpd  %ymm3, %ymm15, %ymm15            # s1 - 2*s2 + s3
    vmulpd  %ymm15, %ymm15, %ymm15
    vmulpd  .LC13_12(%rip), %ymm15, %ymm15
    vsubpd  %ymm3, %ymm1, %ymm14             # s1 - s3
    vmulpd  %ymm14, %ymm14, %ymm14
    vmulpd  .LC1_4(%rip), %ymm14, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm8            # b2

    # ---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ---------
    vaddpd  %ymm3, %ymm3, %ymm15             # 2*s3
    vsubpd  %ymm15, %ymm2, %ymm15            # s2 - 2*s3
    vaddpd  %ymm4, %ymm15, %ymm15            # s2 - 2*s3 + s4
    vmulpd  %ymm15, %ymm15, %ymm15
    vmulpd  .LC13_12(%rip), %ymm15, %ymm15
    vmulpd  .LC3(%rip), %ymm2, %ymm14        # 3*s2
    vmulpd  .LC4(%rip), %ymm3, %ymm13        # 4*s3
    vsubpd  %ymm13, %ymm14, %ymm14           # 3*s2 - 4*s3
    vaddpd  %ymm4, %ymm14, %ymm14            # + s4
    vmulpd  %ymm14, %ymm14, %ymm14
    vmulpd  .LC1_4(%rip), %ymm14, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm9            # b3

    # ---- tau = |b1 - b3| ------------------------------------------
    vsubpd  %ymm9, %ymm7, %ymm10
    vandpd  .LCabs(%rip), %ymm10, %ymm10     # tau

    # ---- c_k = 1 + tau/(b_k + 1e-36) ------------------------------
    vaddpd  .LCeps(%rip), %ymm7, %ymm7
    vdivpd  %ymm7, %ymm10, %ymm7
    vaddpd  .LCone(%rip), %ymm7, %ymm7       # c1
    vaddpd  .LCeps(%rip), %ymm8, %ymm8
    vdivpd  %ymm8, %ymm10, %ymm8
    vaddpd  .LCone(%rip), %ymm8, %ymm8       # c2
    vaddpd  .LCeps(%rip), %ymm9, %ymm9
    vdivpd  %ymm9, %ymm10, %ymm9
    vaddpd  .LCone(%rip), %ymm9, %ymm9       # c3

    # ---- right face: weights (0.1, 0.6, 0.3) ----------------------
    vmulpd  .LC01(%rip), %ymm7, %ymm10       # a1 = 0.1*c1
    vmulpd  .LC06(%rip), %ymm8, %ymm11       # a2 = 0.6*c2
    vmulpd  .LC03(%rip), %ymm9, %ymm12       # a3 = 0.3*c3
    vaddpd  %ymm11, %ymm10, %ymm13
    vaddpd  %ymm12, %ymm13, %ymm13           # a1+a2+a3
    vdivpd  %ymm13, %ymm10, %ymm10           # w1
    vdivpd  %ymm13, %ymm11, %ymm11           # w2
    vdivpd  %ymm13, %ymm12, %ymm12           # w3

    # ---- right face value -----------------------------------------
    vaddpd  %ymm0, %ymm0, %ymm14             # 2*s0
    vmulpd  .LC7(%rip), %ymm1, %ymm15        # 7*s1
    vsubpd  %ymm15, %ymm14, %ymm14           # 2*s0 - 7*s1
    vmulpd  .LC11(%rip), %ymm2, %ymm15       # 11*s2
    vaddpd  %ymm15, %ymm14, %ymm14           # 2*s0 - 7*s1 + 11*s2
    vmulpd  %ymm10, %ymm14, %ymm14           # w1 * (...)
    vdivpd  .LC6(%rip), %ymm14, %ymm14       # / 6
    vmovapd %ymm14, %ymm13                   # accumulate

    vmulpd  .LC5(%rip), %ymm2, %ymm14        # 5*s2
    vsubpd  %ymm1, %ymm14, %ymm14            # -s1 + 5*s2
    vaddpd  %ymm3, %ymm3, %ymm15             # 2*s3
    vaddpd  %ymm15, %ymm14, %ymm14           # -s1 + 5*s2 + 2*s3
    vmulpd  %ymm11, %ymm14, %ymm14           # w2 * (...)
    vdivpd  .LC6(%rip), %ymm14, %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13

    vaddpd  %ymm2, %ymm2, %ymm15             # 2*s2
    vmulpd  .LC5(%rip), %ymm3, %ymm14        # 5*s3
    vaddpd  %ymm14, %ymm15, %ymm15           # 2*s2 + 5*s3
    vsubpd  %ymm4, %ymm15, %ymm15            # 2*s2 + 5*s3 - s4
    vmulpd  %ymm12, %ymm15, %ymm15           # w3 * (...)
    vdivpd  .LC6(%rip), %ymm15, %ymm15
    vaddpd  %ymm15, %ymm13, %ymm13

    # r = f*r + (1-f)*s2
    vmulpd  %ymm5, %ymm13, %ymm13
    vmulpd  %ymm6, %ymm2, %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13           # r

    # ---- left face: weights (0.3, 0.6, 0.1) -----------------------
    vmulpd  .LC03(%rip), %ymm7, %ymm10       # a1 = 0.3*c1
    vmulpd  .LC06(%rip), %ymm8, %ymm11       # a2 = 0.6*c2
    vmulpd  .LC01(%rip), %ymm9, %ymm12       # a3 = 0.1*c3
    vaddpd  %ymm11, %ymm10, %ymm14
    vaddpd  %ymm12, %ymm14, %ymm14           # a1+a2+a3
    vdivpd  %ymm14, %ymm10, %ymm10           # w1
    vdivpd  %ymm14, %ymm11, %ymm11           # w2
    vdivpd  %ymm14, %ymm12, %ymm12           # w3

    # ---- left face value ------------------------------------------
    vmulpd  .LC5(%rip), %ymm1, %ymm15        # 5*s1
    vsubpd  %ymm0, %ymm15, %ymm15            # -s0 + 5*s1
    vaddpd  %ymm2, %ymm2, %ymm14             # 2*s2
    vaddpd  %ymm14, %ymm15, %ymm15           # -s0 + 5*s1 + 2*s2
    vmulpd  %ymm10, %ymm15, %ymm15           # w1 * (...)
    vdivpd  .LC6(%rip), %ymm15, %ymm15       # / 6

    vaddpd  %ymm1, %ymm1, %ymm14             # 2*s1
    vmulpd  .LC5(%rip), %ymm2, %ymm10        # 5*s2
    vaddpd  %ymm10, %ymm14, %ymm14           # 2*s1 + 5*s2
    vsubpd  %ymm3, %ymm14, %ymm14            # 2*s1 + 5*s2 - s3
    vmulpd  %ymm11, %ymm14, %ymm14           # w2 * (...)
    vdivpd  .LC6(%rip), %ymm14, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm15

    vmulpd  .LC11(%rip), %ymm2, %ymm14       # 11*s2
    vmulpd  .LC7(%rip), %ymm3, %ymm10        # 7*s3
    vsubpd  %ymm10, %ymm14, %ymm14           # 11*s2 - 7*s3
    vaddpd  %ymm4, %ymm4, %ymm10             # 2*s4
    vaddpd  %ymm10, %ymm14, %ymm14           # 11*s2 - 7*s3 + 2*s4
    vmulpd  %ymm12, %ymm14, %ymm14           # w3 * (...)
    vdivpd  .LC6(%rip), %ymm14, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm15

    # l = f*l + (1-f)*s2
    vmulpd  %ymm5, %ymm15, %ymm15
    vmulpd  %ymm6, %ymm2, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm15           # l

    # ---- limiter: if (r-s2)*(s2-l) <= 0 then r = l = s2 -----------
    vsubpd  %ymm2, %ymm13, %ymm14            # r - s2
    vsubpd  %ymm15, %ymm2, %ymm10            # s2 - l
    vmulpd  %ymm10, %ymm14, %ymm14           # product
    vcmppd  $2, .LCzero(%rip), %ymm14, %ymm10 # mask = (product <= 0)

    vandpd  %ymm10, %ymm2, %ymm14            # s2 & mask
    vpxor   .LCones(%rip), %ymm10, %ymm10    # ~mask
    vandpd  %ymm10, %ymm13, %ymm13           # r & ~mask
    vorpd   %ymm14, %ymm13, %ymm13           # right face
    vandpd  %ymm10, %ymm15, %ymm15           # l & ~mask
    vorpd   %ymm14, %ymm15, %ymm15           # left face

    # ---- write results --------------------------------------------
    vmovupd %ymm15, (%rcx)                    # qm: left face
    vmovupd %ymm13, (%r8)                     # qp: right face

    # ---- floors: density in group 1, pressure in group 2 ----------
    cmpl    $2, %r9d
    jne     .LpresFloor

    vmovsd  (%rcx), %xmm2                     # density (qm)
    vmaxsd  (%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    vmovsd  (%r8), %xmm2                      # density (qp)
    vmaxsd  (%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    jmp     .LnextGroup

.LpresFloor:
    vmovsd  8(%rcx), %xmm2                    # pressure (qm)
    vmaxsd  8(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 8(%rcx)
    vmovsd  8(%r8), %xmm2                     # pressure (qp)
    vmaxsd  8(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 8(%r8)

.LnextGroup:
    addq    $24, %rsi                         # next variable group
    addq    $24, %rcx
    addq    $24, %r8
    decq    %r9
    jne     .Lgroup

    addq    $8, %rsi                          # next cell (24+24+8 = 56)
    addq    $8, %rcx
    addq    $8, %r8
    addq    $8, %rdx
    decq    %rdi
    jne     .Lcell

.Lret:
    vzeroupper
    addq    $16, %rsp
    ret

    .size   spark_weno, .-spark_weno
