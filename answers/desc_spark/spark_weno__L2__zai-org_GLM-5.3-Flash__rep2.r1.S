# spark_weno: WENO-Z reconstruction of 7 variables per cell.
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
#
# System V ABI: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
#               rcx=qm, r8=qp
#
# For cell i, rsi points at q_{i-2}. The 5-point stencil values of variable v
# are at byte offsets (relative to rsi, plus 8*v carried in rbx):
#   a=q_{i-2}: 0,  b=q_{i-1}: 56,  c=q_i: 112,  d=q_{i+1}: 168,  e=q_{i+2}: 224

    .text
    .globl spark_weno
    .type  spark_weno, @function
spark_weno:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp
    movsd %xmm0, (%rsp)              # save smalldens
    movsd %xmm1, 8(%rsp)             # save smallpres

.Louter:
    xorl  %ebx, %ebx                 # rbx = 8*v (variable byte offset)
.Lvar:
    # ---- load the 5 stencil values of the current variable ----
    movsd  (%rsi,%rbx), %xmm0        # a = q_{i-2}
    movsd 56(%rsi,%rbx), %xmm1       # b = q_{i-1}
    movsd 112(%rsi,%rbx), %xmm2      # c = q_i
    movsd 168(%rsi,%rbx), %xmm3      # d = q_{i+1}
    movsd 224(%rsi,%rbx), %xmm4      # e = q_{i+2}

    # ---- candidate polynomials ----
    # P1 = a/3 - 7b/6 + 11c/6
    movsd %xmm0, %xmm5
    mulsd .Lc13(%rip), %xmm5
    movsd %xmm1, %xmm11
    mulsd .Lc76(%rip), %xmm11
    subsd %xmm11, %xmm5
    movsd %xmm2, %xmm11
    mulsd .Lc116(%rip), %xmm11
    addsd %xmm11, %xmm5

    # P2 = -b/6 + 5c/6 + d/3
    movsd %xmm2, %xmm6
    mulsd .Lc56(%rip), %xmm6
    movsd %xmm1, %xmm11
    mulsd .Lc16(%rip), %xmm11
    subsd %xmm11, %xmm6
    movsd %xmm3, %xmm11
    mulsd .Lc13(%rip), %xmm11
    addsd %xmm11, %xmm6

    # P3 = c/3 + 5d/6 - e/6
    movsd %xmm2, %xmm7
    mulsd .Lc13(%rip), %xmm7
    movsd %xmm3, %xmm11
    mulsd .Lc56(%rip), %xmm11
    addsd %xmm11, %xmm7
    movsd %xmm4, %xmm11
    mulsd .Lc16(%rip), %xmm11
    subsd %xmm11, %xmm7

    # M1 = -a/6 + 5b/6 + c/3
    movsd %xmm1, %xmm8
    mulsd .Lc56(%rip), %xmm8
    movsd %xmm0, %xmm11
    mulsd .Lc16(%rip), %xmm11
    subsd %xmm11, %xmm8
    movsd %xmm2, %xmm11
    mulsd .Lc13(%rip), %xmm11
    addsd %xmm11, %xmm8

    # M2 = b/3 + 5c/6 - d/6
    movsd %xmm2, %xmm9
    mulsd .Lc56(%rip), %xmm9
    movsd %xmm1, %xmm11
    mulsd .Lc13(%rip), %xmm11
    addsd %xmm11, %xmm9
    movsd %xmm3, %xmm11
    mulsd .Lc16(%rip), %xmm11
    subsd %xmm11, %xmm9

    # M3 = 11c/6 - 7d/6 + e/3
    movsd %xmm2, %xmm10
    mulsd .Lc116(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd .Lc76(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd .Lc13(%rip), %xmm11
    addsd %xmm11, %xmm10
    # P1,P2,P3 in xmm5,6,7 ; M1,M2,M3 in xmm8,9,10 (must survive until both sums)

    # ---- smoothness indicators ----
    # beta1 = 13/12*(a-2b+c)^2 + 1/4*(a-4b+3c)^2
    movsd %xmm1, %xmm11
    mulsd .Lctwo(%rip), %xmm11       # 2b
    movsd %xmm0, %xmm12
    subsd %xmm11, %xmm12             # a-2b
    addsd %xmm2, %xmm12              # s1
    movsd %xmm1, %xmm11
    mulsd .Lcfour(%rip), %xmm11      # 4b
    movsd %xmm0, %xmm13
    subsd %xmm11, %xmm13             # a-4b
    movsd %xmm2, %xmm11
    mulsd .Lcthree(%rip), %xmm11     # 3c
    addsd %xmm11, %xmm13             # r1
    mulsd %xmm12, %xmm12
    mulsd .Lc1312(%rip), %xmm12
    mulsd %xmm13, %xmm13
    mulsd .Lc14(%rip), %xmm13
    addsd %xmm13, %xmm12             # beta1

    # beta2 = 13/12*(b-2c+d)^2 + 1/4*(b-d)^2
    movsd %xmm2, %xmm11
    mulsd .Lctwo(%rip), %xmm11       # 2c
    movsd %xmm1, %xmm13
    subsd %xmm11, %xmm13             # b-2c
    addsd %xmm3, %xmm13              # s2
    movsd %xmm1, %xmm14
    subsd %xmm3, %xmm14              # r2 = b-d
    mulsd %xmm13, %xmm13
    mulsd .Lc1312(%rip), %xmm13
    mulsd %xmm14, %xmm14
    mulsd .Lc14(%rip), %xmm14
    addsd %xmm14, %xmm13             # beta2

    # beta3 = 13/12*(c-2d+e)^2 + 1/4*(3c-4d+e)^2
    movsd %xmm3, %xmm11
    mulsd .Lctwo(%rip), %xmm11       # 2d
    movsd %xmm2, %xmm14
    subsd %xmm11, %xmm14             # c-2d
    addsd %xmm4, %xmm14              # s3
    movsd %xmm3, %xmm11
    mulsd .Lcfour(%rip), %xmm11      # 4d
    movsd %xmm2, %xmm15
    mulsd .Lcthree(%rip), %xmm15     # 3c
    subsd %xmm11, %xmm15             # 3c-4d
    addsd %xmm4, %xmm15              # r3
    mulsd %xmm14, %xmm14
    mulsd .Lc1312(%rip), %xmm14
    mulsd %xmm15, %xmm15
    mulsd .Lc14(%rip), %xmm15
    addsd %xmm15, %xmm14             # beta3
    # beta1, beta2, beta3 in xmm12, xmm13, xmm14

    # tau5 = |beta1 - beta3|
    movsd %xmm12, %xmm2              # (c in xmm2 no longer needed)
    subsd %xmm14, %xmm2
    andpd .Lcabs(%rip), %xmm2        # tau in xmm2

    # ---- plus-face weights (gammas 0.1, 0.6, 0.3) ----
    movsd %xmm12, %xmm15
    addsd .Lceps(%rip), %xmm15       # beta1+eps
    movsd %xmm2, %xmm0
    divsd %xmm15, %xmm0
    addsd .Lcone(%rip), %xmm0
    mulsd .Lcg1(%rip), %xmm0         # alpha1+ (gamma 0.1)
    movsd %xmm13, %xmm15
    addsd .Lceps(%rip), %xmm15
    movsd %xmm2, %xmm1
    divsd %xmm15, %xmm1
    addsd .Lcone(%rip), %xmm1
    mulsd .Lcg2(%rip), %xmm1         # alpha2+ (gamma 0.6)
    movsd %xmm14, %xmm15
    addsd .Lceps(%rip), %xmm15
    movsd %xmm2, %xmm3
    divsd %xmm15, %xmm3
    addsd .Lcone(%rip), %xmm3
    mulsd .Lcg3(%rip), %xmm3         # alpha3+ (gamma 0.3)
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm15              # sum+
    divsd %xmm15, %xmm0              # omega1+
    divsd %xmm15, %xmm1              # omega2+
    divsd %xmm15, %xmm3              # omega3+
    mulsd %xmm5, %xmm0               # w1+*P1
    mulsd %xmm6, %xmm1               # w2+*P2
    mulsd %xmm7, %xmm3               # w3+*P3
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0               # S+ in xmm0

    # ---- minus-face weights (gammas 0.3, 0.6, 0.1) ----
    movsd %xmm12, %xmm15
    addsd .Lceps(%rip), %xmm15
    movsd %xmm2, %xmm4
    divsd %xmm15, %xmm4
    addsd .Lcone(%rip), %xmm4
    mulsd .Lcg3(%rip), %xmm4         # alpha1- (gamma 0.3)
    movsd %xmm13, %xmm15
    addsd .Lceps(%rip), %xmm15
    movsd %xmm2, %xmm11
    divsd %xmm15, %xmm11
    addsd .Lcone(%rip), %xmm11
    mulsd .Lcg2(%rip), %xmm11        # alpha2- (gamma 0.6)
    movsd %xmm14, %xmm15
    addsd .Lceps(%rip), %xmm15
    movsd %xmm2, %xmm3
    divsd %xmm15, %xmm3
    addsd .Lcone(%rip), %xmm3
    mulsd .Lcg1(%rip), %xmm3         # alpha3- (gamma 0.1)
    addsd %xmm11, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, %xmm15              # sum-
    divsd %xmm15, %xmm4              # omega1-
    divsd %xmm15, %xmm11             # omega2-
    divsd %xmm15, %xmm3              # omega3-
    mulsd %xmm8, %xmm4               # w1-*M1
    mulsd %xmm9, %xmm11              # w2-*M2
    mulsd %xmm10, %xmm3              # w3-*M3
    addsd %xmm11, %xmm4
    addsd %xmm3, %xmm4               # S- in xmm4

    # ---- blend with flatness detector ----
    movsd (%rdx), %xmm5              # f = flat[i]
    movsd .Lcone(%rip), %xmm15
    subsd %xmm5, %xmm15              # 1-f
    mulsd %xmm5, %xmm0               # f*S+
    mulsd %xmm5, %xmm4               # f*S-
    movsd 112(%rsi,%rbx), %xmm6      # q_i
    movsd %xmm6, %xmm7
    mulsd %xmm15, %xmm7              # (1-f)*q_i
    addsd %xmm7, %xmm0               # u+
    addsd %xmm7, %xmm4               # u-

    # limiter: if (u+ - q_i)*(q_i - u-) <= 0 -> u+ = u- = q_i
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8               # u+ - q_i
    movsd %xmm6, %xmm10
    subsd %xmm4, %xmm10              # q_i - u-
    mulsd %xmm10, %xmm8
    pxor  %xmm10, %xmm10
    comisd %xmm10, %xmm8
    ja 1f                            # product > 0: keep WENO values
    movsd %xmm6, %xmm0               # clip u+ = q_i
    movsd %xmm6, %xmm4               # clip u- = q_i
1:
    movsd %xmm0, (%r8,%rbx)          # qp[7i+v] = u+
    movsd %xmm4, (%rcx,%rbx)         # qm[7i+v] = u-

    addq $8, %rbx
    cmpq $56, %rbx
    jb .Lvar

    # ---- floors for this cell: rho <- max(smalldens,rho), p <- max(smallpres,p)
    movsd (%rcx), %xmm0
    maxsd (%rsp), %xmm0
    movsd %xmm0, (%rcx)
    movsd 32(%rcx), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%rcx)
    movsd (%r8), %xmm0
    maxsd (%rsp), %xmm0
    movsd %xmm0, (%r8)
    movsd 32(%r8), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%r8)

    addq $56, %rsi                   # advance q window to next cell
    addq $56, %rcx
    addq $56, %r8
    addq $8, %rdx                    # next flat[i]
    decq %rdi
    jnz .Louter

    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
.Lcabs:
    .quad 0x7fffffffffffffff         # abs mask (low quad)
    .quad 0x7fffffffffffffff
.Lc13:
    .double 0.3333333333333333       # 1/3
.Lc76:
    .double 1.1666666666666667       # 7/6
.Lc116:
    .double 1.8333333333333333       # 11/6
.Lc16:
    .double 0.16666666666666666      # 1/6
.Lc56:
    .double 0.8333333333333334       # 5/6
.Lc1312:
    .double 1.0833333333333333       # 13/12
.Lc14:
    .double 0.25                     # 1/4
.Lctwo:
    .double 2.0
.Lcthree:
    .double 3.0
.Lcfour:
    .double 4.0
.Lceps:
    .double 1e-36
.Lcg1:
    .double 0.1
.Lcg2:
    .double 0.6
.Lcg3:
    .double 0.3
.Lcone:
    .double 1.0
