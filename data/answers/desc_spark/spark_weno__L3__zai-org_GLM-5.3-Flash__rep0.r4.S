# spark_weno: fifth-order WENO-Z face reconstruction with flattening and floors
# GNU assembler, AT&T syntax, x86-64 (AVX scalar-double arithmetic)
#
# Args: rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
#       rcx = qm, r8 = qp

    .text
    .globl  spark_weno
    .type   spark_weno, @function

spark_weno:
    vmovsd  %xmm0, %xmm0, %xmm14        # smalldens
    vmovsd  %xmm1, %xmm1, %xmm15        # smallpres
    movq    %r8, %r10                   # qp pointer
    movq    %rcx, %r9                   # qm pointer
    leaq    (%rdi,%rdi,2), %r11         # 3n
    leaq    (%r11,%rdi,4), %rdi         # rdi = 7n total variable-iterations
    leaq    112(%rsi), %rsi             # rsi -> s2 of cell 0, variable 0
    xorl    %r8d, %r8d                  # r8d = variable index within cell (0..6)

.Lloop:
    # s0..s4 = cells i-2 .. i+2, current variable; %rsi points at s2
    vmovsd  -112(%rsi), %xmm0
    vmovsd  -56(%rsi),  %xmm1
    vmovsd  (%rsi),     %xmm2
    vmovsd  56(%rsi),   %xmm3
    vmovsd  112(%rsi),  %xmm4

    # ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ----
    vsubsd  %xmm1, %xmm0, %xmm8        # s0 - s1
    vsubsd  %xmm1, %xmm8, %xmm8        # s0 - 2s1
    vaddsd  %xmm2, %xmm8, %xmm8        # s0 - 2s1 + s2
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  LK1312(%rip), %xmm8, %xmm8
    vmulsd  LK4(%rip), %xmm1, %xmm9    # 4*s1
    vsubsd  %xmm9, %xmm0, %xmm9        # s0 - 4s1
    vmulsd  LK3(%rip), %xmm2, %xmm10   # 3*s2
    vaddsd  %xmm10, %xmm9, %xmm9       # s0 - 4s1 + 3s2
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  LK025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm5        # b1 -> xmm5

    # ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ----
    vsubsd  %xmm2, %xmm1, %xmm8        # s1 - s2
    vsubsd  %xmm2, %xmm8, %xmm8        # s1 - 2s2
    vaddsd  %xmm3, %xmm8, %xmm8        # s1 - 2s2 + s3
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  LK1312(%rip), %xmm8, %xmm8
    vsubsd  %xmm3, %xmm1, %xmm9        # s1 - s3
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  LK025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm6        # b2 -> xmm6

    # ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ----
    vsubsd  %xmm3, %xmm2, %xmm8        # s2 - s3
    vsubsd  %xmm3, %xmm8, %xmm8        # s2 - 2s3
    vaddsd  %xmm4, %xmm8, %xmm8        # s2 - 2s3 + s4
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  LK1312(%rip), %xmm8, %xmm8
    vmulsd  LK3(%rip), %xmm2, %xmm9    # 3*s2
    vmulsd  LK4(%rip), %xmm3, %xmm10   # 4*s3
    vsubsd  %xmm10, %xmm9, %xmm9       # 3s2 - 4s3
    vaddsd  %xmm4, %xmm9, %xmm9        # 3s2 - 4s3 + s4
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  LK025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm7        # b3 -> xmm7

    # ---- tau = |b1 - b3| ----
    vsubsd  %xmm7, %xmm5, %xmm8
    vmovsd  LKABS(%rip), %xmm9
    vandpd  %xmm9, %xmm8, %xmm8        # tau -> xmm8

    # ---- c_k = 1 + tau/(b_k + 1e-36) ----
    vaddsd  LCEPS(%rip), %xmm5, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  LONE(%rip), %xmm9, %xmm11  # c1 -> xmm11
    vaddsd  LCEPS(%rip), %xmm6, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  LONE(%rip), %xmm9, %xmm12  # c2 -> xmm12
    vaddsd  LCEPS(%rip), %xmm7, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vaddsd  LONE(%rip), %xmm9, %xmm13  # c3 -> xmm13

    # ---- right face: (0.1c1*(2s0-7s1+11s2) + 0.6c2*(-s1+5s2+2s3)
    #                   + 0.3c3*(2s2+5s3-s4)) / 6 / (0.1c1+0.6c2+0.3c3) ----
    vaddsd  %xmm0, %xmm0, %xmm5        # 2*s0
    vmulsd  LK7(%rip), %xmm1, %xmm8    # 7*s1
    vsubsd  %xmm8, %xmm5, %xmm5        # 2s0 - 7s1
    vmulsd  LK11(%rip), %xmm2, %xmm8   # 11*s2
    vaddsd  %xmm8, %xmm5, %xmm5
    vmulsd  %xmm11, %xmm5, %xmm5       # t1
    vmulsd  LK5(%rip), %xmm2, %xmm6    # 5*s2
    vsubsd  %xmm1, %xmm6, %xmm6        # -s1 + 5s2
    vaddsd  %xmm3, %xmm3, %xmm8        # 2*s3
    vaddsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm6, %xmm6       # t2
    vaddsd  %xmm2, %xmm2, %xmm7        # 2*s2
    vmulsd  LK5(%rip), %xmm3, %xmm8    # 5*s3
    vaddsd  %xmm8, %xmm7, %xmm7        # 2s2 + 5s3
    vsubsd  %xmm4, %xmm7, %xmm7        # 2s2 + 5s3 - s4
    vmulsd  %xmm13, %xmm7, %xmm7       # t3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    vmulsd  L1_6(%rip), %xmm5, %xmm5   # weighted sum / 6
    # denominator = 0.1c1 + 0.6c2 + 0.3c3
    vmulsd  L01(%rip), %xmm11, %xmm8
    vmulsd  L06(%rip), %xmm12, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  L03(%rip), %xmm13, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5        # raw right face -> xmm5

    # ---- left face: (0.3c1*(-s0+5s1+2s2) + 0.6c2*(2s1+5s2-s3)
    #                  + 0.1c3*(11s2-7s3+2s4)) / 6 / (0.3c1+0.6c2+0.1c3) ----
    vmulsd  LK5(%rip), %xmm1, %xmm6    # 5*s1
    vsubsd  %xmm0, %xmm6, %xmm6        # -s0 + 5s1
    vaddsd  %xmm2, %xmm2, %xmm8        # 2*s2
    vaddsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm11, %xmm6, %xmm6       # u1
    vaddsd  %xmm1, %xmm1, %xmm7        # 2*s1
    vmulsd  LK5(%rip), %xmm2, %xmm8    # 5*s2
    vaddsd  %xmm8, %xmm7, %xmm7        # 2s1 + 5s2
    vsubsd  %xmm3, %xmm7, %xmm7        # 2s1 + 5s2 - s3
    vmulsd  %xmm12, %xmm7, %xmm7       # u2
    vmulsd  LK11(%rip), %xmm2, %xmm9   # 11*s2
    vmulsd  LK7(%rip), %xmm3, %xmm8    # 7*s3
    vsubsd  %xmm8, %xmm9, %xmm9        # 11s2 - 7s3
    vaddsd  %xmm4, %xmm4, %xmm8        # 2*s4
    vaddsd  %xmm8, %xmm9, %xmm9        # 11s2 - 7s3 + 2s4
    vmulsd  %xmm13, %xmm9, %xmm9       # u3
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm9, %xmm6, %xmm6
    vmulsd  L1_6(%rip), %xmm6, %xmm6   # weighted sum / 6
    # denominator = 0.3c1 + 0.6c2 + 0.1c3
    vmulsd  L03(%rip), %xmm11, %xmm8
    vmulsd  L06(%rip), %xmm12, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  L01(%rip), %xmm13, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm6, %xmm6        # raw left face -> xmm6

    # ---- mix with cell value: face = f*face + (1-f)*s2 ----
    vmovsd  (%rdx), %xmm7              # flat[i]
    vmovsd  LONE(%rip), %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8        # 1 - f
    vmulsd  %xmm8, %xmm2, %xmm9        # (1-f)*s2
    vmulsd  %xmm7, %xmm5, %xmm10       # f*R
    vaddsd  %xmm10, %xmm9, %xmm9       # mixed right -> xmm9
    vmulsd  %xmm8, %xmm2, %xmm10       # (1-f)*s2
    vmulsd  %xmm7, %xmm6, %xmm11       # f*L
    vaddsd  %xmm11, %xmm10, %xmm10     # mixed left -> xmm10

    # ---- limiter: if (R - s2)*(s2 - L) <= 0, both = s2 ----
    vsubsd  %xmm2, %xmm9, %xmm11       # R - s2
    vsubsd  %xmm10, %xmm2, %xmm12      # s2 - L
    vmulsd  %xmm12, %xmm11, %xmm11     # product
    vxorpd  %xmm12, %xmm12, %xmm12
    vcomisd %xmm12, %xmm11
    jbe     .Lflat2                    # product <= 0 (or NaN comisd: CF=1)
    jmp     .Lafterlim
.Lflat2:
    vmovsd  %xmm2, %xmm2, %xmm9
    vmovsd  %xmm2, %xmm2, %xmm10
.Lafterlim:
    # ---- floors: density (v==0) >= smalldens, pressure (v==4) >= smallpres ----
    # (vmaxpd used because vmaxsd requires AVX-512; lane 0 is what we store)
    testl   %r8d, %r8d
    jne     .Lchkpres
    vmaxpd  %xmm14, %xmm9, %xmm9
    vmaxpd  %xmm14, %xmm10, %xmm10
    jmp     .Lstore
.Lchkpres:
    cmpl    $4, %r8d
    jne     .Lstore
    vmaxpd  %xmm15, %xmm9, %xmm9
    vmaxpd  %xmm15, %xmm10, %xmm10
.Lstore:
    vmovsd  %xmm9,  (%r10)             # qp: right face
    vmovsd  %xmm10, (%r9)              # qm: left face
    addq    $8, %rsi
    addq    $8, %r9
    addq    $8, %r10
    addl    $1, %r8d
    cmpl    $7, %r8d
    jne     .Lnext
    xorl    %r8d, %r8d                 # new cell: reset variable index
    addq    $8, %rdx                   # advance flat pointer once per cell
.Lnext:
    decq    %rdi
    jne     .Lloop
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .align  16
LK1312: .double 1.0833333333333333     # 13/12
L1_6:   .double 0.16666666666666666    # 1/6
L01:    .double 0.1
L06:    .double 0.6
L03:    .double 0.3
LCEPS:  .double 1e-36
LONE:   .double 1.0
LK025:  .double 0.25
LK3:    .double 3.0
LK4:    .double 4.0
LK5:    .double 5.0
LK7:    .double 7.0
LK11:   .double 11.0
LKABS:  .quad  0x7fffffffffffffff      # abs mask for doubles
        .quad  0x7fffffffffffffff      # (padding: vandpd reads 16 bytes)
