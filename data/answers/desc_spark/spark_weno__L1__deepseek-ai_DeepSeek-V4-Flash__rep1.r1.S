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
    sub    $0x100, %rsp

    # Save scalar args
    movsd  %xmm0, -24(%rbp)   # smalldens
    movsd  %xmm1, -32(%rbp)   # smallpres

    # constants
    movsd  .L13_12(%rip), %xmm14
    movsd  .L1_4(%rip),   %xmm15
    movsd  .L1e36(%rip),  %xmm13
    movsd  .L1_6(%rip),   %xmm12
    movsd  .L2_6(%rip),   %xmm11
    movsd  .L5_6(%rip),   %xmm10
    movsd  .L11_6(%rip),  %xmm9
    movsd  .L0_1(%rip),   %xmm8
    movsd  .L0_6(%rip),   %xmm7
    movsd  .L0_3(%rip),   %xmm6
    movsd  .L_1(%rip),    %xmm5

    xor    %r9d, %r9d        # i = 0

.Li_loop:
    cmp    %rdi, %r9
    jae    .Lend_i

    # load flat[i]
    movsd  (%rdx,%r9,8), %xmm0
    movsd  %xmm0, -40(%rbp)   # f

    # loop over variables 0..6
    xor    %r10d, %r10d       # v = 0

.Lv_loop:
    cmp    $7, %r10d
    jae    .Lend_v

    # compute base offset for variable v: 7*i + v
    mov    %r9, %r11
    imul   $7, %r11, %r11
    add    %r10, %r11         # r11 = 7*i + v

    # load s0..s4 from q: q[7*(cell+2)+v]
    movsd  (%rsi,%r11,8), %xmm0      # s0 (cell i-2)
    lea    7(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm1      # s1 (cell i-1)
    lea    14(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm2      # s2 (cell i)
    lea    21(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm3      # s3 (cell i+1)
    lea    28(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm4      # s4 (cell i+2)

    # ---- compute b1 ----
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd  %xmm1, %xmm5
    addsd  %xmm1, %xmm5              # 2*s1
    movsd  %xmm0, %xmm6
    subsd  %xmm5, %xmm6              # s0-2s1
    addsd  %xmm2, %xmm6              # s0-2s1+s2
    movsd  %xmm6, %xmm7
    mulsd  %xmm6, %xmm7              # (s0-2s1+s2)^2
    mulsd  %xmm14, %xmm7             # 13/12 * ...
    movsd  %xmm1, %xmm5
    addsd  %xmm1, %xmm5
    addsd  %xmm1, %xmm5
    addsd  %xmm1, %xmm5              # 4*s1
    movsd  %xmm0, %xmm6
    subsd  %xmm5, %xmm6              # s0-4s1
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5              # 3*s2
    addsd  %xmm5, %xmm6              # s0-4s1+3s2
    movsd  %xmm6, %xmm5
    mulsd  %xmm5, %xmm5              # (s0-4s1+3s2)^2
    mulsd  %xmm15, %xmm5             # 1/4 * ...
    addsd  %xmm5, %xmm7              # b1
    movsd  %xmm7, -56(%rbp)

    # ---- compute b2 ----
    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5              # 2*s2
    movsd  %xmm1, %xmm6
    subsd  %xmm5, %xmm6              # s1-2s2
    addsd  %xmm3, %xmm6              # s1-2s2+s3
    movsd  %xmm6, %xmm7
    mulsd  %xmm6, %xmm7              # (s1-2s2+s3)^2
    mulsd  %xmm14, %xmm7             # 13/12 * ...
    movsd  %xmm1, %xmm6
    subsd  %xmm3, %xmm6              # s1-s3
    movsd  %xmm6, %xmm5
    mulsd  %xmm5, %xmm5              # (s1-s3)^2
    mulsd  %xmm15, %xmm5             # 1/4 * ...
    addsd  %xmm5, %xmm7              # b2
    movsd  %xmm7, -64(%rbp)

    # ---- compute b3 ----
    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd  %xmm3, %xmm5
    addsd  %xmm3, %xmm5              # 2*s3
    movsd  %xmm2, %xmm6
    subsd  %xmm5, %xmm6              # s2-2s3
    addsd  %xmm4, %xmm6              # s2-2s3+s4
    movsd  %xmm6, %xmm7
    mulsd  %xmm6, %xmm7              # (s2-2s3+s4)^2
    mulsd  %xmm14, %xmm7             # 13/12 * ...
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5              # 3*s2
    movsd  %xmm3, %xmm6
    addsd  %xmm3, %xmm6
    addsd  %xmm3, %xmm6
    addsd  %xmm3, %xmm6              # 4*s3
    subsd  %xmm6, %xmm5              # 3s2-4s3
    addsd  %xmm4, %xmm5              # 3s2-4s3+s4
    movsd  %xmm5, %xmm6
    mulsd  %xmm6, %xmm6              # (3s2-4s3+s4)^2
    mulsd  %xmm15, %xmm6             # 1/4 * ...
    addsd  %xmm6, %xmm7              # b3
    movsd  %xmm7, -72(%rbp)

    # ---- tau = |b1-b3| ----
    movsd  -56(%rbp), %xmm0
    movsd  -72(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, -80(%rbp)

    # ---- compute c1,c2,c3 ----
    movsd  -56(%rbp), %xmm0
    addsd  %xmm13, %xmm0              # b1+eps
    movsd  -80(%rbp), %xmm1
    divsd  %xmm0, %xmm1               # tau/(b1+eps)
    addsd  %xmm5, %xmm1               # +1
    movsd  %xmm1, -88(%rbp)           # c1

    movsd  -64(%rbp), %xmm0
    addsd  %xmm13, %xmm0              # b2+eps
    movsd  -80(%rbp), %xmm1
    divsd  %xmm0, %xmm1               # tau/(b2+eps)
    addsd  %xmm5, %xmm1
    movsd  %xmm1, -96(%rbp)           # c2

    movsd  -72(%rbp), %xmm0
    addsd  %xmm13, %xmm0              # b3+eps
    movsd  -80(%rbp), %xmm1
    divsd  %xmm0, %xmm1               # tau/(b3+eps)
    addsd  %xmm5, %xmm1
    movsd  %xmm1, -104(%rbp)          # c3

    # ---- right face ----
    # weights: a1=0.1*c1, a2=0.6*c2, a3=0.3*c3
    movsd  -88(%rbp), %xmm0
    mulsd  %xmm8, %xmm0               # 0.1*c1
    movsd  %xmm0, -112(%rbp)
    movsd  -96(%rbp), %xmm0
    mulsd  %xmm7, %xmm0               # 0.6*c2
    movsd  %xmm0, -120(%rbp)
    movsd  -104(%rbp), %xmm0
    mulsd  %xmm6, %xmm0               # 0.3*c3
    movsd  %xmm0, -128(%rbp)

    movsd  -112(%rbp), %xmm0
    addsd  -120(%rbp), %xmm0
    addsd  -128(%rbp), %xmm0          # sum
    movsd  %xmm5, %xmm1
    divsd  %xmm0, %xmm1               # 1/sum
    movsd  -112(%rbp), %xmm2
    mulsd  %xmm1, %xmm2               # w1
    movsd  %xmm2, -136(%rbp)
    movsd  -120(%rbp), %xmm3
    mulsd  %xmm1, %xmm3               # w2
    movsd  %xmm3, -144(%rbp)
    movsd  -128(%rbp), %xmm4
    mulsd  %xmm1, %xmm4               # w3
    movsd  %xmm4, -152(%rbp)

    # r = w1*(2s0 -7s1 +11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    movsd  %xmm0, %xmm6               # 2*s0
    addsd  %xmm0, %xmm6
    movsd  %xmm1, %xmm7               # 7*s1
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7               # 7*s1
    subsd  %xmm7, %xmm6               # 2s0-7s1
    movsd  %xmm2, %xmm7               # 11*s2
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7               # 11*s2
    addsd  %xmm7, %xmm6               # 2s0-7s1+11s2
    mulsd  %xmm12, %xmm6              # /6
    mulsd  -136(%rbp), %xmm6          # *w1
    movsd  %xmm6, -160(%rbp)

    movsd  %xmm1, %xmm6               # -s1 (start with s1)
    movsd  %xmm5, %xmm7               # 0
    subsd  %xmm6, %xmm7               # -s1
    movsd  %xmm2, %xmm6               # 5*s2
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6               # 5*s2
    addsd  %xmm6, %xmm7               # -s1+5s2
    movsd  %xmm3, %xmm6
    addsd  %xmm3, %xmm6               # 2*s3
    addsd  %xmm6, %xmm7               # -s1+5s2+2s3
    mulsd  %xmm12, %xmm7              # /6
    mulsd  -144(%rbp), %xmm7          # *w2
    addsd  -160(%rbp), %xmm7          # accumulate

    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6               # 2*s2
    movsd  %xmm3, %xmm0               # 5*s3
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0               # 5*s3
    addsd  %xmm0, %xmm6               # 2s2+5s3
    subsd  %xmm4, %xmm6               # -s4
    mulsd  %xmm12, %xmm6              # /6
    mulsd  -152(%rbp), %xmm6          # *w3
    addsd  %xmm6, %xmm7               # r

    # r <- f*r + (1-f)*s2
    movsd  -40(%rbp), %xmm0           # f
    movsd  %xmm5, %xmm1
    subsd  %xmm0, %xmm1               # 1-f
    mulsd  %xmm0, %xmm7               # f*r
    movsd  %xmm1, %xmm2
    mulsd  %xmm2, %xmm2               # (1-f)*s2 computed in temp
    movsd  %xmm2, %xmm3
    mulsd  %xmm2, %xmm3               # re-using s2 from xmm2
    addsd  %xmm3, %xmm7               # r
    movsd  %xmm7, -176(%rbp)

    # ---- left face ----
    # weights: a1=0.3*c1, a2=0.6*c2, a3=0.1*c3
    movsd  -88(%rbp), %xmm0
    mulsd  %xmm6, %xmm0               # 0.3*c1
    movsd  %xmm0, -184(%rbp)
    movsd  -96(%rbp), %xmm0
    mulsd  %xmm7, %xmm0               # 0.6*c2
    movsd  %xmm0, -192(%rbp)
    movsd  -104(%rbp), %xmm0
    mulsd  %xmm8, %xmm0               # 0.1*c3
    movsd  %xmm0, -200(%rbp)

    movsd  -184(%rbp), %xmm0
    addsd  -192(%rbp), %xmm0
    addsd  -200(%rbp), %xmm0          # sum
    movsd  %xmm5, %xmm1
    divsd  %xmm0, %xmm1               # 1/sum
    movsd  -184(%rbp), %xmm2
    mulsd  %xmm1, %xmm2               # w1
    movsd  %xmm2, -208(%rbp)
    movsd  -192(%rbp), %xmm3
    mulsd  %xmm1, %xmm3               # w2
    movsd  %xmm3, -216(%rbp)
    movsd  -200(%rbp), %xmm4
    mulsd  %xmm1, %xmm4               # w3
    movsd  %xmm4, -224(%rbp)

    # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    movsd  %xmm0, %xmm6               # temp zero
    movsd  %xmm5, %xmm6               # 0
    subsd  %xmm0, %xmm6               # -s0
    movsd  %xmm1, %xmm7               # 5*s1
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7
    addsd  %xmm1, %xmm7               # 5*s1
    addsd  %xmm7, %xmm6               # -s0+5s1
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7               # 2*s2
    addsd  %xmm7, %xmm6               # -s0+5s1+2s2
    mulsd  %xmm12, %xmm6              # /6
    mulsd  -208(%rbp), %xmm6          # *w1
    movsd  %xmm6, -232(%rbp)

    movsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6               # 2*s1
    movsd  %xmm2, %xmm7               # 5*s2
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7               # 5*s2
    addsd  %xmm7, %xmm6               # 2s1+5s2
    subsd  %xmm3, %xmm6               # -s3
    mulsd  %xmm12, %xmm6              # /6
    mulsd  -216(%rbp), %xmm6          # *w2
    addsd  -232(%rbp), %xmm6          # accumulate

    movsd  %xmm2, %xmm7               # 11*s2
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7               # 11*s2
    movsd  %xmm3, %xmm0               # 7*s3
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0               # 7*s3
    subsd  %xmm0, %xmm7               # 11s2-7s3
    movsd  %xmm4, %xmm0
    addsd  %xmm4, %xmm0               # 2*s4
    addsd  %xmm0, %xmm7               # 11s2-7s3+2s4
    mulsd  %xmm12, %xmm7              # /6
    mulsd  -224(%rbp), %xmm7          # *w3
    addsd  %xmm6, %xmm7               # l

    # l <- f*l + (1-f)*s2
    movsd  -40(%rbp), %xmm0           # f
    movsd  %xmm5, %xmm1
    subsd  %xmm0, %xmm1               # 1-f
    mulsd  %xmm0, %xmm7               # f*l
    movsd  %xmm1, %xmm2
    mulsd  %xmm2, %xmm2               # (1-f)*s2
    addsd  %xmm2, %xmm7               # l
    movsd  %xmm7, -240(%rbp)

    # check monotonicity: (r-s2)*(s2-l) <= 0 -> clamp
    movsd  -176(%rbp), %xmm0          # r
    movsd  %xmm2, %xmm1               # s2 (still in reg)
    subsd  %xmm1, %xmm0               # r-s2
    movsd  -240(%rbp), %xmm2
    subsd  %xmm1, %xmm2               # s2-l
    mulsd  %xmm2, %xmm0               # product
    xorpd  %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    ja     .L_no_clamp
    movsd  %xmm1, -176(%rbp)
    movsd  %xmm1, -240(%rbp)
.L_no_clamp:

    # write outputs
    mov    %r9, %r11
    imul   $7, %r11, %r11
    add    %r10, %r11
    movsd  -176(%rbp), %xmm0
    movsd  %xmm0, (%r8,%r11,8)        # qp
    movsd  -240(%rbp), %xmm0
    movsd  %xmm0, (%rcx,%r11,8)       # qm

    inc    %r10
    jmp    .Lv_loop

.Lend_v:
    # density/pressure clamps for this cell
    mov    %r9, %r11
    imul   $7, %r11, %r11

    # density (var 0) qp
    movsd  (%r8,%r11,8), %xmm0
    movsd  -24(%rbp), %xmm1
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

    # pressure (var 4) qp
    lea    4(%r11), %r12
    movsd  (%r8,%r12,8), %xmm0
    movsd  -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_pres_qp
    movsd  %xmm1, (%r8,%r12,8)
.L_skip_pres_qp:
    # pressure qm
    movsd  (%rcx,%r12,8), %xmm0
    movsd  -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_pres_qm
    movsd  %xmm1, (%rcx,%r12,8)
.L_skip_pres_qm:

    inc    %r9
    jmp    .Li_loop

.Lend_i:
    add    $0x100, %rsp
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
.Labs_mask:
    .quad 0x7fffffffffffffff
