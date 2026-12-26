#=====================================================================
#  spark_weno : 5th-order WENO-Z reconstruction with flattening
#
#  void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
#  System V AMD64 argument registers:
#     rdi  = n
#     rsi  = q          (cells -2 .. n+1, 7 doubles per cell)
#     rdx  = flat       (n doubles)
#     xmm0 = smalldens
#     xmm1 = smallpres
#     rcx  = qm         (7*n doubles)
#     r8   = qp         (7*n doubles)
#
#  For cell i and variable v the stencil values s0..s4 (cells i-2..i+2)
#  are q[7*(i-2+2)+v] = q[7*i+v], i.e. byte offset 56*i + 8*v, so with
#  r9 = q + 56*i and rax = 8*v they sit at offsets 0, 56, 112, 168, 224
#  of (%r9,%rax).
#
#  Only SSE2 / AVX / AVX2 instructions, no calls, no AVX-512.
#=====================================================================

        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .align  16
spark_weno:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        subq    $128, %rsp

        testq   %rdi, %rdi
        jle     .Ldone

#  stack frame
#     0(%rsp)  smalldens         8(%rsp)  smallpres
#    16(%rsp)  f                24(%rsp)  1 - f
#    32(%rsp)  p1   40  p2   48  p3      (right-face polynomials)
#    56(%rsp)  m1   64  m2   72  m3      (left-face  polynomials)

        vmovsd  %xmm0, 0(%rsp)
        vmovsd  %xmm1, 8(%rsp)

        xorq    %rbx, %rbx                      # i = 0
        movq    %rsi, %r9                       # q  + 56*i
        movq    %rcx, %r10                      # qm + 56*i
        movq    %r8,  %r11                      # qp + 56*i

#---------------------------------------------------------------- cells
.Lcell:
        vmovsd  (%rdx), %xmm5                   # f = flat[i]
        vmovsd  %xmm5, 16(%rsp)
        vmovsd  .Lone(%rip), %xmm6
        vsubsd  %xmm5, %xmm6, %xmm6             # 1 - f
        vmovsd  %xmm6, 24(%rsp)

        xorq    %rax, %rax                      # 8*v

#------------------------------------------------------------ variables
.Lvar:
        vmovsd    0(%r9,%rax), %xmm0            # s0
        vmovsd   56(%r9,%rax), %xmm1            # s1
        vmovsd  112(%r9,%rax), %xmm2            # s2
        vmovsd  168(%r9,%rax), %xmm3            # s3
        vmovsd  224(%r9,%rax), %xmm4            # s4

#---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
        vaddsd  %xmm1, %xmm1, %xmm5             # 2*s1
        vsubsd  %xmm5, %xmm0, %xmm5             # s0-2*s1
        vaddsd  %xmm2, %xmm5, %xmm5             # +s2
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc1312(%rip), %xmm5, %xmm7
        vmulsd  .Lc4(%rip), %xmm1, %xmm6        # 4*s1
        vsubsd  %xmm6, %xmm0, %xmm6             # s0-4*s1
        vmulsd  .Lc3(%rip), %xmm2, %xmm5        # 3*s2
        vaddsd  %xmm5, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lqtr(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7             # b1

#---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
        vaddsd  %xmm2, %xmm2, %xmm5             # 2*s2
        vsubsd  %xmm5, %xmm1, %xmm5             # s1-2*s2
        vaddsd  %xmm3, %xmm5, %xmm5             # +s3
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc1312(%rip), %xmm5, %xmm8
        vsubsd  %xmm3, %xmm1, %xmm6             # s1-s3
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lqtr(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm8, %xmm8             # b2

#---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
        vaddsd  %xmm3, %xmm3, %xmm5             # 2*s3
        vsubsd  %xmm5, %xmm2, %xmm5             # s2-2*s3
        vaddsd  %xmm4, %xmm5, %xmm5             # +s4
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Lc1312(%rip), %xmm5, %xmm9
        vmulsd  .Lc3(%rip), %xmm2, %xmm6        # 3*s2
        vmulsd  .Lc4(%rip), %xmm3, %xmm5        # 4*s3
        vsubsd  %xmm5, %xmm6, %xmm6             # 3*s2-4*s3
        vaddsd  %xmm4, %xmm6, %xmm6             # +s4
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lqtr(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm9, %xmm9             # b3

#---- tau = |b1-b3| ,  ck = 1 + tau/(bk + 1e-36)
        vsubsd  %xmm9, %xmm7, %xmm5
        vandpd  .Labs(%rip), %xmm5, %xmm5       # tau
        vmovsd  .Leps(%rip), %xmm6
        vaddsd  %xmm6, %xmm7, %xmm10
        vaddsd  %xmm6, %xmm8, %xmm11
        vaddsd  %xmm6, %xmm9, %xmm12
        vdivsd  %xmm10, %xmm5, %xmm10
        vdivsd  %xmm11, %xmm5, %xmm11
        vdivsd  %xmm12, %xmm5, %xmm12
        vmovsd  .Lone(%rip), %xmm6
        vaddsd  %xmm6, %xmm10, %xmm10           # c1
        vaddsd  %xmm6, %xmm11, %xmm11           # c2
        vaddsd  %xmm6, %xmm12, %xmm12           # c3

#---- right-face polynomials
        vaddsd  %xmm0, %xmm0, %xmm5             # 2*s0
        vmulsd  .Lc7(%rip), %xmm1, %xmm6        # 7*s1
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  .Lc11(%rip), %xmm2, %xmm6       # 11*s2
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 32(%rsp)                 # p1

        vmulsd  .Lc5(%rip), %xmm2, %xmm5        # 5*s2
        vsubsd  %xmm1, %xmm5, %xmm5             # -s1+5*s2
        vaddsd  %xmm3, %xmm3, %xmm6             # 2*s3
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 40(%rsp)                 # p2

        vaddsd  %xmm2, %xmm2, %xmm5             # 2*s2
        vmulsd  .Lc5(%rip), %xmm3, %xmm6        # 5*s3
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5             # -s4
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 48(%rsp)                 # p3

#---- left-face polynomials
        vmulsd  .Lc5(%rip), %xmm1, %xmm5        # 5*s1
        vsubsd  %xmm0, %xmm5, %xmm5             # -s0+5*s1
        vaddsd  %xmm2, %xmm2, %xmm6             # 2*s2
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 56(%rsp)                 # m1

        vaddsd  %xmm1, %xmm1, %xmm5             # 2*s1
        vmulsd  .Lc5(%rip), %xmm2, %xmm6        # 5*s2
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5             # -s3
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 64(%rsp)                 # m2

        vmulsd  .Lc11(%rip), %xmm2, %xmm5       # 11*s2
        vmulsd  .Lc7(%rip), %xmm3, %xmm6        # 7*s3
        vsubsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm4, %xmm6             # 2*s4
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  .Lc6(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 72(%rsp)                 # m3

#---- right face value r  (d = 0.1, 0.6, 0.3)
        vmulsd  .Ld01(%rip), %xmm10, %xmm13     # a1
        vmulsd  .Ld06(%rip), %xmm11, %xmm14     # a2
        vmulsd  .Ld03(%rip), %xmm12, %xmm15     # a3
        vaddsd  %xmm14, %xmm13, %xmm5
        vaddsd  %xmm15, %xmm5, %xmm5            # a1+a2+a3
        vdivsd  %xmm5, %xmm13, %xmm13           # w1
        vdivsd  %xmm5, %xmm14, %xmm14           # w2
        vdivsd  %xmm5, %xmm15, %xmm15           # w3
        vmulsd  32(%rsp), %xmm13, %xmm13
        vmulsd  40(%rsp), %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  48(%rsp), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13          # r

#---- left face value l  (d = 0.3, 0.6, 0.1)
        vmulsd  .Ld03(%rip), %xmm10, %xmm14     # a1
        vmulsd  .Ld06(%rip), %xmm11, %xmm15     # a2
        vmulsd  .Ld01(%rip), %xmm12, %xmm6      # a3
        vaddsd  %xmm15, %xmm14, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5             # a1+a2+a3
        vdivsd  %xmm5, %xmm14, %xmm14           # w1
        vdivsd  %xmm5, %xmm15, %xmm15           # w2
        vdivsd  %xmm5, %xmm6, %xmm6             # w3
        vmulsd  56(%rsp), %xmm14, %xmm14
        vmulsd  64(%rsp), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  72(%rsp), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm14, %xmm14           # l

#---- flattening :  x <- f*x + (1-f)*s2
        vmovsd  16(%rsp), %xmm5                 # f
        vmovsd  24(%rsp), %xmm6                 # 1-f
        vmulsd  %xmm2, %xmm6, %xmm6             # (1-f)*s2
        vmulsd  %xmm5, %xmm13, %xmm13
        vaddsd  %xmm6, %xmm13, %xmm13           # r
        vmulsd  %xmm5, %xmm14, %xmm14
        vaddsd  %xmm6, %xmm14, %xmm14           # l

#---- monotonicity : if (r-s2)*(s2-l) <= 0  then  r = l = s2
        vsubsd  %xmm2, %xmm13, %xmm5            # r - s2
        vsubsd  %xmm14, %xmm2, %xmm6            # s2 - l
        vmulsd  %xmm6, %xmm5, %xmm5             # product
        vxorpd  %xmm6, %xmm6, %xmm6
        vcmplesd %xmm6, %xmm5, %xmm5            # mask = (prod <= 0)
        vblendvpd %xmm5, %xmm2, %xmm13, %xmm13
        vblendvpd %xmm5, %xmm2, %xmm14, %xmm14

        vmovsd  %xmm13, (%r11,%rax)             # qp[7*i+v] = r
        vmovsd  %xmm14, (%r10,%rax)             # qm[7*i+v] = l

        addq    $8, %rax
        cmpq    $56, %rax
        jne     .Lvar

#---- floors: density (v=0) and pressure (v=4)
        vmovsd  0(%rsp), %xmm0                  # smalldens
        vmovsd  8(%rsp), %xmm1                  # smallpres
        vmovsd  (%r10), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
        vmovsd  32(%r10), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r10)
        vmovsd  (%r11), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)
        vmovsd  32(%r11), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r11)

        addq    $8,  %rdx
        addq    $56, %r9
        addq    $56, %r10
        addq    $56, %r11
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .Lcell

.Ldone:
        addq    $128, %rsp
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_weno, .-spark_weno

#--------------------------------------------------------------- data
        .section .rodata
        .align  32
.Labs:   .quad   0x7fffffffffffffff
         .quad   0x7fffffffffffffff
.Lone:   .double 1.0
.Lqtr:   .double 0.25
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Lc5:    .double 5.0
.Lc6:    .double 6.0
.Lc7:    .double 7.0
.Lc11:   .double 11.0
.Lc1312: .double 1.0833333333333333333333333333333
.Leps:   .double 1.0e-36
.Ld01:   .double 0.1
.Ld03:   .double 0.3
.Ld06:   .double 0.6

        .section .note.GNU-stack,"",@progbits
