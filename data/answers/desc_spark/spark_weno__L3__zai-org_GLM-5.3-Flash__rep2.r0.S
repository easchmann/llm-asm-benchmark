# ---------------------------------------------------------------------------
# spark_weno(n, q, flat, smalldens, smallpres, qm, qp)
#
#   rdi = n                 xmm0 = smalldens
#   rsi = q                 xmm1 = smallpres
#   rdx = flat              rcx  = qm        r8 = qp
#
# Fifth-order WENO-Z reconstruction at both faces of every cell.
# Vectorised AVX over the 7 state variables (lane 7 is scratch).
# Scalar section, GNU as, AT&T syntax. No FMA3 needed (AVX1 only).
# ---------------------------------------------------------------------------
    .section .rodata
    .align 16
.LCtwo:      .double 2.0
.LCthree:    .double 3.0
.LCfour:     .double 4.0
.LCfive:     .double 5.0
.LCseven:    .double 7.0
.LCeleven:   .double 11.0
.LCone:      .double 1.0
.LCsix:      .double 6.0
.LCquarter:  .double 0.25
.LCt1312:    .double 1.0833333333333333      # 13/12
.LCsixth:    .double 0.16666666666666666     # 1/6
.LCeps:      .double 1e-36
.LCabs:      .quad 0x7fffffffffffffff        # |x| mask, 4 lanes
             .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff
.LCneginf:   .quad 0xfff0000000000000        # -inf, 4 lanes
             .quad 0xfff0000000000000
             .quad 0xfff0000000000000
             .quad 0xfff0000000000000
.LCmask:     .double -1.0,-1.0,-1.0,-1.0,-1.0,-1.0,-1.0,0.0  # lanes 0..6 active

    .text
    .p2align 4
    .globl spark_weno
    .type  spark_weno,@function
spark_weno:
    sub     $32, %rsp                       # local slots for the two floors
    vmovsd  %xmm0, (%rsp)                   # smalldens
    vmovsd  %xmm1, 8(%rsp)                  # smallpres
    lea     -1(%rdi), %r9                   # index of last cell
    vmovupd .LCmask(%rip), %ymm15           # active-lane mask (loads/stores)
    xor     %eax, %eax                      # i = 0

.Lloop:
    # ---------------- load the five stencil cells (7 vars + scratch lane)
    vmovupd    (%rsi), %ymm0                # s0 = cell i-2
    vmovupd  56(%rsi), %ymm1                # s1 = cell i-1
    vmovupd 112(%rsi), %ymm2                # s2 = cell i
    vmovupd 168(%rsi), %ymm3                # s3 = cell i+1
    cmp     %r9, %rax
    je      .Llastcell
    vmovupd 224(%rsi), %ymm4                # s4 = cell i+2
    jmp     .Lhavestates
.Llastcell:                                 # cell i+2 == n+1: lane 7 would
    vmaskmovpd 224(%rsi), %ymm15, %ymm4     # read past q; mask it (-> 0)
.Lhavestates:

    # ---------------- smoothness measures
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    vaddpd   %ymm2, %ymm0, %ymm12           # s0 + s2
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm1, %ymm11           # 2*s1
    vsubpd   %ymm11, %ymm12, %ymm12         # t1
    vmovapd  %ymm0, %ymm13                  # s0
    vbroadcastsd .LCfour(%rip), %ymm7
    vmulpd   %ymm7, %ymm1, %ymm14           # 4*s1
    vsubpd   %ymm14, %ymm13, %ymm13
    vbroadcastsd .LCthree(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm14           # 3*s2
    vaddpd   %ymm14, %ymm13, %ymm13         # u1
    vmulpd   %ymm12, %ymm12, %ymm14         # t1^2
    vmulpd   %ymm13, %ymm13, %ymm13         # u1^2
    vbroadcastsd .LCquarter(%rip), %ymm7
    vmulpd   %ymm7, %ymm13, %ymm13
    vbroadcastsd .LCt1312(%rip), %ymm7
    vmulpd   %ymm7, %ymm14, %ymm14
    vaddpd   %ymm14, %ymm13, %ymm13         # b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    vaddpd   %ymm3, %ymm1, %ymm14           # s1 + s3
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm11           # 2*s2
    vsubpd   %ymm11, %ymm14, %ymm14         # t2
    vsubpd   %ymm3, %ymm1, %ymm11           # u2 = s1 - s3
    vmulpd   %ymm14, %ymm14, %ymm5
    vmulpd   %ymm11, %ymm11, %ymm11
    vbroadcastsd .LCquarter(%rip), %ymm7
    vmulpd   %ymm7, %ymm11, %ymm11
    vbroadcastsd .LCt1312(%rip), %ymm7
    vmulpd   %ymm7, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm11, %ymm12          # b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    vaddpd   %ymm4, %ymm2, %ymm5            # s2 + s4
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm3, %ymm6            # 2*s3
    vsubpd   %ymm6, %ymm5, %ymm5            # t3
    vbroadcastsd .LCthree(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm6            # 3*s2
    vbroadcastsd .LCfour(%rip), %ymm7
    vmulpd   %ymm7, %ymm3, %ymm11           # 4*s3
    vsubpd   %ymm11, %ymm6, %ymm6           # 3*s2 - 4*s3
    vaddpd   %ymm4, %ymm6, %ymm6            # u3
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm6, %ymm6, %ymm8
    vbroadcastsd .LCquarter(%rip), %ymm7
    vmulpd   %ymm7, %ymm8, %ymm8
    vbroadcastsd .LCt1312(%rip), %ymm7
    vmulpd   %ymm7, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm8, %ymm8            # b3

    # tau = |b1 - b3| ;  c_k = 1 + tau/(b_k + 1e-36)
    vsubpd   %ymm8, %ymm13, %ymm14
    vmovupd  .LCabs(%rip), %ymm7
    vandpd   %ymm7, %ymm14, %ymm14          # tau
    vbroadcastsd .LCeps(%rip), %ymm7
    vaddpd   %ymm7, %ymm13, %ymm13          # b1 + eps
    vaddpd   %ymm7, %ymm12, %ymm12          # b2 + eps
    vaddpd   %ymm7, %ymm8, %ymm8            # b3 + eps
    vbroadcastsd .LCone(%rip), %ymm7
    vdivpd   %ymm13, %ymm14, %ymm11
    vaddpd   %ymm7, %ymm11, %ymm11          # c1  (right w1 = c1)
    vdivpd   %ymm12, %ymm14, %ymm13
    vaddpd   %ymm7, %ymm13, %ymm13          # c2  -> below scaled by 6
    vdivpd   %ymm8,  %ymm14, %ymm12
    vaddpd   %ymm7, %ymm12, %ymm12          # c3  (left  w3 = c3)

    # weights scaled x10:  right: c1, 6*c2, 3*c3   left: 3*c1, 6*c2, c3
    vbroadcastsd .LCsix(%rip), %ymm7
    vmulpd   %ymm7, %ymm13, %ymm5           # 6*c2  (shared)
    vbroadcastsd .LCthree(%rip), %ymm7
    vmulpd   %ymm7, %ymm12, %ymm6           # 3*c3  (right w3)
    vmulpd   %ymm7, %ymm11, %ymm10          # 3*c1  (left  w1)

    # ---------------- right face
    # p0 = (2*s0 - 7*s1 + 11*s2)/6 ; racc = c1*p0 ; rden = c1
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm0, %ymm9
    vbroadcastsd .LCseven(%rip), %ymm7
    vmulpd   %ymm7, %ymm1, %ymm14
    vsubpd   %ymm14, %ymm9, %ymm9
    vbroadcastsd .LCeleven(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm14
    vaddpd   %ymm14, %ymm9, %ymm9
    vbroadcastsd .LCsixth(%rip), %ymm7
    vmulpd   %ymm7, %ymm9, %ymm9            # p0
    vmulpd   %ymm11, %ymm9, %ymm8           # racc = c1*p0
    vmovapd  %ymm11, %ymm13                 # rden = c1
    # p1 = (-s1 + 5*s2 + 2*s3)/6
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm3, %ymm14
    vbroadcastsd .LCfive(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm11
    vaddpd   %ymm11, %ymm14, %ymm14
    vsubpd   %ymm1, %ymm14, %ymm14
    vbroadcastsd .LCsixth(%rip), %ymm7
    vmulpd   %ymm7, %ymm14, %ymm14          # p1
    vmulpd   %ymm5, %ymm14, %ymm11
    vaddpd   %ymm11, %ymm8, %ymm8           # racc += 6*c2*p1
    vaddpd   %ymm5, %ymm13, %ymm13          # rden += 6*c2
    # p2 = (2*s2 + 5*s3 - s4)/6
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm14
    vbroadcastsd .LCfive(%rip), %ymm7
    vmulpd   %ymm7, %ymm3, %ymm11
    vaddpd   %ymm11, %ymm14, %ymm14
    vsubpd   %ymm4, %ymm14, %ymm14
    vbroadcastsd .LCsixth(%rip), %ymm7
    vmulpd   %ymm7, %ymm14, %ymm14          # p2
    vmulpd   %ymm6, %ymm14, %ymm11
    vaddpd   %ymm11, %ymm8, %ymm8           # racc += 3*c3*p2
    vaddpd   %ymm6, %ymm13, %ymm13          # rden += 3*c3
    vdivpd   %ymm13, %ymm8, %ymm8           # right face value

    # ---------------- left face
    # m0 = (-s0 + 5*s1 + 2*s2)/6 ; lacc = 3*c1*m0 ; lden = 3*c1
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm14
    vbroadcastsd .LCfive(%rip), %ymm7
    vmulpd   %ymm7, %ymm1, %ymm13
    vaddpd   %ymm13, %ymm14, %ymm14
    vsubpd   %ymm0, %ymm14, %ymm14
    vbroadcastsd .LCsixth(%rip), %ymm7
    vmulpd   %ymm7, %ymm14, %ymm14          # m0
    vmulpd   %ymm10, %ymm14, %ymm13         # lacc = 3*c1*m0
    vmovapd  %ymm10, %ymm11                 # lden = 3*c1
    # m1 = (2*s1 + 5*s2 - s3)/6
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm1, %ymm14
    vbroadcastsd .LCfive(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm9
    vaddpd   %ymm9, %ymm14, %ymm14
    vsubpd   %ymm3, %ymm14, %ymm14
    vbroadcastsd .LCsixth(%rip), %ymm7
    vmulpd   %ymm7, %ymm14, %ymm14          # m1
    vmulpd   %ymm5, %ymm14, %ymm9
    vaddpd   %ymm9, %ymm13, %ymm13          # lacc += 6*c2*m1
    vaddpd   %ymm5, %ymm11, %ymm11          # lden += 6*c2
    # m2 = (11*s2 - 7*s3 + 2*s4)/6
    vbroadcastsd .LCtwo(%rip), %ymm7
    vmulpd   %ymm7, %ymm4, %ymm14
    vbroadcastsd .LCseven(%rip), %ymm7
    vmulpd   %ymm7, %ymm3, %ymm9
    vsubpd   %ymm9, %ymm14, %ymm14
    vbroadcastsd .LCeleven(%rip), %ymm7
    vmulpd   %ymm7, %ymm2, %ymm9
    vaddpd   %ymm9, %ymm14, %ymm14
    vbroadcastsd .LCsixth(%rip), %ymm7
    vmulpd   %ymm7, %ymm14, %ymm14          # m2
    vmulpd   %ymm12, %ymm14, %ymm9
    vaddpd   %ymm9, %ymm13, %ymm13          # lacc += c3*m2
    vaddpd   %ymm12, %ymm11, %ymm11         # lden += c3
    vdivpd   %ymm11, %ymm13, %ymm9          # left face value

    # ---------------- blend with the cell value using flatness flat[i]
    vbroadcastsd (%rdx), %ymm7              # f
    vbroadcastsd .LCone(%rip), %ymm11
    vsubpd   %ymm7, %ymm11, %ymm12          # g = 1 - f
    vmulpd   %ymm12, %ymm2, %ymm11          # g*s2
    vmulpd   %ymm7, %ymm8, %ymm14           # f*right
    vaddpd   %ymm14, %ymm11, %ymm10         # right = f*right + g*s2
    vmulpd   %ymm12, %ymm2, %ymm11          # g*s2
    vmulpd   %ymm7, %ymm9, %ymm14           # f*left
    vaddpd   %ymm14, %ymm11, %ymm8          # left  = f*left  + g*s2

    # ---------------- if (right - s2)*(s2 - left) <= 0 -> both = s2
    vsubpd   %ymm2, %ymm10, %ymm11          # right - s2
    vsubpd   %ymm8,  %ymm2,  %ymm13         # s2 - left
    vmulpd   %ymm13, %ymm11, %ymm11         # product
    vpxor    %ymm13, %ymm13, %ymm13
    vcmppd   $2, %ymm13, %ymm11, %ymm13     # mask: product <= 0 (LE_OQ)
    vblendvpd %ymm13, %ymm2, %ymm10, %ymm10
    vblendvpd %ymm13, %ymm2, %ymm8,  %ymm8

    # ---------------- floors: lane0 density >= smalldens, lane4 pressure
    vbroadcastsd (%rsp),   %ymm7            # smalldens everywhere
    vbroadcastsd 8(%rsp),  %ymm12           # smallpres everywhere
    vblendpd $16, %ymm12, %ymm7, %ymm7      # lane4 <- smallpres
    vmovupd  .LCneginf(%rip), %ymm12
    vblendpd $238, %ymm12, %ymm7, %ymm7     # lanes 1,2,3,5,6,7 <- -inf
    vmaxpd   %ymm7, %ymm10, %ymm10
    vmaxpd   %ymm7, %ymm8,  %ymm8

    # ---------------- store 7 doubles (56 bytes) to qp (right) and qm (left)
    vmovupd      %ymm10, (%r8)              # elements 0..3
    vextractf128 $0, %ymm10, %xmm0
    vmovupd      %xmm0, 32(%r8)             # elements 4..5
    vextractf128 $1, %ymm10, %xmm0
    vmovsd       %xmm0, 48(%r8)             # element 6
    vmovupd      %ymm8, (%rcx)
    vextractf128 $0, %ymm8, %xmm0
    vmovupd      %xmm0, 32(%rcx)
    vextractf128 $1, %ymm8, %xmm0
    vmovsd       %xmm0, 48(%rcx)

    # ---------------- next cell
    add     $56, %rsi
    add     $56, %rcx
    add     $56, %r8
    add     $8,  %rdx
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lloop

    add     $32, %rsp
    ret
    .size spark_weno, .-spark_weno
