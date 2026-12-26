# spark_weno: WENO5 reconstruction for n cells, 7 variables per cell.
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
# SysV AMD64 ABI argument mapping:
#   rdi = n
#   rsi = q
#   rdx = flat
#   xmm0 = smalldens
#   xmm1 = smallpres
#   rcx = qm
#   r8  = qp

    .section .rodata
    .align 8
LC_13_12:   .double 1.08333333333333333333
LC_0_25:    .double 0.25
LC_0_1:     .double 0.1
LC_0_6:     .double 0.6
LC_0_3:     .double 0.3
LC_2_6:     .double 0.33333333333333333333
LC_M7_6:    .double -1.16666666666666666667
LC_11_6:    .double 1.83333333333333333333
LC_M1_6:    .double -0.16666666666666666667
LC_5_6:     .double 0.83333333333333333333
LC_ONE:     .double 1.0
LC_TINY:    .double 1e-36
    .align 16
LC_ABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    push %r12
    push %r13
    push %r14

    movsd %xmm0, %xmm14        # smalldens
    movsd %xmm1, %xmm15        # smallpres

    xorl %r9d, %r9d            # i = 0
.Li_loop:
    cmpq %rdi, %r9
    jge  .Li_done

    movq %r9, %rax
    imulq $56, %rax
    leaq (%rsi,%rax), %r12     # q_base  for cell i
    leaq (%r8,%rax), %r13      # qp_base for cell i
    leaq (%rcx,%rax), %r14     # qm_base for cell i

    xorl %r10d, %r10d          # v = 0
.Lv_loop:
    movsd (%r12,%r10,8),   %xmm0   # s0
    movsd 56(%r12,%r10,8),  %xmm1   # s1
    movsd 112(%r12,%r10,8), %xmm2   # s2
    movsd 168(%r12,%r10,8), %xmm3   # s3
    movsd 224(%r12,%r10,8), %xmm4   # s4

    # ---- beta1 ----
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6             # 2*s1
    movsd %xmm0, %xmm5
    subsd %xmm6, %xmm5             # s0-2*s1
    addsd %xmm2, %xmm5             # t = s0-2*s1+s2

    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm6             # 4*s1
    movsd %xmm0, %xmm11
    subsd %xmm6, %xmm11            # s0-4*s1
    movsd %xmm2, %xmm12
    addsd %xmm12, %xmm12           # 2*s2
    addsd %xmm2, %xmm12            # 3*s2
    addsd %xmm12, %xmm11           # u = s0-4*s1+3*s2

    mulsd %xmm5, %xmm5
    movsd LC_13_12(%rip), %xmm7
    mulsd %xmm5, %xmm7
    mulsd %xmm11, %xmm11
    movsd LC_0_25(%rip), %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm7             # xmm7 = beta1

    # ---- beta2 ----
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6             # 2*s2
    movsd %xmm1, %xmm5
    subsd %xmm6, %xmm5             # s1-2*s2
    addsd %xmm3, %xmm5             # t = s1-2*s2+s3

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6             # u = s1-s3

    mulsd %xmm5, %xmm5
    movsd LC_13_12(%rip), %xmm8
    mulsd %xmm5, %xmm8
    mulsd %xmm6, %xmm6
    movsd LC_0_25(%rip), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm8             # xmm8 = beta2

    # ---- beta3 ----
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6             # 2*s3
    movsd %xmm2, %xmm5
    subsd %xmm6, %xmm5             # s2-2*s3
    addsd %xmm4, %xmm5             # t = s2-2*s3+s4

    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm2, %xmm6             # 3*s2
    movsd %xmm3, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm11           # 4*s3
    subsd %xmm11, %xmm6             # 3*s2-4*s3
    addsd %xmm4, %xmm6             # u = 3*s2-4*s3+s4

    mulsd %xmm5, %xmm5
    movsd LC_13_12(%rip), %xmm9
    mulsd %xmm5, %xmm9
    mulsd %xmm6, %xmm6
    movsd LC_0_25(%rip), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm9             # xmm9 = beta3

    # tau = |beta1 - beta3|
    movsd %xmm7, %xmm10
    subsd %xmm9, %xmm10
    andpd LC_ABSMASK(%rip), %xmm10

    # b1 = 1 + tau/(beta1+tiny)
    movsd %xmm7, %xmm11
    addsd LC_TINY(%rip), %xmm11
    movsd %xmm10, %xmm12
    divsd %xmm11, %xmm12
    movsd LC_ONE(%rip), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, %xmm7

    # b2 = 1 + tau/(beta2+tiny)
    movsd %xmm8, %xmm11
    addsd LC_TINY(%rip), %xmm11
    movsd %xmm10, %xmm12
    divsd %xmm11, %xmm12
    movsd LC_ONE(%rip), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, %xmm8

    # b3 = 1 + tau/(beta3+tiny)
    movsd %xmm9, %xmm11
    addsd LC_TINY(%rip), %xmm11
    movsd %xmm10, %xmm12
    divsd %xmm11, %xmm12
    movsd LC_ONE(%rip), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, %xmm9

    # ================= up =================
    movsd LC_0_1(%rip), %xmm11
    mulsd %xmm7, %xmm11            # a1 = 0.1*b1
    movsd LC_0_6(%rip), %xmm12
    mulsd %xmm8, %xmm12            # a2 = 0.6*b2
    movsd LC_0_3(%rip), %xmm13
    mulsd %xmm9, %xmm13            # a3 = 0.3*b3

    movsd %xmm11, %xmm5
    addsd %xmm12, %xmm5
    addsd %xmm13, %xmm5
    movsd LC_ONE(%rip), %xmm6
    divsd %xmm5, %xmm6             # inv

    mulsd %xmm6, %xmm11            # w1
    mulsd %xmm6, %xmm12            # w2
    mulsd %xmm6, %xmm13            # w3

    movsd LC_2_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd LC_M7_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd LC_11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5              # poly1
    mulsd %xmm5, %xmm11             # term1

    movsd LC_M1_6(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd LC_5_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd LC_2_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5              # poly2
    mulsd %xmm5, %xmm12
    addsd %xmm12, %xmm11

    movsd LC_2_6(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd LC_5_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd LC_M1_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5              # poly3
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm11            # up_raw

    movsd (%rdx,%r9,8), %xmm6       # f
    movsd %xmm11, %xmm10
    subsd %xmm2, %xmm10             # up_raw - s2
    mulsd %xmm6, %xmm10
    addsd %xmm2, %xmm10             # xmm10 = up (pre-clamp)

    # ================= um =================
    movsd LC_0_3(%rip), %xmm11
    mulsd %xmm7, %xmm11            # a1 = 0.3*b1
    movsd LC_0_6(%rip), %xmm12
    mulsd %xmm8, %xmm12            # a2 = 0.6*b2
    movsd LC_0_1(%rip), %xmm13
    mulsd %xmm9, %xmm13            # a3 = 0.1*b3

    movsd %xmm11, %xmm5
    addsd %xmm12, %xmm5
    addsd %xmm13, %xmm5
    movsd LC_ONE(%rip), %xmm6
    divsd %xmm5, %xmm6             # inv

    mulsd %xmm6, %xmm11
    mulsd %xmm6, %xmm12
    mulsd %xmm6, %xmm13

    movsd LC_M1_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd LC_5_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd LC_2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5              # poly1_um
    mulsd %xmm5, %xmm11

    movsd LC_2_6(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd LC_5_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd LC_M1_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5              # poly2_um
    mulsd %xmm5, %xmm12
    addsd %xmm12, %xmm11

    movsd LC_11_6(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd LC_M7_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd LC_2_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5              # poly3_um
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm11            # um_raw

    movsd (%rdx,%r9,8), %xmm6       # f (reload)
    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12             # um_raw - s2
    mulsd %xmm6, %xmm12
    addsd %xmm2, %xmm12             # xmm12 = um (pre-clamp)

    # (up-s2)*(s2-um) <= 0  -> up = s2 ; um = s2
    movsd %xmm10, %xmm5
    subsd %xmm2, %xmm5              # up - s2
    movsd %xmm2, %xmm6
    subsd %xmm12, %xmm6             # s2 - um
    mulsd %xmm6, %xmm5              # product

    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm5
    jbe .Lclamp
    jmp .Lstorev
.Lclamp:
    movsd %xmm2, %xmm10
    movsd %xmm2, %xmm12
.Lstorev:
    movsd %xmm10, (%r13,%r10,8)
    movsd %xmm12, (%r14,%r10,8)

    incq %r10
    cmpq $7, %r10
    jl .Lv_loop

    # clamp DENS/PRES for qp and qm
    movsd (%r13), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, (%r13)

    movsd 32(%r13), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 32(%r13)

    movsd (%r14), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, (%r14)

    movsd 32(%r14), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 32(%r14)

    incq %r9
    jmp .Li_loop

.Li_done:
    pop %r14
    pop %r13
    pop %r12
    ret
    .size spark_weno, .-spark_weno
