/* spark_weno: WENO-Z reconstruction (7 primitive variables per cell)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * Arguments (System V):
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movsd   %xmm0, 0(%rsp)          # smalldens
    movsd   %xmm1, 8(%rsp)          # smallpres

    leaq    112(%rsi), %r12         # &q[cell 0][var 0]  (cell i at q + 56*(i+2))
    movq    %rdx, %r13              # &flat[0]
    movq    %rcx, %r14              # &qm[0]
    movq    %r8,  %r15              # &qp[0]
    movq    %rdi, %rbx              # cell counter

.Lcell:
    movsd   (%r13), %xmm15          # f = flat[i]
    movsd   %xmm15, 16(%rsp)
    xorl    %ebp, %ebp              # variable index v = 0..6

.Lvar:
    # Load stencil q_{i-2..i+2} for variable v
    movsd   -112(%r12,%rbp,8), %xmm8    # a = q_{i-2}
    movsd   -56(%r12,%rbp,8),  %xmm9    # b = q_{i-1}
    movsd   (%r12,%rbp,8),     %xmm10   # c = q_i
    movsd   56(%r12,%rbp,8),   %xmm11   # d = q_{i+1}
    movsd   112(%r12,%rbp,8),  %xmm12   # e = q_{i+2}

    # ---- beta1 -> xmm4 : 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2
    movapd  %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    addsd   %xmm9, %xmm1                # 2b
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0               # X1 = a-2b+c
    movapd  %xmm9, %xmm2
    mulsd   .LC4(%rip), %xmm2           # 4b
    movapd  %xmm8, %xmm1
    subsd   %xmm2, %xmm1                # a-4b
    movapd  %xmm10, %xmm2
    mulsd   .LC3(%rip), %xmm2           # 3c
    addsd   %xmm1, %xmm2                # Y1 = a-4b+3c
    mulsd   %xmm0, %xmm0
    mulsd   .LC1312(%rip), %xmm0
    mulsd   %xmm2, %xmm2
    mulsd   .LC025(%rip), %xmm2
    movapd  %xmm0, %xmm4
    addsd   %xmm2, %xmm4                # beta1

    # ---- beta2 -> xmm5 : 13/12 (b-2c+d)^2 + 1/4 (b-d)^2
    movapd  %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm10, %xmm1               # 2c
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0               # X2 = b-2c+d
    movapd  %xmm9, %xmm2
    subsd   %xmm11, %xmm2               # Y2 = b-d
    mulsd   %xmm0, %xmm0
    mulsd   .LC1312(%rip), %xmm0
    mulsd   %xmm2, %xmm2
    mulsd   .LC025(%rip), %xmm2
    movapd  %xmm0, %xmm5
    addsd   %xmm2, %xmm5                # beta2

    # ---- beta3 -> xmm6 : 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2
    movapd  %xmm10, %xmm0
    movapd  %xmm11, %xmm1
    addsd   %xmm11, %xmm1               # 2d
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0               # X3 = c-2d+e
    movapd  %xmm10, %xmm2
    mulsd   .LC3(%rip), %xmm2           # 3c
    movapd  %xmm11, %xmm1
    mulsd   .LC4(%rip), %xmm1           # 4d
    subsd   %xmm1, %xmm2                # 3c-4d
    addsd   %xmm12, %xmm2               # Y3 = 3c-4d+e
    mulsd   %xmm0, %xmm0
    mulsd   .LC1312(%rip), %xmm0
    mulsd   %xmm2, %xmm2
    mulsd   .LC025(%rip), %xmm2
    movapd  %xmm0, %xmm6
    addsd   %xmm2, %xmm6                # beta3

    # ---- tau5 = |beta1 - beta3| -> xmm7
    movapd  %xmm4, %xmm7
    subsd   %xmm6, %xmm7
    andpd   .LCABS(%rip), %xmm7

    # ---- r_k = 1 + tau5/(beta_k + eps): xmm1, xmm2, xmm3
    movapd  %xmm4, %xmm0
    addsd   .LCEPS(%rip), %xmm0
    movapd  %xmm7, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC1(%rip), %xmm1           # r1
    movapd  %xmm5, %xmm0
    addsd   .LCEPS(%rip), %xmm0
    movapd  %xmm7, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .LC1(%rip), %xmm2           # r2
    movapd  %xmm6, %xmm0
    addsd   .LCEPS(%rip), %xmm0
    movapd  %xmm7, %xmm3
    divsd   %xmm0, %xmm3
    addsd   .LC1(%rip), %xmm3           # r3

    # ---- unnormalised weights
    # plus:  gamma+ = (0.1, 0.6, 0.3) -> xmm4, xmm5, xmm6
    movapd  %xmm1, %xmm4
    mulsd   .LCG01(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .LCG06(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .LCG03(%rip), %xmm6
    # minus: gamma- = (0.3, 0.6, 0.1) -> xmm7, xmm13, xmm14
    movapd  %xmm1, %xmm7
    mulsd   .LCG03(%rip), %xmm7
    movapd  %xmm2, %xmm13
    mulsd   .LCG06(%rip), %xmm13
    movapd  %xmm3, %xmm14
    mulsd   .LCG01(%rip), %xmm14

    # SP (xmm2) = sum of plus weights, SM (xmm3) = sum of minus weights
    movapd  %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    movapd  %xmm7, %xmm3
    addsd   %xmm13, %xmm3
    addsd   %xmm14, %xmm3

    # ---- plus numerator NP (xmm0) = sum wp_k * (6 * P_k)
    # 6*P1 = 2a - 7b + 11c
    movapd  %xmm8, %xmm1
    addsd   %xmm8, %xmm1                # 2a
    movapd  %xmm9, %xmm15
    mulsd   .LC7(%rip), %xmm15          # 7b
    subsd   %xmm15, %xmm1
    movapd  %xmm10, %xmm15
    mulsd   .LC11(%rip), %xmm15         # 11c
    addsd   %xmm15, %xmm1
    mulsd   %xmm4, %xmm1
    movapd  %xmm1, %xmm0
    # 6*P2 = -b + 5c + 2d
    movapd  %xmm10, %xmm1
    mulsd   .LC5(%rip), %xmm1           # 5c
    subsd   %xmm9, %xmm1                # -b
    movapd  %xmm11, %xmm15
    addsd   %xmm11, %xmm15              # 2d
    addsd   %xmm15, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    # 6*P3 = 2c + 5d - e
    movapd  %xmm10, %xmm1
    addsd   %xmm10, %xmm1               # 2c
    movapd  %xmm11, %xmm15
    mulsd   .LC5(%rip), %xmm15          # 5d
    addsd   %xmm15, %xmm1
    subsd   %xmm12, %xmm1               # -e
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0

    # ---- minus numerator NM (xmm4) = sum wm_k * (6 * M_k)
    # 6*M1 = -a + 5b + 2c
    movapd  %xmm9, %xmm1
    mulsd   .LC5(%rip), %xmm1           # 5b
    subsd   %xmm8, %xmm1                # -a
    movapd  %xmm10, %xmm15
    addsd   %xmm10, %xmm15              # 2c
    addsd   %xmm15, %xmm1
    mulsd   %xmm7, %xmm1
    movapd  %xmm1, %xmm4
    # 6*M2 = 2b + 5c - d
    movapd  %xmm10, %xmm1
    mulsd   .LC5(%rip), %xmm1           # 5c
    movapd  %xmm9, %xmm15
    addsd   %xmm9, %xmm15               # 2b
    addsd   %xmm15, %xmm1
    subsd   %xmm11, %xmm1               # -d
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm4
    # 6*M3 = 11c - 7d + 2e
    movapd  %xmm10, %xmm1
    mulsd   .LC11(%rip), %xmm1          # 11c
    movapd  %xmm11, %xmm15
    mulsd   .LC7(%rip), %xmm15          # 7d
    subsd   %xmm15, %xmm1
    movapd  %xmm12, %xmm15
    addsd   %xmm12, %xmm15              # 2e
    addsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm4

    # ---- S+ = NP / (6 SP), S- = NM / (6 SM)
    mulsd   .LC6(%rip), %xmm2
    divsd   %xmm2, %xmm0                # S+
    mulsd   .LC6(%rip), %xmm3
    divsd   %xmm3, %xmm4                # S-

    # ---- u± = f*S± + (1-f)*c
    movsd   16(%rsp), %xmm15            # f
    movsd   .LC1(%rip), %xmm1
    subsd   %xmm15, %xmm1               # 1-f
    mulsd   %xmm10, %xmm1               # (1-f)*c
    mulsd   %xmm15, %xmm0
    mulsd   %xmm15, %xmm4
    addsd   %xmm1, %xmm0                # u+
    addsd   %xmm1, %xmm4                # u-

    # ---- if (u+ - c)*(c - u-) <= 0 then u+ = u- = c
    movapd  %xmm0, %xmm2
    subsd   %xmm10, %xmm2               # u+ - c
    movapd  %xmm10, %xmm3
    subsd   %xmm4, %xmm3                # c - u-
    mulsd   %xmm3, %xmm2
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm2
    ja      1f
    movapd  %xmm10, %xmm0
    movapd  %xmm10, %xmm4
1:
    movsd   %xmm0, (%r15,%rbp,8)        # qp = u+
    movsd   %xmm4, (%r14,%rbp,8)        # qm = u-

    incq    %rbp
    cmpq    $7, %rbp
    jb      .Lvar

    addq    $56, %r12
    addq    $8,  %r13
    addq    $56, %r14
    addq    $56, %r15
    decq    %rbx
    jnz     .Lcell

    # ---- positivity clamps: rho (var 0) >= smalldens, p (var 4) >= smallpres
    movsd   0(%rsp), %xmm14
    movsd   8(%rsp), %xmm15
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %rdi, %rbx
.Lclamp:
    movsd   0(%r14), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   0(%r15), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   32(%r14), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r14)
    movsd   32(%r15), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r15)
    addq    $56, %r14
    addq    $56, %r15
    decq    %rbx
    jnz     .Lclamp

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LCABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LC1:       .double 1.0
.LC3:       .double 3.0
.LC4:       .double 4.0
.LC5:       .double 5.0
.LC6:       .double 6.0
.LC7:       .double 7.0
.LC11:      .double 11.0
.LC025:     .double 0.25
.LC1312:    .double 1.0833333333333333333
.LCEPS:     .double 1.0e-36
.LCG01:     .double 0.1
.LCG03:     .double 0.3
.LCG06:     .double 0.6

    .section .note.GNU-stack,"",@progbits
