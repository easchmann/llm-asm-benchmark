# spark_weno -- WENO-Z style reconstruction with flattening for a 7-variable
# primitive state vector (density, u, v, w, p, gamma, e).
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
#
# System V AMD64: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
#                 rcx=qm, r8=qp
#
# GNU assembler, AT&T syntax. Uses only SSE2. Leaf function, no calls.

    .text
    .p2align 4
    .globl spark_weno
    .type  spark_weno, @function
spark_weno:
    movsd   %xmm0, %xmm13            # smalldens
    movsd   %xmm1, %xmm14            # smallpres
    sub     $32, %rsp                # stack slots for ck1, ck2, ck3

    mov     %rsi, %rax
    add     $112, %rax               # rax -> &q[7*(i+2)+v], starts at i=0,v=0
    mov     %r8, %r10                # qp cursor (advances 8 bytes per variable)
    mov     %rcx, %r11               # qm cursor

.Lcell_loop:
    movsd   (%rdx), %xmm15           # f = flat[i]
    mov     $7, %r9

.Lvar_loop:
    # s0..s4 = variable v of cells i-2 .. i+2 (cell stride = 56 bytes)
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm4

    # ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ----
    movsd   %xmm1, %xmm5
    mulsd   c2(%rip), %xmm5          # 2*s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6             # s0 - 2*s1
    addsd   %xmm2, %xmm6             # + s2
    mulsd   %xmm6, %xmm6
    mulsd   c13_12(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   c4(%rip), %xmm7          # 4*s1
    movsd   %xmm2, %xmm8
    mulsd   c3(%rip), %xmm8          # 3*s2
    movsd   %xmm0, %xmm9
    subsd   %xmm7, %xmm9             # s0 - 4*s1
    addsd   %xmm8, %xmm9             # + 3*s2
    mulsd   %xmm9, %xmm9
    mulsd   c1_4(%rip), %xmm9
    addsd   %xmm9, %xmm6             # b1

    # ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ----
    movsd   %xmm2, %xmm5
    mulsd   c2(%rip), %xmm5          # 2*s2
    movsd   %xmm1, %xmm7
    subsd   %xmm5, %xmm7             # s1 - 2*s2
    addsd   %xmm3, %xmm7             # + s3
    mulsd   %xmm7, %xmm7
    mulsd   c13_12(%rip), %xmm7
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5             # s1 - s3
    mulsd   %xmm5, %xmm5
    mulsd   c1_4(%rip), %xmm5
    addsd   %xmm5, %xmm7             # b2

    # ---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ----
    movsd   %xmm3, %xmm5
    mulsd   c2(%rip), %xmm5          # 2*s3
    movsd   %xmm2, %xmm8
    subsd   %xmm5, %xmm8             # s2 - 2*s3
    addsd   %xmm4, %xmm8             # + s4
    mulsd   %xmm8, %xmm8
    mulsd   c13_12(%rip), %xmm8
    movsd   %xmm2, %xmm5
    mulsd   c3(%rip), %xmm5          # 3*s2
    movsd   %xmm3, %xmm9
    mulsd   c4(%rip), %xmm9          # 4*s3
    subsd   %xmm9, %xmm5             # 3*s2 - 4*s3
    addsd   %xmm4, %xmm5             # + s4
    mulsd   %xmm5, %xmm5
    mulsd   c1_4(%rip), %xmm5
    addsd   %xmm5, %xmm8             # b3

    # ---- tau = |b1 - b3| ----
    movsd   %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   absmask(%rip), %xmm9     # tau

    # ---- ck = 1 + tau/(bk + 1e-36) ----
    movsd   %xmm6, %xmm10
    addsd   c1e36(%rip), %xmm10      # b1 + 1e-36
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11           # tau / denom
    addsd   c1(%rip), %xmm11
    movsd   %xmm11, (%rsp)           # ck1
    movsd   %xmm7, %xmm10
    addsd   c1e36(%rip), %xmm10
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11
    addsd   c1(%rip), %xmm11
    movsd   %xmm11, 8(%rsp)          # ck2
    movsd   %xmm8, %xmm10
    addsd   c1e36(%rip), %xmm10
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11
    addsd   c1(%rip), %xmm11
    movsd   %xmm11, 16(%rsp)         # ck3

    # ---- right face linear pieces ----
    # L1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm0, %xmm11
    mulsd   c2(%rip), %xmm11         # 2*s0
    movsd   %xmm1, %xmm12
    mulsd   c7(%rip), %xmm12         # 7*s1
    subsd   %xmm12, %xmm11
    movsd   %xmm2, %xmm12
    mulsd   c11(%rip), %xmm12        # 11*s2
    addsd   %xmm12, %xmm11
    divsd   c6(%rip), %xmm11
    movsd   %xmm11, %xmm5            # L1
    # L2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   %xmm2, %xmm11
    mulsd   c5(%rip), %xmm11         # 5*s2
    subsd   %xmm1, %xmm11            # - s1
    movsd   %xmm3, %xmm12
    mulsd   c2(%rip), %xmm12         # 2*s3
    addsd   %xmm12, %xmm11
    divsd   c6(%rip), %xmm11
    movsd   %xmm11, %xmm6            # L2
    # L3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm3, %xmm11
    mulsd   c5(%rip), %xmm11         # 5*s3
    movsd   %xmm2, %xmm12
    mulsd   c2(%rip), %xmm12         # 2*s2
    addsd   %xmm11, %xmm12
    subsd   %xmm4, %xmm12
    divsd   c6(%rip), %xmm12
    movsd   %xmm12, %xmm7            # L3

    # ---- right face weights (d = 0.1, 0.6, 0.3) and r ----
    movsd   (%rsp), %xmm8
    mulsd   c01(%rip), %xmm8         # a1
    movsd   8(%rsp), %xmm9
    mulsd   c06(%rip), %xmm9         # a2
    movsd   16(%rsp), %xmm10
    mulsd   c03(%rip), %xmm10        # a3
    movsd   %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11           # a1 + a2 + a3
    movsd   %xmm8, %xmm12
    divsd   %xmm11, %xmm12           # w1
    mulsd   %xmm12, %xmm5            # w1*L1
    movsd   %xmm9, %xmm12
    divsd   %xmm11, %xmm12           # w2
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm10, %xmm12
    divsd   %xmm11, %xmm12           # w3
    mulsd   %xmm12, %xmm7
    addsd   %xmm7, %xmm5             # r (unflattened)

    # ---- left face linear pieces ----
    # M1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   %xmm1, %xmm10
    mulsd   c5(%rip), %xmm10         # 5*s1
    subsd   %xmm0, %xmm10            # - s0
    movsd   %xmm2, %xmm11
    mulsd   c2(%rip), %xmm11         # 2*s2
    addsd   %xmm11, %xmm10
    divsd   c6(%rip), %xmm10
    movsd   %xmm10, %xmm6            # M1
    # M2 = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm1, %xmm10
    mulsd   c2(%rip), %xmm10         # 2*s1
    movsd   %xmm2, %xmm11
    mulsd   c5(%rip), %xmm11         # 5*s2
    addsd   %xmm11, %xmm10
    subsd   %xmm3, %xmm10
    divsd   c6(%rip), %xmm10
    movsd   %xmm10, %xmm7            # M2
    # M3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   %xmm2, %xmm10
    mulsd   c11(%rip), %xmm10        # 11*s2
    movsd   %xmm3, %xmm11
    mulsd   c7(%rip), %xmm11         # 7*s3
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   c2(%rip), %xmm11         # 2*s4
    addsd   %xmm11, %xmm10
    divsd   c6(%rip), %xmm10
    movsd   %xmm10, %xmm8            # M3

    # ---- left face weights (d = 0.3, 0.6, 0.1) and l ----
    movsd   (%rsp), %xmm12
    mulsd   c03(%rip), %xmm12        # a1
    movsd   %xmm12, %xmm9
    movsd   8(%rsp), %xmm10
    mulsd   c06(%rip), %xmm10        # a2
    addsd   %xmm10, %xmm12
    movsd   16(%rsp), %xmm11
    mulsd   c01(%rip), %xmm11        # a3
    addsd   %xmm11, %xmm12           # a1 + a2 + a3
    divsd   %xmm12, %xmm9            # w1
    mulsd   %xmm9, %xmm6             # w1*M1
    divsd   %xmm12, %xmm10           # w2
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm12, %xmm11           # w3
    mulsd   %xmm11, %xmm8
    addsd   %xmm8, %xmm6             # l (unflattened)

    # ---- flatten with flat[i] ----
    movsd   %xmm15, %xmm7
    mulsd   %xmm5, %xmm7             # f*r
    movsd   c1(%rip), %xmm8
    subsd   %xmm15, %xmm8            # 1 - f
    mulsd   %xmm2, %xmm8             # (1-f)*s2
    addsd   %xmm8, %xmm7             # r'
    movsd   %xmm15, %xmm9
    mulsd   %xmm6, %xmm9             # f*l
    movsd   c1(%rip), %xmm8
    subsd   %xmm15, %xmm8            # 1 - f
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm9             # l'

    # ---- limiter: if (r'-s2)*(s2-l') <= 0 then r' = l' = s2 ----
    movsd   %xmm7, %xmm11
    subsd   %xmm2, %xmm11            # r' - s2
    movsd   %xmm2, %xmm12
    subsd   %xmm9, %xmm12            # s2 - l'
    mulsd   %xmm12, %xmm11           # product
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm11           # compare product with 0.0
    ja      .Lstore                  # product > 0 -> keep values
    movapd  %xmm2, %xmm7             # r' = s2
    movapd  %xmm2, %xmm9             # l' = s2
.Lstore:
    movsd   %xmm7, (%r10)            # qp[7*i+v] = r
    movsd   %xmm9, (%r11)            # qm[7*i+v] = l

    add     $8, %rax                 # next variable
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lvar_loop

    # ---- clamp density (var 0) and pressure (var 4) in both outputs ----
    # qm of cell i occupies [r11-56 .. r11-8]; qp of cell i: [r10-56 .. r10-8]
    movsd   -56(%r11), %xmm5
    maxsd   %xmm13, %xmm5
    movsd   %xmm5, -56(%r11)
    movsd   -24(%r11), %xmm5
    maxsd   %xmm14, %xmm5
    movsd   %xmm5, -24(%r11)
    movsd   -56(%r10), %xmm5
    maxsd   %xmm13, %xmm5
    movsd   %xmm5, -56(%r10)
    movsd   -24(%r10), %xmm5
    maxsd   %xmm14, %xmm5
    movsd   %xmm5, -24(%r10)

    add     $8, %rdx                 # next flat[i]
    dec     %rdi
    jnz     .Lcell_loop

    add     $32, %rsp
    ret

    .section .rodata
    .p2align 4
absmask:  .quad 0x7fffffffffffffff, 0    # |x| mask
c2:       .quad 0x4000000000000000       # 2.0
c3:       .quad 0x4008000000000000       # 3.0
c4:       .quad 0x4010000000000000       # 4.0
c5:       .quad 0x4014000000000000       # 5.0
c6:       .quad 0x4018000000000000       # 6.0
c7:       .quad 0x401c000000000000       # 7.0
c11:      .quad 0x4026000000000000       # 11.0
c13_12:   .quad 0x3ff1555555555555       # 13.0/12.0
c1_4:     .quad 0x3fd0000000000000       # 0.25
c01:      .quad 0x3fb999999999999a       # 0.1
c06:      .quad 0x3fe3333333333333       # 0.6
c03:      .quad 0x3fd3333333333333       # 0.3
c1:       .quad 0x3ff0000000000000       # 1.0
c1e36:    .quad 0x38754484932d3008       # 1e-36
