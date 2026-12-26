.text
.globl spark_weno
spark_weno:
    # argument registers:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8  = qp

    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x48, %rsp

    # Save scalar args
    movsd  %xmm0, -24(%rbp)   # smalldens
    movsd  %xmm1, -32(%rbp)   # smallpres

    # constants
    # 13/12 = 1.0833333333333333
    # 1/4   = 0.25
    movsd  .L13_12(%rip), %xmm14
    movsd  .L1_4(%rip),   %xmm15
    # 1e-36 constant
    movsd  .L1e36(%rip), %xmm13
    # 1/6, 2/6, 5/6, 11/6 constants
    movsd  .L1_6(%rip),  %xmm12
    movsd  .L2_6(%rip),  %xmm11
    movsd  .L5_6(%rip),  %xmm10
    movsd  .L11_6(%rip), %xmm9

    # weighted coefficients 0.1, 0.6, 0.3
    movsd  .L0_1(%rip), %xmm8
    movsd  .L0_6(%rip), %xmm7
    movsd  .L0_3(%rip), %xmm6

    xor    %r9d, %r9d        # i = 0

.Li_loop:
    cmp    %rdi, %r9
    jae    .Lend_i

    # load flat[i]
    movsd  (%rdx,%r9,8), %xmm0
    movsd  %xmm0, -40(%rbp)   # f

    # prepare cell i arrays: we loop variables 0..6
    xor    %r10d, %r10d       # v = 0

.Lv_loop:
    cmp    $7, %r10d
    jae    .Lend_v

    # cell indices for q: i+2 is base offset
    lea    (%r9,%r9,2), %rax       # 3*i
    lea    (%rax,%rax,2), %rax     # 9*i  (we'll need 7*)
    add    %r10, %rax              # + v
    # wait: q offset = 7*(i+2)+v = 7*i + 14 + v
    # Better compute directly:
    mov    %r9, %r11
    imul   $7, %r11, %r11
    add    $14, %r11
    add    %r10, %r11
    # r11 = 7*i + 14 + v

    # load s0..s4 from q
    movsd  (%rsi,%r11,8), %xmm0    # s0 = q[i-2]
    movsd  -7*8(%rsi,%r11,8), %xmm1   # s1 = q[i-1]
    movsd  -14*8(%rsi,%r11,8), %xmm2  # s2 = q[i]
    # actually we need careful: q has +4 offset. Let's compute correctly.
    # q base for variable v, cell i = q[7*(i+2)+v] = q[7*i + 14 + v]
    # so offset in q = 7*i+14+v
    # for cell i-2: 7*(i-2+2)+v = 7*i+v
    # for cell i-1: 7*(i-1+2)+v = 7*i+7+v
    # for cell i:   7*i+14+v
    # for cell i+1: 7*i+21+v
    # for cell i+2: 7*i+28+v

    mov    %r9, %r11
    imul   $7, %r11, %r11           # 7*i
    add    %r10, %r11               # 7*i+v

    movsd  (%rsi,%r11,8), %xmm0     # s0
    lea    7(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm1     # s1
    lea    14(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm2     # s2
    lea    21(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm3     # s3
    lea    28(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm4     # s4

    # ---- compute b1 ----
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd  %xmm0, %xmm5
    movsd  %xmm1, %xmm6             # temp
    movsd  %xmm2, %xmm7

    # t1 = s0 - 2*s1 + s2
    movsd  %xmm1, %xmm8
    add    %xmm1, %xmm8             # 2*s1
    movsd  %xmm0, %xmm9
    sub    %xmm8, %xmm9
    add    %xmm2, %xmm9             # t1
    movsd  %xmm9, -48(%rbp)
    # square
    movsd  %xmm9, %xmm10
    mulsd  %xmm10, %xmm10           # t1^2
    mulsd  %xmm14, %xmm10           # *13/12
    # t2 = s0 - 4*s1 + 3*s2
    movsd  %xmm1, %xmm8
    add    %xmm1, %xmm8
    add    %xmm1, %xmm8
    add    %xmm1, %xmm8             # 4*s1
    movsd  %xmm0, %xmm9
    sub    %xmm8, %xmm9
    movsd  %xmm2, %xmm11
    add    %xmm2, %xmm11
    add    %xmm2, %xmm11            # 3*s2
    add    %xmm11, %xmm9            # t2
    movsd  %xmm9, %xmm11
    mulsd  %xmm11, %xmm11           # t2^2
    mulsd  %xmm15, %xmm11           # *1/4
    add    %xmm11, %xmm10           # b1
    movsd  %xmm10, -56(%rbp)        # store b1

    # ---- compute b2 ----
    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    # t3 = s1 - 2*s2 + s3
    movsd  %xmm2, %xmm5
    add    %xmm2, %xmm5             # 2*s2
    movsd  %xmm1, %xmm6
    sub    %xmm5, %xmm6
    add    %xmm3, %xmm6             # t3
    movsd  %xmm6, %xmm7
    mulsd  %xmm7, %xmm7             # t3^2
    mulsd  %xmm14, %xmm7            # *13/12
    # t4 = s1 - s3
    movsd  %xmm1, %xmm8
    sub    %xmm3, %xmm8             # t4
    movsd  %xmm8, %xmm9
    mulsd  %xmm9, %xmm9             # t4^2
    mulsd  %xmm15, %xmm9            # *1/4
    add    %xmm9, %xmm7             # b2
    movsd  %xmm7, -64(%rbp)

    # ---- compute b3 ----
    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    # t5 = s2 - 2*s3 + s4
    movsd  %xmm3, %xmm5
    add    %xmm3, %xmm5             # 2*s3
    movsd  %xmm2, %xmm6
    sub    %xmm5, %xmm6
    add    %xmm4, %xmm6             # t5
    movsd  %xmm6, %xmm7
    mulsd  %xmm7, %xmm7             # t5^2
    mulsd  %xmm14, %xmm7            # *13/12
    # t6 = 3*s2 - 4*s3 + s4
    movsd  %xmm2, %xmm8
    add    %xmm2, %xmm8
    add    %xmm2, %xmm8             # 3*s2
    movsd  %xmm3, %xmm9
    add    %xmm3, %xmm9
    add    %xmm3, %xmm9
    add    %xmm3, %xmm9             # 4*s3
    sub    %xmm9, %xmm8
    add    %xmm4, %xmm8             # t6
    movsd  %xmm8, %xmm9
    mulsd  %xmm9, %xmm9             # t6^2
    mulsd  %xmm15, %xmm9            # *1/4
    add    %xmm9, %xmm7             # b3
    movsd  %xmm7, -72(%rbp)

    # ---- tau = |b1 - b3| ----
    movsd  -56(%rbp), %xmm0
    movsd  -72(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, -80(%rbp)         # tau

    # ---- compute c1,c2,c3 ----
    # ck = 1 + tau/(bk + 1e-36)
    # we'll compute ak = dk * ck then normalize
    # For right face: d1=0.1, d2=0.6, d3=0.3
    # For left face : d1=0.3, d2=0.6, d3=0.1

    # Right face first
    # bk stored: -56, -64, -72
    movsd  -56(%rbp), %xmm0    # b1
    addsd  %xmm13, %xmm0       # +1e-36
    movsd  -80(%rbp), %xmm1    # tau
    divsd  %xmm0, %xmm1
    addsd  .L_1(%rip), %xmm1   # +1
    movsd  %xmm1, -88(%rbp)    # c1
    movsd  -64(%rbp), %xmm2
    addsd  %xmm13, %xmm2
    movsd  -80(%rbp), %xmm3
    divsd  %xmm2, %xmm3
    addsd  .L_1(%rip), %xmm3
    movsd  %xmm3, -96(%rbp)    # c2
    movsd  -72(%rbp), %xmm4
    addsd  %xmm13, %xmm4
    movsd  -80(%rbp), %xmm5
    divsd  %xmm4, %xmm5
    addsd  .L_1(%rip), %xmm5
    movsd  %xmm5, -104(%rbp)   # c3

    # right weights: a1=0.1*c1, a2=0.6*c2, a3=0.3*c3
    movsd  -88(%rbp), %xmm0
    mulsd  %xmm8, %xmm0        # 0.1*c1
    movsd  %xmm0, -112(%rbp)
    movsd  -96(%rbp), %xmm1
    mulsd  %xmm7, %xmm1        # 0.6*c2
    movsd  %xmm1, -120(%rbp)
    movsd  -104(%rbp), %xmm2
    mulsd  %xmm6, %xmm2        # 0.3*c3
    movsd  %xmm2, -128(%rbp)

    # sum a1+a2+a3
    movsd  -112(%rbp), %xmm0
    addsd  -120(%rbp), %xmm0
    addsd  -128(%rbp), %xmm0
    # reciprocals
    movsd  .L_1(%rip), %xmm1
    divsd  %xmm0, %xmm1        # 1/sum
    movsd  -112(%rbp), %xmm2
    mulsd  %xmm1, %xmm2        # w1
    movsd  %xmm2, -136(%rbp)
    movsd  -120(%rbp), %xmm3
    mulsd  %xmm1, %xmm3        # w2
    movsd  %xmm3, -144(%rbp)
    movsd  -128(%rbp), %xmm4
    mulsd  %xmm1, %xmm4        # w3
    movsd  %xmm4, -152(%rbp)

    # r = w1*(2s0 -7s1 +11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    # term1
    movsd  %xmm0, %xmm5        # 2*s0
    add    %xmm0, %xmm5
    movsd  %xmm1, %xmm6        # 7*s1
    add    %xmm1, %xmm6
    add    %xmm1, %xmm6
    add    %xmm1, %xmm6
    add    %xmm1, %xmm6
    add    %xmm1, %xmm6
    add    %xmm1, %xmm6        # = 7*s1
    sub    %xmm6, %xmm5
    movsd  %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7        # 11*s2
    add    %xmm7, %xmm5        # 2s0 -7s1 +11s2
    mulsd  %xmm12, %xmm5       # /6
    movsd  -136(%rbp), %xmm6
    mulsd  %xmm6, %xmm5        # *w1
    movsd  %xmm5, -160(%rbp)

    # term2
    movsd  %xmm1, %xmm0        # -s1
    movsd  %xmm2, %xmm5
    add    %xmm2, %xmm5
    add    %xmm2, %xmm5
    add    %xmm2, %xmm5
    add    %xmm2, %xmm5
    add    %xmm2, %xmm5        # 5*s2
    add    %xmm5, %xmm0
    movsd  %xmm3, %xmm6
    add    %xmm3, %xmm6        # 2*s3
    add    %xmm6, %xmm0
    mulsd  %xmm12, %xmm0       # /6
    movsd  -144(%rbp), %xmm7
    mulsd  %xmm7, %xmm0
    addsd  -160(%rbp), %xmm0

    # term3
    movsd  %xmm2, %xmm1
    add    %xmm2, %xmm1        # 2*s2
    movsd  %xmm3, %xmm4
    add    %xmm3, %xmm4
    add    %xmm3, %xmm4
    add    %xmm3, %xmm4
    add    %xmm3, %xmm4
    add    %xmm3, %xmm4        # 5*s3
    add    %xmm4, %xmm1
    subsd  %xmm4, %xmm1        # careful, need -s4
    # actually: 2s2+5s3-s4
    movsd  %xmm4, %xmm1
    add    %xmm2, %xmm1
    add    %xmm2, %xmm1        # 2s2
    add    %xmm3, %xmm1
    add    %xmm3, %xmm1
    add    %xmm3, %xmm1
    add    %xmm3, %xmm1
    add    %xmm3, %xmm1        # +5s3
    subsd  %xmm4, %xmm1        # -s4
    mulsd  %xmm12, %xmm1
    movsd  -152(%rbp), %xmm5
    mulsd  %xmm5, %xmm1
    addsd  %xmm1, %xmm0        # r

    # r <- f*r + (1-f)*s2
    movsd  -40(%rbp), %xmm1    # f
    movsd  .L_1(%rip), %xmm2
    subsd  %xmm1, %xmm2        # 1-f
    mulsd  %xmm2, %xmm0        # (1-f)*r
    movsd  %xmm2, -168(%rbp)   # store 1-f
    movsd  %xmm1, %xmm2
    mulsd  -40(%rbp), %xmm2    # f*r
    addsd  %xmm2, %xmm0
    # then + (1-f)*s2
    movsd  -168(%rbp), %xmm3
    mulsd  %xmm3, %xmm2        # (1-f)*s2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, -176(%rbp)   # store r

    # left face: weights with d1=0.3, d2=0.6, d3=0.1
    # a1=0.3*c1, a2=0.6*c2, a3=0.1*c3
    movsd  -88(%rbp), %xmm0
    mulsd  %xmm6, %xmm0        # 0.3*c1
    movsd  %xmm0, -184(%rbp)
    movsd  -96(%rbp), %xmm1
    mulsd  %xmm7, %xmm1        # 0.6*c2
    movsd  %xmm1, -192(%rbp)
    movsd  -104(%rbp), %xmm2
    mulsd  %xmm8, %xmm2        # 0.1*c3
    movsd  %xmm2, -200(%rbp)

    # sum
    movsd  -184(%rbp), %xmm0
    addsd  -192(%rbp), %xmm0
    addsd  -200(%rbp), %xmm0
    movsd  .L_1(%rip), %xmm1
    divsd  %xmm0, %xmm1
    movsd  -184(%rbp), %xmm2
    mulsd  %xmm1, %xmm2        # w1
    movsd  %xmm2, -208(%rbp)
    movsd  -192(%rbp), %xmm3
    mulsd  %xmm1, %xmm3        # w2
    movsd  %xmm3, -216(%rbp)
    movsd  -200(%rbp), %xmm4
    mulsd  %xmm1, %xmm4        # w3
    movsd  %xmm4, -224(%rbp)

    # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    # term1
    movsd  %xmm0, %xmm5
    # -s0
    movsd  %xmm0, %xmm6
    subsd  %xmm6, %xmm6        # actually need -s0: 0 - s0
    movsd  .L_zero(%rip), %xmm6
    subsd  %xmm0, %xmm6        # -s0
    movsd  %xmm1, %xmm7
    add    %xmm1, %xmm7
    add    %xmm1, %xmm7
    add    %xmm1, %xmm7
    add    %xmm1, %xmm7
    add    %xmm1, %xmm7        # 5*s1
    add    %xmm7, %xmm6
    movsd  %xmm2, %xmm7
    add    %xmm2, %xmm7        # 2*s2
    add    %xmm7, %xmm6
    mulsd  %xmm12, %xmm6
    movsd  -208(%rbp), %xmm7
    mulsd  %xmm7, %xmm6
    movsd  %xmm6, -232(%rbp)

    # term2
    movsd  %xmm1, %xmm5
    add    %xmm1, %xmm5        # 2*s1
    movsd  %xmm2, %xmm6
    add    %xmm2, %xmm6
    add    %xmm2, %xmm6
    add    %xmm2, %xmm6
    add    %xmm2, %xmm6
    add    %xmm2, %xmm6        # 5*s2
    add    %xmm6, %xmm5
    subsd  %xmm3, %xmm5        # -s3
    mulsd  %xmm12, %xmm5
    movsd  -216(%rbp), %xmm6
    mulsd  %xmm6, %xmm5
    addsd  -232(%rbp), %xmm5

    # term3
    movsd  %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7
    add    %xmm2, %xmm7        # 11*s2
    movsd  %xmm3, %xmm6
    add    %xmm3, %xmm6
    add    %xmm3, %xmm6
    add    %xmm3, %xmm6
    add    %xmm3, %xmm6
    add    %xmm3, %xmm6
    add    %xmm3, %xmm6        # 7*s3
    sub    %xmm6, %xmm7
    movsd  %xmm4, %xmm6
    add    %xmm4, %xmm6        # 2*s4
    add    %xmm6, %xmm7
    mulsd  %xmm12, %xmm7
    movsd  -224(%rbp), %xmm6
    mulsd  %xmm6, %xmm7
    addsd  %xmm5, %xmm7        # l

    # l <- f*l + (1-f)*s2
    movsd  -40(%rbp), %xmm0    # f
    movsd  .L_1(%rip), %xmm1
    subsd  %xmm0, %xmm1        # 1-f
    mulsd  %xmm1, %xmm7        # (1-f)*l
    mulsd  %xmm0, %xmm0        # f*f ??? careful
    # actually: f*l + (1-f)*s2
    movsd  %xmm0, %xmm2
    mulsd  -40(%rbp), %xmm2    # f*l
    addsd  %xmm2, %xmm7
    movsd  -168(%rbp), %xmm3   # 1-f
    mulsd  %xmm3, %xmm2        # (1-f)*s2
    addsd  %xmm2, %xmm7
    movsd  %xmm7, -240(%rbp)   # store l

    # check monotonicity: (r-s2)*(s2-l) <= 0 -> set both to s2
    movsd  -176(%rbp), %xmm0   # r
    subsd  %xmm2, %xmm0        # r-s2 (need s2 separately)
    movsd  %xmm2, %xmm1        # s2
    movsd  -240(%rbp), %xmm2
    subsd  %xmm1, %xmm2        # s2-l
    mulsd  %xmm2, %xmm0
    xorpd  %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    ja     .L_no_clamp
    # clamp
    movsd  %xmm1, -176(%rbp)
    movsd  %xmm1, -240(%rbp)
.L_no_clamp:

    # write to qp and qm
    # qp[7*i+v] = r
    # qm[7*i+v] = l
    mov    %r9, %r11
    imul   $7, %r11, %r11
    add    %r10, %r11
    movsd  -176(%rbp), %xmm0
    movsd  %xmm0, (%r8,%r11,8)
    movsd  -240(%rbp), %xmm0
    movsd  %xmm0, (%rcx,%r11,8)

    inc    %r10
    jmp    .Lv_loop

.Lend_v:
    # apply density/pressure clamps for cell i
    # density = max(density, smalldens) ; pressure = max(pressure, smallpres)
    # density is variable 0, pressure is variable 4
    # qp[7*i+0], qp[7*i+4], qm same
    mov    %r9, %r11
    imul   $7, %r11, %r11

    # density qp
    movsd  (%r8,%r11,8), %xmm0
    movsd  -24(%rbp), %xmm1   # smalldens
    ucomisd %xmm1, %xmm0
    jae    .L_skip_dens_qp
    movsd  %xmm1, (%r8,%r11,8)
.L_skip_dens_qp:
    # density qm
    movsd  (%rcx,%r11,8), %xmm0
    movsd  -24(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_dens_qm
    movsd  %xmm1, (%rcx,%r11,8)
.L_skip_dens_qm:

    # pressure: variable 4
    lea    4(%r11), %r12
    movsd  (%r8,%r12,8), %xmm0
    movsd  -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_pres_qp
    movsd  %xmm1, (%r8,%r12,8)
.L_skip_pres_qp:
    movsd  (%rcx,%r12,8), %xmm0
    movsd  -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_pres_qm
    movsd  %xmm1, (%rcx,%r12,8)
.L_skip_pres_qm:

    inc    %r9
    jmp    .Li_loop

.Lend_i:
    # restore
    add    $0x48, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.section .rodata
.align 8
.L13_12: .double 1.0833333333333333
.L1_4:   .double 0.25
.L1e36:  .double 1e-36
.L1_6:   .double 0.16666666666666666
.L2_6:   .double 0.3333333333333333
.L5_6:   .double 0.8333333333333334
.L11_6:  .double 1.8333333333333333
.L0_1:   .double 0.1
.L0_6:   .double 0.6
.L0_3:   .double 0.3
.L_1:    .double 1.0
.L_zero: .double 0.0
.Labs_mask:
    .quad 0x7fffffffffffffff
