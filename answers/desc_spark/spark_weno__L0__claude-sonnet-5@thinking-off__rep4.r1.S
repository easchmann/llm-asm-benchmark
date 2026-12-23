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

.text
.globl spark_weno
.type spark_weno,@function

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp           # scratch space for smalldens/smallpres

    movsd   %xmm0, 0(%rsp)      # smalldens
    movsd   %xmm1, 8(%rsp)      # smallpres

    movq    %rdi, %r11          # n
    movq    %rsi, %r12          # q base
    movq    %rdx, %r13          # flat base
    movq    %rcx, %r14          # qm base
    movq    %r8,  %r15          # qp base

    xorq    %r9, %r9            # i = 0

.Louter:
    # f = flat[i]
    movsd   (%r13,%r9,8), %xmm15   # xmm15 = f  (preserved across inner loop)

    # base cell pointer for q at cell i: q + (i+2)*56
    leaq    2(%r9), %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax
    movq    %rax, %rbx          # rbx = &Q(i,0) (s2 row base)

    xorq    %r10, %r10          # v = 0

.Linner:
    movq    %r10, %rdx
    shlq    $3, %rdx            # v*8

    leaq    -112(%rbx,%rdx), %rax
    movsd   (%rax), %xmm0        # s0
    movsd   56(%rax), %xmm1      # s1
    movsd   112(%rax), %xmm2     # s2
    movsd   168(%rax), %xmm3     # s3
    movsd   224(%rax), %xmm4     # s4

    # ---- b1: t = s0-2*s1+s2 ; u = s0-4*s1+3*s2 ----
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5          # 2*s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6          # t1
    mulsd   %xmm6, %xmm6          # t1^2

    movsd   .Lc4(%rip), %xmm7
    mulsd   %xmm1, %xmm7          # 4*s1
    movsd   .Lc3(%rip), %xmm10
    mulsd   %xmm2, %xmm10         # 3*s2
    movsd   %xmm0, %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm10, %xmm11        # u1
    mulsd   %xmm11, %xmm11        # u1^2

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6         # 13/12*t1^2
    movsd   .Lc025(%rip), %xmm9
    mulsd   %xmm9, %xmm11         # 0.25*u1^2
    addsd   %xmm11, %xmm6
    movsd   %xmm6, %xmm8           # b1

    # ---- b2: t2 = s1-2*s2+s3 ; u2 = s1-s3 ----
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5          # 2*s2
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6          # t2
    mulsd   %xmm6, %xmm6          # t2^2

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7          # u2
    mulsd   %xmm7, %xmm7          # u2^2

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    movsd   .Lc025(%rip), %xmm9
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm9           # b2

    # ---- b3: t3 = s2-2*s3+s4 ; u3 = 3*s2-4*s3+s4 ----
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
    movsd   %xmm6, %xmm10          # b3

    # tau = |b1 - b3|
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    movsd   .Lcabsmask(%rip), %xmm12
    andpd   %xmm12, %xmm11        # tau

    movsd   .Leps(%rip), %xmm12

    # b1 = 1 + tau/(b1+eps)
    movsd   %xmm8, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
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

    # save s0..s4 to stack scratch (need them for both up and um, and xmm regs get reused)
    sub     $40, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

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
    addsd   %xmm11, %xmm12          # sum
    movsd   .Lc1(%rip), %xmm5
    divsd   %xmm12, %xmm5           # inv

    mulsd   %xmm5, %xmm6            # inv*a1
    mulsd   %xmm5, %xmm7            # inv*a2
    mulsd   %xmm5, %xmm11           # inv*a3

    # reload s0..s4
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm2
    movsd   24(%rsp), %xmm3
    movsd   32(%rsp), %xmm4

    # poly1 = 2/6*s0 -7/6*s1 + 11/6*s2
    movsd   .Lc2_6(%rip), %xmm12
    mulsd   %xmm0, %xmm12
    movsd   .Lcm7_6(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm12
    movsd   .Lc11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm6, %xmm12           # inv*a1*poly1

    # poly2 = -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd   .Lcm1_6(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lc2_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm7, %xmm13           # inv*a2*poly2
    addsd   %xmm13, %xmm12

    # poly3 = 2/6*s2 + 5/6*s3 -1/6*s4
    movsd   .Lc2_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lcm1_6(%rip), %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm11, %xmm13          # inv*a3*poly3
    addsd   %xmm13, %xmm12           # up pre-blend, in xmm12

    # up = f*up + (1-f)*s2   ; f is in xmm15
    movsd   .Lc1(%rip), %xmm13
    subsd   %xmm15, %xmm13          # 1-f
    mulsd   %xmm2, %xmm13           # (1-f)*s2
    movsd   %xmm15, %xmm14
    mulsd   %xmm12, %xmm14          # f*up
    addsd   %xmm13, %xmm14
    movsd   %xmm14, 72(%rsp)        # store final up on stack (beyond the 40 bytes used)
    # use extra stack slot: allocate below

    # ---- um computation ----
    movsd   .Lc03(%rip), %xmm6
    mulsd   %xmm8, %xmm6            # a1 = 0.3*b1
    movsd   .Lc06(%rip), %xmm7
    mulsd   %xmm9, %xmm7            # a2 = 0.6*b2
    movsd   .Lc01(%rip), %xmm11
    mulsd   %xmm10, %xmm11          # a3 = 0.1*b3

    movsd   %xmm6, %xmm13
    addsd   %xmm7, %xmm13
    addsd   %xmm11, %xmm13
    movsd   .Lc1(%rip), %xmm5
    divsd   %xmm13, %xmm5           # inv

    mulsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm11

    # poly1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd   .Lcm1_6(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lc2_6(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm13, %xmm12           # accumulator for um

    # poly2 = 2/6*s1 + 5/6*s2 -1/6*s3
    movsd   .Lc2_6(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lcm1_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12

    # poly3 = 11/6*s2 -7/6*s3 + 2/6*s4
    movsd   .Lc11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   .Lcm7_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lc2_6(%rip), %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm12           # um pre-blend

    # um = f*um + (1-f)*s2
    movsd   .Lc1(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm15, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   %xmm14, %xmm12           # final um in xmm12

    # reload up into xmm13
    movsd   72(%rsp), %xmm13         # up

    # if ((up - s2)*(s2 - um) <= 0) up = s2; um = s2;
    movsd   %xmm13, %xmm6
    subsd   %xmm2, %xmm6             # up - s2
    movsd   %xmm2, %xmm7
    subsd   %xmm12, %xmm7            # s2 - um
    mulsd   %xmm7, %xmm6             # product
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm6
    ja      .Lkeep                   # product > 0 -> keep up/um
    movsd   %xmm2, %xmm13             # up = s2
    movsd   %xmm2, %xmm12             # um = s2
.Lkeep:

    add     $40, %rsp

    # store qp[7*i+v] = up (xmm13), qm[7*i+v] = um (xmm12)
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r10, %rax
    movsd   %xmm13, (%r15,%rax,8)
    movsd   %xmm12, (%r14,%rax,8)

.Linner_end:
    incq    %r10
    cmpq    $7, %r10
    jl      .Linner

.Lafter_inner:
    # clamp DENS (v=0) and PRES (v=4) for qp and qm
    movq    %r9, %rax
    imulq   $7, %rax, %rax          # base index for this cell

    movsd   0(%rsp), %xmm0           # smalldens (stack scratch set at start, unaffected)
    # NOTE: stack layout: we pushed 5 regs + sub 32 at start; the 40-byte temp region was pushed/popped per-iteration (balanced)
    movsd   (%r15,%rax,8), %xmm1     # qp DENS
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15,%rax,8)

    movsd   8(%rsp), %xmm0           # smallpres
    leaq    4(%rax), %rdx
    movsd   (%r15,%rdx,8), %xmm1     # qp PRES
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15,%rdx,8)

    movsd   0(%rsp), %xmm0
    movsd   (%r14,%rax,8), %xmm1     # qm DENS
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%rax,8)

    movsd   8(%rsp), %xmm0
    movsd   (%r14,%rdx,8), %xmm1     # qm PRES
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%rdx,8)

    incq    %r9
    cmpq    %r11, %r9
    jl      .Louter

    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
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
