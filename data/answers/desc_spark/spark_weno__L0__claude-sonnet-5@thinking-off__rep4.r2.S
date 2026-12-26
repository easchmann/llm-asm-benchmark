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
    sub     $32, %rsp

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    movq    %rdi, %r11
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15

    xorq    %r9, %r9

.Louter:
    movsd   (%r13,%r9,8), %xmm15

    leaq    2(%r9), %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax
    movq    %rax, %rbx

    xorq    %r10, %r10

.Linner:
    movq    %r10, %rdx
    shlq    $3, %rdx

    leaq    -112(%rbx,%rdx), %rax
    movsd   (%rax), %xmm0
    movsd   56(%rax), %xmm1
    movsd   112(%rax), %xmm2
    movsd   168(%rax), %xmm3
    movsd   224(%rax), %xmm4

    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6

    movsd   .Lc4(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   .Lc3(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm0, %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm10, %xmm11
    mulsd   %xmm11, %xmm11

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    movsd   .Lc025(%rip), %xmm9
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm6
    movsd   %xmm6, %xmm8

    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    movsd   .Lc025(%rip), %xmm9
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm9

    movsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6

    movsd   .Lc3(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    movsd   .Lc4(%rip), %xmm10
    mulsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7

    movsd   .Lc13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    movsd   .Lc025(%rip), %xmm10
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm10

    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    movsd   .Lcabsmask(%rip), %xmm12
    andpd   %xmm12, %xmm11

    movsd   .Leps(%rip), %xmm12

    movsd   %xmm8, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lc1(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm8

    movsd   %xmm9, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lc1(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm9

    movsd   %xmm10, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    movsd   .Lc1(%rip), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm10

    sub     $40, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

    movsd   .Lc01(%rip), %xmm6
    mulsd   %xmm8, %xmm6
    movsd   .Lc06(%rip), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   .Lc03(%rip), %xmm11
    mulsd   %xmm10, %xmm11

    movsd   %xmm6, %xmm12
    addsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm12
    movsd   .Lc1(%rip), %xmm5
    divsd   %xmm12, %xmm5

    mulsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm11

    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm2
    movsd   24(%rsp), %xmm3
    movsd   32(%rsp), %xmm4

    movsd   .Lc2_6(%rip), %xmm12
    mulsd   %xmm0, %xmm12
    movsd   .Lcm7_6(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm12
    movsd   .Lc11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm6, %xmm12

    movsd   .Lcm1_6(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lc2_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12

    movsd   .Lc2_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lcm1_6(%rip), %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm12

    movsd   .Lc1(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm15, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   %xmm14, 72(%rsp)

    movsd   .Lc03(%rip), %xmm6
    mulsd   %xmm8, %xmm6
    movsd   .Lc06(%rip), %xmm7
    mulsd   %xmm9, %xmm7
    movsd   .Lc01(%rip), %xmm11
    mulsd   %xmm10, %xmm11

    movsd   %xmm6, %xmm13
    addsd   %xmm7, %xmm13
    addsd   %xmm11, %xmm13
    movsd   .Lc1(%rip), %xmm5
    divsd   %xmm13, %xmm5

    mulsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm11

    movsd   .Lcm1_6(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    movsd   .Lc5_6(%rip), %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lc2_6(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm13, %xmm12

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

    movsd   .Lc11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   .Lcm7_6(%rip), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   .Lc2_6(%rip), %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm11, %xmm13
    addsd   %xmm13, %xmm12

    movsd   .Lc1(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm15, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   %xmm14, %xmm12

    movsd   72(%rsp), %xmm13

    movsd   %xmm13, %xmm6
    subsd   %xmm2, %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm12, %xmm7
    mulsd   %xmm7, %xmm6
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm6
    ja      .Lkeep
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm12
.Lkeep:

    add     $40, %rsp

    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r10, %rax
    movsd   %xmm13, (%r15,%rax,8)
    movsd   %xmm12, (%r14,%rax,8)

    incq    %r10
    cmpq    $7, %r10
    jl      .Linner

    movq    %r9, %rax
    imulq   $7, %rax, %rax

    movsd   0(%rsp), %xmm0
    movsd   (%r15,%rax,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15,%rax,8)

    movsd   8(%rsp), %xmm0
    leaq    4(%rax), %rdx
    movsd   (%r15,%rdx,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15,%rdx,8)

    movsd   0(%rsp), %xmm0
    movsd   (%r14,%rax,8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%rax,8)

    movsd   8(%rsp), %xmm0
    movsd   (%r14,%rdx,8), %xmm1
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
