/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * SysV AMD64: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *             rcx=qm, r8=qp
 * Scalar SSE2 only. No calls. Callee-saved GPRs are preserved.
 */

    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $64, %rsp

    # stack frame:
    #  0 smalldens, 8 smallpres, 16 f, 24 (1-f),
    # 32 c1, 40 c2, 48 c3, 56 r
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # flat
    mov %r8,  %rbx          # qp
    mov %rcx, %r15          # qm

    test %r12, %r12
    jle  .Ldone
    xor  %ebp, %ebp         # i = 0

.Lcell:
    movsd (%r14,%rbp,8), %xmm0      # f = flat[i]
    movsd %xmm0, 16(%rsp)
    movsd k1(%rip), %xmm1
    subsd %xmm0, %xmm1              # 1 - f
    movsd %xmm1, 24(%rsp)

    imul $7, %rbp, %r9             # r9 = 7*i
    xor  %r10d, %r10d              # v = 0

.Lvar:
    lea (%r9,%r10,1), %r11         # idx = 7*i + v
    lea (%r13,%r11,8), %rdi        # &q[idx] = s0 (cell i-2)

    movsd 0(%rdi),   %xmm0         # s0
    movsd 56(%rdi),  %xmm1         # s1
    movsd 112(%rdi), %xmm2         # s2
    movsd 168(%rdi), %xmm3         # s3
    movsd 224(%rdi), %xmm4         # s4

    # A = s0 - 2*s1 + s2  -> xmm6
    movapd %xmm1, %xmm5
    mulsd  k2(%rip), %xmm5
    movapd %xmm0, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm2, %xmm6
    # B = s0 - 4*s1 + 3*s2 -> xmm8
    movapd %xmm1, %xmm7
    mulsd  k4(%rip), %xmm7
    movapd %xmm0, %xmm8
    subsd  %xmm7, %xmm8
    movapd %xmm2, %xmm7
    mulsd  k3(%rip), %xmm7
    addsd  %xmm7, %xmm8
    # b1 -> xmm10
    movapd %xmm6, %xmm10
    mulsd  %xmm6, %xmm10
    mulsd  k13_12(%rip), %xmm10
    movapd %xmm8, %xmm11
    mulsd  %xmm8, %xmm11
    mulsd  k1_4(%rip), %xmm11
    addsd  %xmm11, %xmm10

    # C = s1 - 2*s2 + s3 -> xmm7
    movapd %xmm2, %xmm5
    mulsd  k2(%rip), %xmm5
    movapd %xmm1, %xmm7
    subsd  %xmm5, %xmm7
    addsd  %xmm3, %xmm7
    # D = s1 - s3 -> xmm8
    movapd %xmm1, %xmm8
    subsd  %xmm3, %xmm8
    # b2 -> xmm12
    movapd %xmm7, %xmm12
    mulsd  %xmm7, %xmm12
    mulsd  k13_12(%rip), %xmm12
    movapd %xmm8, %xmm11
    mulsd  %xmm8, %xmm11
    mulsd  k1_4(%rip), %xmm11
    addsd  %xmm11, %xmm12

    # E = s2 - 2*s3 + s4 -> xmm7
    movapd %xmm3, %xmm5
    mulsd  k2(%rip), %xmm5
    movapd %xmm2, %xmm7
    subsd  %xmm5, %xmm7
    addsd  %xmm4, %xmm7
    # F = 3*s2 - 4*s3 + s4 -> xmm8
    movapd %xmm2, %xmm8
    mulsd  k3(%rip), %xmm8
    movapd %xmm3, %xmm5
    mulsd  k4(%rip), %xmm5
    subsd  %xmm5, %xmm8
    addsd  %xmm4, %xmm8
    # b3 -> xmm13
    movapd %xmm7, %xmm13
    mulsd  %xmm7, %xmm13
    mulsd  k13_12(%rip), %xmm13
    movapd %xmm8, %xmm11
    mulsd  %xmm8, %xmm11
    mulsd  k1_4(%rip), %xmm11
    addsd  %xmm11, %xmm13

    # tau = |b1 - b3| -> xmm14
    movapd %xmm10, %xmm14
    subsd  %xmm13, %xmm14
    andpd  absmask(%rip), %xmm14

    # c1 = 1 + tau/(b1+eps)
    movapd %xmm10, %xmm0
    addsd  keps(%rip), %xmm0
    movapd %xmm14, %xmm1
    divsd  %xmm0, %xmm1
    addsd  k1(%rip), %xmm1
    movsd  %xmm1, 32(%rsp)
    # c2 = 1 + tau/(b2+eps)
    movapd %xmm12, %xmm0
    addsd  keps(%rip), %xmm0
    movapd %xmm14, %xmm1
    divsd  %xmm0, %xmm1
    addsd  k1(%rip), %xmm1
    movsd  %xmm1, 40(%rsp)
    # c3 = 1 + tau/(b3+eps)
    movapd %xmm13, %xmm0
    addsd  keps(%rip), %xmm0
    movapd %xmm14, %xmm1
    divsd  %xmm0, %xmm1
    addsd  k1(%rip), %xmm1
    movsd  %xmm1, 48(%rsp)

    # ---------- right face ----------
    movsd 32(%rsp), %xmm0
    mulsd dR1(%rip), %xmm0          # a1
    movsd 40(%rsp), %xmm1
    mulsd dR2(%rip), %xmm1          # a2
    movsd 48(%rsp), %xmm2
    mulsd dR3(%rip), %xmm2          # a3
    movapd %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3             # sum
    movapd %xmm0, %xmm4
    divsd  %xmm3, %xmm4             # w1
    movapd %xmm1, %xmm5
    divsd  %xmm3, %xmm5             # w2
    movapd %xmm2, %xmm6
    divsd  %xmm3, %xmm6             # w3

    # term1 = (w1*(2*s0 - 7*s1 + 11*s2))/6
    movsd 0(%rdi),   %xmm7
    mulsd k2(%rip), %xmm7
    movsd 56(%rdi),  %xmm8
    mulsd k7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd 112(%rdi), %xmm8
    mulsd k11(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm4, %xmm7
    divsd k6(%rip), %xmm7
    # term2 = (w2*(-s1 + 5*s2 + 2*s3))/6
    movsd 112(%rdi), %xmm8
    mulsd k5(%rip), %xmm8
    movsd 56(%rdi),  %xmm9
    subsd %xmm9, %xmm8
    movsd 168(%rdi), %xmm9
    mulsd k2(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm5, %xmm8
    divsd k6(%rip), %xmm8
    # term3 = (w3*(2*s2 + 5*s3 - s4))/6
    movsd 112(%rdi), %xmm9
    mulsd k2(%rip), %xmm9
    movsd 168(%rdi), %xmm10
    mulsd k5(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd 224(%rdi), %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm6, %xmm9
    divsd k6(%rip), %xmm9

    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7              # r
    # r = f*r + (1-f)*s2
    movsd 16(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    movsd 24(%rsp), %xmm9
    mulsd 112(%rdi), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 56(%rsp)           # store r

    # ---------- left face ----------
    movsd 32(%rsp), %xmm0
    mulsd dL1(%rip), %xmm0          # a1
    movsd 40(%rsp), %xmm1
    mulsd dL2(%rip), %xmm1          # a2
    movsd 48(%rsp), %xmm2
    mulsd dL3(%rip), %xmm2          # a3
    movapd %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3             # sum
    movapd %xmm0, %xmm4
    divsd  %xmm3, %xmm4             # w1
    movapd %xmm1, %xmm5
    divsd  %xmm3, %xmm5             # w2
    movapd %xmm2, %xmm6
    divsd  %xmm3, %xmm6             # w3

    # term1 = (w1*(-s0 + 5*s1 + 2*s2))/6
    movsd 56(%rdi),  %xmm7
    mulsd k5(%rip), %xmm7
    movsd 0(%rdi),   %xmm8
    subsd %xmm8, %xmm7
    movsd 112(%rdi), %xmm8
    mulsd k2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm4, %xmm7
    divsd k6(%rip), %xmm7
    # term2 = (w2*(2*s1 + 5*s2 - s3))/6
    movsd 56(%rdi),  %xmm8
    mulsd k2(%rip), %xmm8
    movsd 112(%rdi), %xmm9
    mulsd k5(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd 168(%rdi), %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm5, %xmm8
    divsd k6(%rip), %xmm8
    # term3 = (w3*(11*s2 - 7*s3 + 2*s4))/6
    movsd 112(%rdi), %xmm9
    mulsd k11(%rip), %xmm9
    movsd 168(%rdi), %xmm10
    mulsd k7(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd 224(%rdi), %xmm10
    mulsd k2(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm6, %xmm9
    divsd k6(%rip), %xmm9

    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7              # l
    # l = f*l + (1-f)*s2
    movsd 16(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    movsd 24(%rsp), %xmm9
    mulsd 112(%rdi), %xmm9
    addsd %xmm9, %xmm8              # xmm8 = l

    # ---------- monotonicity check ----------
    movsd 112(%rdi), %xmm9          # s2
    movsd 56(%rsp), %xmm10
    subsd %xmm9, %xmm10             # r - s2
    movapd %xmm9, %xmm11
    subsd %xmm8, %xmm11             # s2 - l
    mulsd %xmm11, %xmm10            # (r-s2)*(s2-l)
    xorpd %xmm12, %xmm12
    ucomisd %xmm10, %xmm12          # 0 >= product ?  (false for NaN)
    jae .Lclamp
    movsd 56(%rsp), %xmm10          # r
    jmp .Lstore
.Lclamp:
    movapd %xmm9, %xmm10            # r = s2
    movapd %xmm9, %xmm8             # l = s2
.Lstore:
    movsd %xmm10, (%rbx,%r11,8)     # qp[idx] = r
    movsd %xmm8,  (%r15,%r11,8)     # qm[idx] = l

    inc  %r10
    cmp  $7, %r10
    jb   .Lvar

    # ---------- positivity floors for qm and qp of cell i ----------
    movsd 0(%rsp), %xmm1            # smalldens
    movsd (%r15,%r9,8), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%r9,8)
    movsd (%rbx,%r9,8), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r9,8)

    movsd 8(%rsp), %xmm1            # smallpres
    movsd 32(%r15,%r9,8), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r15,%r9,8)
    movsd 32(%rbx,%r9,8), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx,%r9,8)

    inc  %rbp
    cmp  %r12, %rbp
    jb   .Lcell

.Ldone:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .balign 16
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
k1:     .double 1.0
k2:     .double 2.0
k3:     .double 3.0
k4:     .double 4.0
k5:     .double 5.0
k6:     .double 6.0
k7:     .double 7.0
k11:    .double 11.0
k13_12: .double 1.0833333333333333
k1_4:   .double 0.25
keps:   .double 1e-36
dR1:    .double 0.1
dR2:    .double 0.6
dR3:    .double 0.3
dL1:    .double 0.3
dL2:    .double 0.6
dL3:    .double 0.1

    .section .note.GNU-stack,"",@progbits
