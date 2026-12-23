# spark_weno - x86-64 SysV, AT&T syntax
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

    .section .rodata
    .align 8
c2_0:   .double 2.0
c3_0:   .double 3.0
c4_0:   .double 4.0
c0_25:  .double 0.25
c1_0:   .double 1.0
c1em36: .double 1e-36
c0_1:   .double 0.1
c0_6:   .double 0.6
c0_3:   .double 0.3
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_weno
    .type spark_weno,@function

# Stack layout (relative to rsp after prologue):
#   0(%rsp)  = smalldens
#   8(%rsp)  = smallpres
#   16(%rsp) = 13.0/12.0
#   24(%rsp) = 2.0/6.0   (= -7/6's companion / 1/3)
#   32(%rsp) = -7.0/6.0
#   40(%rsp) = 11.0/6.0
#   48(%rsp) = -1.0/6.0
#   56(%rsp) = 5.0/6.0
#
# r10 = current q row base (= &q[7*i])
# r13 = current qm row base
# r14 = current qp row base
# r15 = current flat pointer
# r9  = i

.macro VBLOCK off, tag
    movsd \off(%r10), %xmm0
    movsd 56+\off(%r10), %xmm1
    movsd 112+\off(%r10), %xmm2
    movsd 168+\off(%r10), %xmm3
    movsd 224+\off(%r10), %xmm4

    # ---- b1 from s0,s1,s2 ----
    movsd %xmm1, %xmm6
    mulsd c2_0(%rip), %xmm6
    movsd %xmm0, %xmm5
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5

    movsd %xmm1, %xmm7
    mulsd c4_0(%rip), %xmm7
    movsd %xmm0, %xmm9
    subsd %xmm7, %xmm9
    movsd %xmm2, %xmm8
    mulsd c3_0(%rip), %xmm8
    addsd %xmm8, %xmm9

    mulsd %xmm5, %xmm5
    mulsd 16(%rsp), %xmm5
    mulsd %xmm9, %xmm9
    mulsd c0_25(%rip), %xmm9
    addsd %xmm9, %xmm5
    movsd %xmm5, %xmm10

    # ---- b2 from s1,s2,s3 ----
    movsd %xmm2, %xmm6
    mulsd c2_0(%rip), %xmm6
    movsd %xmm1, %xmm5
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7

    mulsd %xmm5, %xmm5
    mulsd 16(%rsp), %xmm5
    mulsd %xmm7, %xmm7
    mulsd c0_25(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm11

    # ---- b3 from s2,s3,s4 ----
    movsd %xmm3, %xmm6
    mulsd c2_0(%rip), %xmm6
    movsd %xmm2, %xmm5
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5

    movsd %xmm2, %xmm7
    mulsd c3_0(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd c4_0(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7

    mulsd %xmm5, %xmm5
    mulsd 16(%rsp), %xmm5
    mulsd %xmm7, %xmm7
    mulsd c0_25(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm12

    # ---- tau = |b1 - b3| ----
    movsd %xmm10, %xmm6
    subsd %xmm12, %xmm6
    andpd absmask(%rip), %xmm6
    movsd %xmm6, %xmm13

    # ---- bi = 1 + tau/(bi+eps) ----
    movsd %xmm10, %xmm6
    addsd c1em36(%rip), %xmm6
    movsd %xmm13, %xmm7
    divsd %xmm6, %xmm7
    addsd c1_0(%rip), %xmm7
    movsd %xmm7, %xmm10

    movsd %xmm11, %xmm6
    addsd c1em36(%rip), %xmm6
    movsd %xmm13, %xmm7
    divsd %xmm6, %xmm7
    addsd c1_0(%rip), %xmm7
    movsd %xmm7, %xmm11

    movsd %xmm12, %xmm6
    addsd c1em36(%rip), %xmm6
    movsd %xmm13, %xmm7
    divsd %xmm6, %xmm7
    addsd c1_0(%rip), %xmm7
    movsd %xmm7, %xmm12

    # ---- up ----
    movsd %xmm10, %xmm5
    mulsd c0_1(%rip), %xmm5
    movsd %xmm11, %xmm6
    mulsd c0_6(%rip), %xmm6
    movsd %xmm12, %xmm7
    mulsd c0_3(%rip), %xmm7

    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd c1_0(%rip), %xmm9
    divsd %xmm8, %xmm9

    mulsd %xmm9, %xmm5
    mulsd %xmm9, %xmm6
    mulsd %xmm9, %xmm7

    movsd %xmm0, %xmm13
    mulsd 24(%rsp), %xmm13
    movsd %xmm1, %xmm14
    mulsd 32(%rsp), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm2, %xmm14
    mulsd 40(%rsp), %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm5, %xmm13

    movsd %xmm1, %xmm14
    mulsd 48(%rsp), %xmm14
    movsd %xmm2, %xmm15
    mulsd 56(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd 24(%rsp), %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm6, %xmm14

    addsd %xmm14, %xmm13

    movsd %xmm2, %xmm14
    mulsd 24(%rsp), %xmm14
    movsd %xmm3, %xmm15
    mulsd 56(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm4, %xmm15
    mulsd 48(%rsp), %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm7, %xmm14

    addsd %xmm14, %xmm13

    movsd (%r15), %xmm15
    mulsd %xmm15, %xmm13
    movsd c1_0(%rip), %xmm14
    subsd %xmm15, %xmm14
    movsd %xmm2, %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm8, %xmm13
    movsd %xmm13, %xmm9

    # ---- um ----
    movsd %xmm10, %xmm5
    mulsd c0_3(%rip), %xmm5
    movsd %xmm11, %xmm6
    mulsd c0_6(%rip), %xmm6
    movsd %xmm12, %xmm7
    mulsd c0_1(%rip), %xmm7

    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd c1_0(%rip), %xmm13
    divsd %xmm8, %xmm13

    mulsd %xmm13, %xmm5
    mulsd %xmm13, %xmm6
    mulsd %xmm13, %xmm7

    movsd %xmm0, %xmm14
    mulsd 48(%rsp), %xmm14
    movsd %xmm1, %xmm15
    mulsd 56(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm2, %xmm15
    mulsd 24(%rsp), %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm5, %xmm14

    movsd %xmm1, %xmm15
    mulsd 24(%rsp), %xmm15
    movsd %xmm2, %xmm8
    mulsd 56(%rsp), %xmm8
    addsd %xmm8, %xmm15
    movsd %xmm3, %xmm8
    mulsd 48(%rsp), %xmm8
    addsd %xmm8, %xmm15
    mulsd %xmm6, %xmm15

    addsd %xmm15, %xmm14

    movsd %xmm2, %xmm15
    mulsd 40(%rsp), %xmm15
    movsd %xmm3, %xmm8
    mulsd 32(%rsp), %xmm8
    addsd %xmm8, %xmm15
    movsd %xmm4, %xmm8
    mulsd 24(%rsp), %xmm8
    addsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15

    addsd %xmm15, %xmm14

    movsd (%r15), %xmm8
    mulsd %xmm8, %xmm14
    movsd c1_0(%rip), %xmm15
    subsd %xmm8, %xmm15
    movsd %xmm2, %xmm8
    mulsd %xmm15, %xmm8
    addsd %xmm8, %xmm14

    # ---- monotonicity clamp ----
    movsd %xmm9, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm5
    ja store_\tag
    movsd %xmm2, %xmm9
    movsd %xmm2, %xmm14
store_\tag:
    movsd %xmm9, \off(%r14)
    movsd %xmm14, \off(%r13)
.endm

spark_weno:
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    mov $13, %eax
    cvtsi2sd %eax, %xmm2
    mov $12, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, 16(%rsp)

    mov $2, %eax
    cvtsi2sd %eax, %xmm2
    mov $6, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, 24(%rsp)

    mov $-7, %eax
    cvtsi2sd %eax, %xmm2
    mov $6, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, 32(%rsp)

    mov $11, %eax
    cvtsi2sd %eax, %xmm2
    mov $6, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, 40(%rsp)

    mov $-1, %eax
    cvtsi2sd %eax, %xmm2
    mov $6, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, 48(%rsp)

    mov $5, %eax
    cvtsi2sd %eax, %xmm2
    mov $6, %eax
    cvtsi2sd %eax, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, 56(%rsp)

    xor %r9, %r9
    mov %rsi, %r10
    mov %rcx, %r13
    mov %r8, %r14
    mov %rdx, %r15

.Louter:
    cmp %rdi, %r9
    jge .Ldone

    VBLOCK 0, v0
    VBLOCK 8, v1
    VBLOCK 16, v2
    VBLOCK 24, v3
    VBLOCK 32, v4
    VBLOCK 40, v5
    VBLOCK 48, v6

    movsd 0(%r14), %xmm0
    maxsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r14)

    movsd 32(%r14), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%r14)

    movsd 0(%r13), %xmm0
    maxsd 0(%rsp), %xmm0
    movsd %xmm0, 0(%r13)

    movsd 32(%r13), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%r13)

    add $56, %r10
    add $56, %r13
    add $56, %r14
    add $8, %r15
    inc %r9
    jmp .Louter

.Ldone:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    ret

    .size spark_weno, .-spark_weno
