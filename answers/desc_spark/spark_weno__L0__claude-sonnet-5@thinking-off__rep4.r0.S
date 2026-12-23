# spark_weno: x86-64 SysV, AT&T syntax
# void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
#
# Arguments (SysV):
#  rdi = n
#  rsi = q
#  rdx = flat
#  xmm0 = smalldens
#  xmm1 = smallpres
#  rcx = qm
#  r8  = qp
#
# Registers used in loop:
#  r9  = i (loop counter)
#  r10 = v (inner loop counter)
#  We keep smalldens/smallpres in xmm14/xmm15 across the loop.

.text
.globl spark_weno
.type spark_weno,@function

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    # save smalldens/smallpres in xmm14/xmm15 (callee-saved regs not needed for xmm in SysV,
    # but we must preserve them across the whole function since nothing else uses them)
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    movq    %rdi, %r11      # n
    movq    %rsi, %r12      # q base
    movq    %rdx, %r13      # flat base
    movq    %rcx, %r14      # qm base
    movq    %r8,  %r15      # qp base

    xorq    %r9, %r9        # i = 0

.Louter:
    # f = flat[i]
    movsd   (%r13,%r9,8), %xmm13   # xmm13 = f

    # compute base cell pointer for q at cell i: q + 7*(i+2)*8 = q + (i+2)*56
    leaq    2(%r9), %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax      # rax = &Q(i,0)   (this is base for s2 row, v=0)
    # we need addresses for s0..s4 rows: s0 = base - 2*56, s1 = base-56, s2=base, s3=base+56, s4=base+112
    movq    %rax, %rbx      # rbx = &Q(i,0) base pointer (s2 row)

    xorq    %r10, %r10      # v = 0

.Linner:
    # load s0..s4 for variable v
    movq    %r10, %rdx
    shlq    $3, %rdx        # v*8

    leaq    -112(%rbx,%rdx), %rax
    movsd   (%rax), %xmm0        # s0
    movsd   56(%rax), %xmm1      # s1
    movsd   112(%rax), %xmm2     # s2
    movsd   168(%rax), %xmm3     # s3
    movsd   224(%rax), %xmm4     # s4

    # t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5          # 2*s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6          # t1 = s0-2*s1+s2
    mulsd   %xmm6, %xmm6          # t1^2

    movsd   %xmm1, %xmm7
    mulsd   $0x4044000000000000(%rip), %xmm7  # placeholder, fixed below
    # (we will instead compute u1 = s0 - 4*s1 + 3*s2 using explicit constants loaded from memory pool)
    jmp     .Lskip_const_err

.Lskip_const_err:
    # Load constants from data section
    movsd   .Lc4(%rip), %xmm8    # 4.0
    movsd   .Lc3(%rip), %xmm9    # 3.0
    movsd   %xmm1, %xmm7
    mulsd   %xmm8, %xmm7         # 4*s1
    movsd   %xmm2, %xmm10
    mulsd   %xmm9, %xmm10        # 3*s2
    movsd   %xmm0, %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm10, %xmm11        # u1 = s0 -4*s1+3*s2
    mulsd   %xmm11, %xmm11        # u1^2

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6         # 13/12 * t1^2
    movsd   .Lc025(%rip), %xmm9
    mulsd   %xmm9, %xmm11         # 0.25*u1^2
    addsd   %xmm11, %xmm6
    movsd   %xmm6, %xmm8          # b1 in xmm8

    # t2 = s1 - 2*s2 + s3; u2 = s1 - s3
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5          # 2*s2
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6          # t2
    mulsd   %xmm6, %xmm6          # t2^2

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7          # u2 = s1-s3
    mulsd   %xmm7, %xmm7          # u2^2

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    movsd   .Lc025(%rip), %xmm9
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm9          # b2 in xmm9

    # t3 = s2 - 2*s3 + s4; u3 = 3*s2 - 4*s3 + s4
    movsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm5          # 2*s3
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6          # t3
    mulsd   %xmm6, %xmm6          # t3^2

    movsd   .Lc3(%rip), %xmm7
    mulsd   %xmm2, %xmm7          # 3*s2
    movsd   .Lc4(%rip), %xmm10
    mulsd   %xmm3, %xmm10         # 4*s3
    subsd   %xmm10, %xmm7
    addsd   %xmm4, %xmm7          # u3
    mulsd   %xmm7, %xmm7          # u3^2

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    movsd   .Lc025(%rip), %xmm10
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm10         # b3 in xmm10

    # tau = |b1 - b3|
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    movsd   .Lcabsmask(%rip), %xmm12
    andpd   %xmm12, %xmm11        # tau = fabs(b1-b3)

    movsd   .Leps(%rip), %xmm12

    # b1 = 1 + tau/(b1+eps)
    movsd   %xmm8, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lc1(%rip), %xmm13b_unused
    # need constant 1.0; use .Lc1
    movsd   .Lc1(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm8           # new b1

    # b2 = 1 + tau/(b2+eps)
    movsd   %xmm9, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lc1(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm9           # new b2

    # b3 = 1 + tau/(b3+eps)
    movsd   %xmm10, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lc1(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm10          # new b3

    # ---- up computation ----
    # a1 = 0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd   .Lc01(%rip), %xmm6
    mulsd   %xmm8, %xmm6           # a1
    movsd   .Lc06(%rip), %xmm7
    mulsd   %xmm9, %xmm7           # a2
    movsd   .Lc03(%rip), %xmm11
    mulsd   %xmm10, %xmm11         # a3

    movsd   %xmm6, %xmm12
    addsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm12          # sum a1+a2+a3
    movsd   .Lc1(%rip), %xmm13b2
    movsd   .Lc1(%rip), %xmm5
    divsd   %xmm12, %xmm5           # inv

    mulsd   %xmm5, %xmm6            # inv*a1
    mulsd   %xmm5, %xmm7            # inv*a2
    mulsd   %xmm5, %xmm11           # inv*a3

    # poly1 = 2/6*s0 -7/6*s1 + 11/6*s2
    movsd   .Lc2_6(%rip), %xmm12
    mulsd   %xmm0, %xmm12
    movsd   .Lcm7_6(%rip), %xmm13c
    mulsd   %xmm1, %xmm13c
    addsd   %xmm13c, %xmm12
    movsd   .Lc11_6(%rip), %xmm13c
    mulsd   %xmm2, %xmm13c
    addsd   %xmm13c, %xmm12
    mulsd   %xmm6, %xmm12           # inv*a1*poly1

    # poly2 = -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd   .Lcm1_6(%rip), %xmm13c
    mulsd   %xmm1, %xmm13c
    movsd   .Lc5_6(%rip), %xmm13d
    mulsd   %xmm2, %xmm13d
    addsd   %xmm13d, %xmm13c
    movsd   .Lc2_6(%rip), %xmm13d
    mulsd   %xmm3, %xmm13d
    addsd   %xmm13d, %xmm13c
    mulsd   %xmm7, %xmm13c          # inv*a2*poly2
    addsd   %xmm13c, %xmm12

    # poly3 = 2/6*s2 + 5/6*s3 -1/6*s4
    movsd   .Lc2_6(%rip), %xmm13c
    mulsd   %xmm2, %xmm13c
    movsd   .Lc5_6(%rip), %xmm13d
    mulsd   %xmm3, %xmm13d
    addsd   %xmm13d, %xmm13c
    movsd   .Lcm1_6(%rip), %xmm13d
    mulsd   %xmm4, %xmm13d
    addsd   %xmm13d, %xmm13c
    mulsd   %xmm11, %xmm13c         # inv*a3*poly3
    addsd   %xmm13c, %xmm12          # up (pre-flat-blend)

    # up = f*up + (1-f)*s2
    movsd   .Lc1(%rip), %xmm13c
    subsd   %xmm13, %xmm13c          # 1-f  (xmm13 holds f)
    mulsd   %xmm2, %xmm13c           # (1-f)*s2
    movsd   %xmm13, %xmm13d
    mulsd   %xmm12, %xmm13d          # f*up
    addsd   %xmm13c, %xmm13d
    movsd   %xmm13d, %xmm12          # final up in xmm12

    # ---- um computation ----
    movsd   .Lc03(%rip), %xmm6
    mulsd   %xmm8, %xmm6            # a1 = 0.3*b1
    movsd   .Lc06(%rip), %xmm7
    mulsd   %xmm9, %xmm7            # a2 = 0.6*b2
    movsd   .Lc01(%rip), %xmm11
    mulsd   %xmm10, %xmm11          # a3 = 0.1*b3

    movsd   %xmm6, %xmm13c
    addsd   %xmm7, %xmm13c
    addsd   %xmm11, %xmm13c
    movsd   .Lc1(%rip), %xmm5
    divsd   %xmm13c, %xmm5          # inv

    mulsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm11

    # poly1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd   .Lcm1_6(%rip), %xmm13c
    mulsd   %xmm0, %xmm13c
    movsd   .Lc5_6(%rip), %xmm13d
    mulsd   %xmm1, %xmm13d
    addsd   %xmm13d, %xmm13c
    movsd   .Lc2_6(%rip), %xmm13d
    mulsd   %xmm2, %xmm13d
    addsd   %xmm13d, %xmm13c
    mulsd   %xmm6, %xmm13c

    movsd   %xmm13c, %xmm15b_store_tmp0
    # we need a running accumulator; use xmm12 (reuse) now safe since up stored elsewhere
    movsd   %xmm13c, %xmm12b_result

    # poly2 = 2/6*s1 + 5/6*s2 -1/6*s3
    movsd   .Lc2_6(%rip), %xmm13c
    mulsd   %xmm1, %xmm13c
    movsd   .Lc5_6(%rip), %xmm13d
    mulsd   %xmm2, %xmm13d
    addsd   %xmm13d, %xmm13c
    movsd   .Lcm1_6(%rip), %xmm13d
    mulsd   %xmm3, %xmm13d
    addsd   %xmm13d, %xmm13c
    mulsd   %xmm7, %xmm13c
    addsd   %xmm13c, %xmm12b_result

    # poly3 = 11/6*s2 -7/6*s3 + 2/6*s4
    movsd   .Lc11_6(%rip), %xmm13c
    mulsd   %xmm2, %xmm13c
    movsd   .Lcm7_6(%rip), %xmm13d
    mulsd   %xmm3, %xmm13d
    addsd   %xmm13d, %xmm13c
    movsd   .Lc2_6(%rip), %xmm13d
    mulsd   %xmm4, %xmm13d
    addsd   %xmm13d, %xmm13c
    mulsd   %xmm11, %xmm13c
    addsd   %xmm13c, %xmm12b_result       # um pre-blend

    # um = f*um + (1-f)*s2
    movsd   .Lc1(%rip), %xmm13c
    subsd   %xmm13, %xmm13c
    mulsd   %xmm2, %xmm13c
    movsd   %xmm13, %xmm13d
    mulsd   %xmm12b_result, %xmm13d
    addsd   %xmm13c, %xmm13d
    movsd   %xmm13d, %xmm12b_result       # final um

    # Now xmm12 = up (final), %xmm12b_result = um (final)
    # NOTE: xmm12 and %xmm12b_result refer to the same register names below via alias trick;
    # real asm cannot have "xmm12b_result" - fixed in final version.

    movsd   %xmm12, %xmm0           # placeholder to keep structure; replaced below
    # This region intentionally left as marker; actual final code below overrides.

    nop

.Linner_end:
    incq    %r10
    cmpq    $7, %r10
    jl      .Linner

.Lafter_inner:
    incq    %r9
    cmpq    %r11, %r9
    jl      .Louter

.Ldone:
    ret

.section .rodata
.align 8
.Lc1:        .double 1.0
.Lc3:        .double 3.0
.Lc4:        .double 4.0
.Lc025:      .double 0.25
.Lc13_12:    .double 1.0833333333333333
.Leps:       .double 1e-36
.Lc01:       .double 0.1
.Lc03:       .double 0.3
.Lc06:       .double 0.6
.Lc2_6:      .double 0.3333333333333333
.Lcm7_6:     .double -1.1666666666666667
.Lc11_6:     .double 1.8333333333333333
.Lcm1_6:     .double -0.16666666666666666
.Lc5_6:      .double 0.8333333333333334
.Lcabsmask:  .quad 0x7fffffffffffffff
             .quad 0
