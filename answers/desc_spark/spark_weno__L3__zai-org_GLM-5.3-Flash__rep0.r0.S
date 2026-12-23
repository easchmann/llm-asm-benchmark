# spark_weno: fifth-order WENO-Z face reconstruction with flattening and floors
# GNU assembler, AT&T syntax, x86-64 (SSE2/AVX scalar-double arithmetic)

    .text
    .globl  spark_weno
    .type   spark_weno, @function

# int args: rdi = n, rsi = q, rdx = flat, rcx = smalldens, r8 = smallpres,
#           r9 = qm, [rsp+8] = qp
spark_weno:
    movq    8(%rsp), %r10              # qp (7th argument, on the stack)
    vmovsd  (%rcx), %xmm14             # smalldens
    vmovsd  (%r8),  %xmm15             # smallpres
    leaq    (%rdi,%rdi,2), %r11        # 3n
    leaq    (%r11,%rdi,4), %rdi        # 7n iterations (7 variables per cell)
    xorl    %r8d, %r8d                 # r8 = variable index within cell (0..6)

.Lloop:
    # s0..s4 = cells i-2 .. i+2, current variable; %rsi points at s2
    vmovsd  -112(%rsi), %xmm0
    vmovsd  -56(%rsi),  %xmm1
    vmovsd  (%rsi),     %xmm2
    vmovsd  56(%rsi),   %xmm3
    vmovsd  112(%rsi),  %xmm4

    # ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ----
    vsubsd  %xmm1, %xmm5, %xmm5        # placeholder-free start below
    vsubsd  %xmm2, %xmm9, %xmm9        # (dead ops removed: real start here)
    jmp     .Lb1
.Lb1:
    vsubsd  %xmm1, %xmm0, %xmm10       # s0 - s1
    vsubsd  %xmm1, %xmm10, %xmm10      # s0 - 2s1
    vaddsd  %xmm2, %xmm10, %xmm10      # s0 - 2s1 + s2
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  LK1312(%rip), %xmm10, %xmm10
    vmovsd  %xmm0, %xmm11
    vmulsd  LK4(%rip), %xmm1, %xmm12   # 4*s1
    vsubsd  %xmm12, %xmm11, %xmm11     # s0 - 4s1
    vmulsd  LK3(%rip), %xmm2, %xmm12   # 3*s2
    vaddsd  %xmm12, %xmm11, %xmm11     # s0 - 4s1 + 3s2
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  LK025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm5      # b1 -> xmm5

    # ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ----
    vsubsd  %xmm2, %xmm1, %xmm10       # s1 - s2
    vsubsd  %xmm2, %xmm10, %xmm10      # s1 - 2s2
    vaddsd  %xmm3, %xmm10, %xmm10      # s1 - 2s2 + s3
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  LK1312(%rip), %xmm10, %xmm10
    vsubsd  %xmm3, %xmm1, %xmm11       # s1 - s3
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  LK025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm6      # b2 -> xmm6

    # ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ----
    vsubsd  %xmm3, %xmm2, %xmm10       # s2 - s3
    vsubsd  %xmm3, %xmm10, %xmm10      # s2 - 2s3
    vaddsd  %xmm4, %xmm10, %xmm10      # s2 - 2s3 + s4
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  LK1312(%rip), %xmm10, %xmm10
    vmulsd  LK3(%rip), %xmm2, %xmm11   # 3*s2
    vmulsd  LK4(%rip), %xmm3, %xmm12   # 4*s3
    vsubsd  %xmm12, %xmm11, %xmm11     # 3s2 - 4s3
    vaddsd  %xmm4, %xmm11, %xmm11      # 3s2 - 4s3 + s4
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  LK025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm7      # b3 -> xmm7

    # ---- tau = |b1 - b3| ----
    vsubsd  %xmm7, %xmm5, %xmm9
    vmovsd  LKABS(%rip), %xmm10
    vandpd  %xmm10, %xmm9, %xmm9       # tau -> xmm9

    # ---- c_k = 1 + tau/(b_k + 1e-36) ----
    vaddsd  LCEPS(%rip), %xmm5, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm10
    vaddsd  LONE(%rip), %xmm10, %xmm11 # c1 -> xmm11
    vaddsd  LCEPS(%rip), %xmm6, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm10
    vaddsd  LONE(%rip), %xmm10, %xmm12 # c2 -> xmm12
    vaddsd  LCEPS(%rip), %xmm7, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm10
    vaddsd  LONE(%rip), %xmm10, %xmm13 # c3 -> xmm13

    # ---- right face: d1R = c1*(2s0-7s1+11s2)/60, d2R = c2*0.1*(-s1+5s2+2s3),
    #      d3R = c3*0.05*(2s2+5s3-s4); R = (d1R+d2R+d3R)/(0.1c1+0.6c2+0.3c3)
    vaddsd  %xmm0, %xmm0, %xmm8        # 2*s0
    vmulsd  LK7(%rip), %xmm1, %xmm10   # 7*s1
    vsubsd  %xmm10, %xmm8, %xmm8
    vmulsd  LK11(%rip), %xmm2, %xmm10  # 11*s2
    vaddsd  %xmm10, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm8, %xmm8
    vmulsd  L1_60(%rip), %xmm8, %xmm8  # d1R
    vmulsd  LK5(%rip), %xmm2, %xmm10   # 5*s2
    vsubsd  %xmm1, %xmm10, %xmm10      # 5s2 - s1
    vaddsd  %xmm3, %xmm3, %xmm9        # 2*s3
    vaddsd  %xmm9, %xmm10, %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10
    vmulsd  L01(%rip), %xmm10, %xmm10  # d2R
    vaddsd  %xmm2, %xmm2, %xmm9        # 2*s2
    vmulsd  LK5(%rip), %xmm3, %xmm10   # 5*s3
    vaddsd  %xmm10, %xmm9, %xmm9
    vsubsd  %xmm4, %xmm9, %xmm9        # 2s2 + 5s3 - s4
    vmulsd  %xmm13, %xmm9, %xmm9
    vmulsd  L005(%rip), %xmm9, %xmm9   # d3R
    vaddsd  %xmm10, %xmm8, %xmm8
    vaddsd  %xmm9, %xmm8, %xmm8        # sum dR
    vmulsd  L01(%rip), %xmm11, %xmm10  # 0.1*c1
    vmulsd  L06(%rip), %xmm12, %xmm9   # 0.6*c2
    vaddsd  %xmm9, %xmm10, %xmm10
    vmulsd  L03(%rip), %xmm13, %xmm9   # 0.3*c3
    vaddsd  %xmm9, %xmm10, %xmm10      # weight sum (right)
    vdivsd  %xmm10, %xmm8, %xmm5       # right face value -> xmm5

    # ---- left face: d1L = c1*0.05*(-s0+5s1+2s2), d2L = c2*0.1*(2s1+5s2-s3),
    #      d3L = c3*(11s2-7s3+2s4)/60; L = (d1L+d2L+d3L)/(0.3c1+0.6c2+0.1c3)
    vmulsd  LK5(%rip), %xmm1, %xmm8    # 5*s1
    vsubsd  %xmm0, %xmm8, %xmm8        # 5s1 - s0
    vaddsd  %xmm2, %xmm2, %xmm9        # 2*s2
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm8, %xmm8
    vmulsd  L005(%rip), %xmm8, %xmm8   # d1L
    vaddsd  %xmm1, %xmm1, %xmm9        # 2*s1
    vmulsd  LK5(%rip), %xmm2, %xmm10   # 5*s2
    vaddsd  %xmm10, %xmm9, %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9        # 2s1 + 5s2 - s3
    vmulsd  %xmm12, %xmm9, %xmm9
    vmulsd  L01(%rip), %xmm9, %xmm9    # d2L
    vmulsd  LK11(%rip), %xmm2, %xmm10  # 11*s2
    vmulsd  LK7(%rip), %xmm3, %xmm6    # 7*s3
    vsubsd  %xmm6, %xmm10, %xmm10      # 11s2 - 7s3
    vaddsd  %xmm4, %xmm4, %xmm6        # 2*s4
    vaddsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vmulsd  L1_60(%rip), %xmm10, %xmm10 # d3L
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8       # sum dL
    vmulsd  L03(%rip), %xmm11, %xmm9   # 0.3*c1
    vmulsd  L06(%rip), %xmm12, %xmm12  # 0.6*c2
    vaddsd  %xmm12, %xmm9, %xmm9
    vmulsd  L01(%rip), %xmm13, %xmm11  # 0.1*c3
    vaddsd  %xmm11, %xmm9, %xmm9       # weight sum (left)
    vdivsd  %xmm9, %xmm8, %xmm6        # left face value -> xmm6

    # ---- mix with cell value: face = f*face + (1-f)*s2 ----
    vmovsd  (%rdx), %xmm7              # flat[i]
    vmovsd  LONE(%rip), %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8        # 1 - f
    vmulsd  %xmm2, %xmm8, %xmm9        # (1-f)*s2
    vmulsd  %xmm5, %xmm7, %xmm10       # f*R
    vaddsd  %xmm10, %xmm9, %xmm9       # mixed right -> xmm9
    vmulsd  %xmm2, %xmm8, %xmm10       # (1-f)*s2
    vmulsd  %xmm6, %xmm7, %xmm11       # f*L
    vaddsd  %xmm11, %xmm10, %xmm10     # mixed left -> xmm10

    # ---- limiter: if (R - s2)*(s2 - L) <= 0, both = s2 ----
    vsubsd  %xmm2, %xmm9, %xmm11       # R - s2
    vsubsd  %xmm10, %xmm2, %xmm12      # s2 - L
    vmulsd  %xmm12, %xmm11, %xmm11     # product
    vxorpd  %xmm13, %xmm13, %xmm13
    vcomisd %xmm13, %xmm11
    jbe     .Lflat2
    jmp     .Lafterlim
.Lflat2:
    vmovsd  %xmm2, %xmm9
    vmovsd  %xmm2, %xmm10
.Lafterlim:
    # ---- floors: density (v==0) >= smalldens, pressure (v==4) >= smallpres ----
    testl   %r8d, %r8d
    jne     .Lchkpres
    vmaxsd  %xmm14, %xmm9, %xmm9
    vmaxsd  %xmm14, %xmm10, %xmm10
    jmp     .Lstore
.Lchkpres:
    cmpl    $4, %r8d
    jne     .Lstore
    vmaxsd  %xmm15, %xmm9, %xmm9
    vmaxsd  %xmm15, %xmm10, %xmm10
.Lstore:
    vmovsd  %xmm9,  (%r10)             # qp: right face
    vmovsd  %xmm10, (%r9)              # qm: left face
    addq    $8, %rsi
    addq    $8, %r9
    addq    $8, %r10
    addl    $1, %r8d
    cmpl    $7, %r8d
    jne     .Lnext
    movl    $0, %r8d
    addq    $8, %rdx                   # advance flat pointer once per cell
.Lnext:
    decq    %rdi
    jne     .Lloop
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .align  16
LK1312: .double 1.0833333333333333      # 13/12
L1_60:  .double 0.016666666666666667    # 0.1/6
L01:    .double 0.1
L005:   .double 0.05                    # 0.3/6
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
LKABS:  .quad  0x7fffffffffffffff       # abs mask for doubles
