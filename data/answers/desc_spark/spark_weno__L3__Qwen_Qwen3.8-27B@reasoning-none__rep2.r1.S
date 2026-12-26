.text
.globl spark_weno

# x86-64, Linux, System V ABI
#
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)

section .rodata
.align 8
.Lc1312: .quad 0x3FF4924924924924    # 13/12
.Lc14:   .quad 0x3F80000000000000    # 1/4
.Lc1e36: .quad 0x012C000000000000    # 1e-36
.Lc01:   .quad 0x3FACCCCCCCCCCCCD    # 0.1
.Lc03:   .quad 0x3FD3333333333333    # 0.3
.Lc06:   .quad 0x3FE3333333333333    # 0.6
.Lc16:   .quad 0x3FC5555555555555    # 1/6
.Lc56:   .quad 0x3FECCCCCCCCCCCCD    # 5/6
.Lc76:   .quad 0x3FE7333333333333    # 7/6
.Lc116:  .quad 0x3FF1333333333333    # 11/6
.Lcn16:  .quad 0xBFE5555555555555    # -1/6
.Lcn76:  .quad 0xBFE7333333333333    # -7/6
.Lc2:    .quad 0x4000000000000000    # 2
.Lc3:    .quad 0x4008000000000000    # 3
.Lc4:    .quad 0x4010000000000000    # 4
.Lc1:    .quad 0x3FF0000000000000    # 1.0
.Lcm1:   .quad 0xBFF0000000000000    # -1.0

section .text
spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $128, %rsp

    # Prologue
    movq    %rdi,  %r12        # r12 = n
    movq    %rsi,  %r13        # r13 = q
    movq    %rdx,  %r14        # r14 = flat
    movsd   %xmm0, 8(%rsp)     # smalldens
    movsd   %xmm1, 0(%rsp)     # smallpres
    movq    %rcx,  %r15        # r15 = qm
    movq    %r8,   %r11        # r11 = qp

    testq   %r12, %r12
    jle     .Lret

    xorq    %rbx, %rbx         # cell index i

.Lcell:
    # cell_base = q + (i+2)*56
    leaq    (%r13,%rbx,56), %rax
    addq    $112, %rax          # (i+2)*56
    movq    %rax, %r10          # r10 = cell_base (points to cell i-2 start)

    xorq    %r14, %r14         # variable index v
    leaq    (%rax,%r14,8), %r13  # r13 = q + (i+2)*56 + v = &s0

.Lvar:
    # Load s0..s4
    movsd   0(%r13),  %xmm0     # s0
    movsd   56(%r13), %xmm1     # s1
    movsd   112(%r13), %xmm2    # s2
    movsd   168(%r13), %xmm3    # s3
    movsd   224(%r13), %xmm4    # s4

    # ---- Smoothness b1 ----
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm5
    movsd   .Lc2(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm5        # s0 - 2*s1
    addsd   %xmm2, %xmm5
    # b1 = 13/12 * t1^2
    mulsd   %xmm5, %xmm5
    movsd   .Lc1312(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm6
    movsd   .Lc4(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm6        # s0 - 4*s1
    movsd   %xmm2, %xmm7
    movsd   .Lc3(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc14(%rip), %xmm6
    addsd   %xmm6, %xmm5
    # b1 in xmm5

    # ---- Smoothness b2 ----
    # t1 = s1 - 2*s2 + s3
    movsd   %xmm2, %xmm6
    movsd   .Lc2(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm6
    # t2 = s1 - s3
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc14(%rip), %xmm7
    addsd   %xmm7, %xmm6
    # b2 in xmm6

    # ---- Smoothness b3 ----
    # t1 = s2 - 2*s3 + s4
    movsd   %xmm3, %xmm7
    movsd   .Lc2(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1312(%rip), %xmm7
    # t2 = 3*s2 - 4*s3 + s4
    movsd   %xmm2, %xmm8
    movsd   .Lc3(%rip), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    movsd   .Lc4(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm8
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc14(%rip), %xmm8
    addsd   %xmm8, %xmm7
    # b3 in xmm7

    # ---- tau = |b1 - b3| ----
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    # abs
    movsd   %xmm8, %xmm9
    comisd  %xmm9, %xmm9
    jns     .Ltau_pos
    movsd   .Lcm1(%rip), %xmm9
    mulsd   %xmm9, %xmm8
.Ltau_pos:
    # tau in xmm8

    # ---- c1, c2, c3 ----
    # c1 = 1 + tau/(b1 + 1e-36)
    movsd   %xmm5, %xmm9
    addsd   .Lc1e36(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lc1(%rip), %xmm10
    # c1 in xmm10

    # c2 = 1 + tau/(b2 + 1e-36)
    movsd   %xmm6, %xmm9
    addsd   .Lc1e36(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lc1(%rip), %xmm10
    movsd   %xmm10, %xmm11    # c2 in xmm11

    # c3 = 1 + tau/(b3 + 1e-36)
    movsd   %xmm7, %xmm9
    addsd   .Lc1e36(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lc1(%rip), %xmm10
    # c3 in xmm10, c2 in xmm11, c1 in xmm10 (overwritten)
    # Let me redo: c1 in xmm10, c2 in xmm11, c3 needs another reg
    # Actually I overwrote c1. Let me restart c computation more carefully.

    # Restart c computation with careful registers:
    # We have: s0=xmm0, s1=xmm1, s2=xmm2, s3=xmm3, s4=xmm4
    # b1=xmm5, b2=xmm6, b3=xmm7, tau=xmm8
    # c1 = 1 + tau/(b1+1e-36)
    movsd   %xmm5, %xmm9
    addsd   .Lc1e36(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lc1(%rip), %xmm10
    movsd   %xmm10, 80(%rsp)   # c1 stored

    # c2 = 1 + tau/(b2+1e-36)
    movsd   %xmm6, %xmm9
    addsd   .Lc1e36(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lc1(%rip), %xmm10
    movsd   %xmm10, 88(%rsp)   # c2 stored

    # c3 = 1 + tau/(b3+1e-36)
    movsd   %xmm7, %xmm9
    addsd   .Lc1e36(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lc1(%rip), %xmm10
    movsd   %xmm10, 96(%rsp)   # c3 stored

    # ---- Right face candidates ----
    # R0 = (2*s0 - 7*s1 + 11*s2)/6 = (1/3)*s0 - (7/6)*s1 + (11/6)*s2
    movsd   %xmm0, %xmm9
    # 2*s0/6 = s0/3
    # Actually let me just use the fractions:
    # R0 = s0*(2/6) + s1*(-7/6) + s2*(11/6)
    movsd   %xmm0, %xmm9
    movsd   .Lc13(%rip), %xmm10   # 2/6 = 1/3
    # Wait, I don't have 1/3 constant. Let me compute 2/6 = 1/3.
    # I'll use: (2*s0)/6 = s0/3. I need 1/3 = 0x3FD5555555555555
    # Let me just compute with the existing constants:
    # R0 = (2*s0 - 7*s1 + 11*s2)/6
    # = 2*s0/6 - 7*s1/6 + 11*s2/6
    movsd   %xmm0, %xmm9
    movsd   .Lc2(%rip), %xmm10
    mulsd   %xmm10, %xmm9        # 2*s0
    movsd   %xmm1, %xmm10
    movsd   .Lc7(%rip), %xmm11   # 7
    # I don't have 7. Let me add it.

    # I realize I need more constants. Let me restructure.
    # For the candidates, I'll compute the numerator and divide by 6.

    # R0_num = 2*s0 - 7*s1 + 11*s2
    movsd   %xmm0, %xmm9
    movsd   .Lc2(%rip), %xmm10
    mulsd   %xmm10, %xmm9        # 2*s0
    movsd   %xmm1, %xmm10
    # need 7
    # Let me add constants for 7, 5, 11, 1/6, 5/6, 7/6, 11/6, -1/6, -7/6

    # This is getting messy. Let me use a different approach:
    # Compute each term with multiplication by the precomputed fraction.
    # I already have: 1/6, 5/6, 7/6, 11/6, -1/6, -7/6
    # And I need: 1/3 = 2/6 (which is .Lc13 if I add it), 2/6, 11/6, etc.

    # Let me just add the missing constants.
    # For now, let me use a simpler approach: compute the linear combination
    # using the fractions I have plus additional ones.

    # R0 = (1/3)*s0 + (-7/6)*s1 + (11/6)*s2
    # 1/3 = 0x3FD5555555555555
    movsd   %xmm0, %xmm9
    movsd   .Lc13(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm1, %xmm10
    movsd   .Lcn76(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    movsd   .Lc116(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 104(%rsp)     # R0

    # R1 = (-1/6)*s1 + (5/6)*s2 + (1/3)*s3
    movsd   %xmm1, %xmm9
    movsd   .Lcn16(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    movsd   .Lc56(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lc13(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 112(%rsp)     # R1

    # R2 = (1/3)*s2 + (5/6)*s3 + (-1/6)*s4
    movsd   %xmm2, %xmm9
    movsd   .Lc13(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lc56(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm4, %xmm10
    movsd   .Lcn16(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 120(%rsp)     # R2

    # Right face weighted sum:
    # w0 = 0.1*c1, w1 = 0.6*c2, w2 = 0.3*c3
    # num = w0*R0 + w1*R1 + w2*R2
    # den = w0 + w1 + w2

    movsd   80(%rsp), %xmm9      # c1
    movsd   .Lc01(%rip), %xmm10
    mulsd   %xmm10, %xmm9        # w0
    movsd   104(%rsp), %xmm11
    mulsd   %xmm11, %xmm9        # w0*R0

    movsd   88(%rsp), %xmm10     # c2
    movsd   .Lc06(%rip), %xmm11
    mulsd   %xmm11, %xmm10       # w1
    movsd   112(%rsp), %xmm11
    mulsd   %xmm11, %xmm10       # w1*R1
    addsd   %xmm10, %xmm9

    movsd   96(%rsp), %xmm10     # c3
    movsd   .Lc03(%rip), %xmm11
    mulsd   %xmm11, %xmm10       # w2
    movsd   120(%rsp), %xmm11
    mulsd   %xmm11, %xmm10       # w2*R2
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 128(%rsp)     # num

    # den = 0.1*c1 + 0.6*c2 + 0.3*c3
    movsd   80(%rsp), %xmm9
    movsd   .Lc01(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   88(%rsp), %xmm10
    movsd   .Lc06(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   96(%rsp), %xmm10
    movsd   .Lc03(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    # right = num/den
    movsd   128(%rsp), %xmm10
    divsd   %xmm9, %xmm10
    movsd   %xmm10, 136(%rsp)    # right face before mix

    # ---- Left face candidates ----
    # L0 = (-1/6)*s0 + (5/6)*s1 + (1/3)*s2
    movsd   %xmm0, %xmm9
    movsd   .Lcn16(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm1, %xmm10
    movsd   .Lc56(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    movsd   .Lc13(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 144(%rsp)     # L0

    # L1 = (1/3)*s1 + (5/6)*s2 + (-1/6)*s3
    movsd   %xmm1, %xmm9
    movsd   .Lc13(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    movsd   .Lc56(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lcn16(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 152(%rsp)     # L1

    # L2 = (11/6)*s2 + (-7/6)*s3 + (1/3)*s4
    movsd   %xmm2, %xmm9
    movsd   .Lc116(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lcn76(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm4, %xmm10
    movsd   .Lc13(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 160(%rsp)     # L2

    # Left face weighted sum:
    # w0 = 0.3*c1, w1 = 0.6*c2, w2 = 0.1*c3
    movsd   80(%rsp), %xmm9
    movsd   .Lc03(%rip), %xmm10
    mulsd   %xmm10, %xmm9        # w0
    movsd   144(%rsp), %xmm11
    mulsd   %xmm11, %xmm9        # w0*L0

    movsd   88(%rsp), %xmm10
    movsd   .Lc06(%rip), %xmm11
    mulsd   %xmm11, %xmm10       # w1
    movsd   152(%rsp), %xmm11
    mulsd   %xmm11, %xmm10       # w1*L1
    addsd   %xmm10, %xmm9

    movsd   96(%rsp), %xmm10
    movsd   .Lc01(%rip), %xmm11
    mulsd   %xmm11, %xmm10       # w2
    movsd   160(%rsp), %xmm11
    mulsd   %xmm11, %xmm10       # w2*L2
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 168(%rsp)     # num

    # den = 0.3*c1 + 0.6*c2 + 0.1*c3
    movsd   80(%rsp), %xmm9
    movsd   .Lc03(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    movsd   88(%rsp), %xmm10
    movsd   .Lc06(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    movsd   96(%rsp), %xmm10
    movsd   .Lc01(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    # left = num/den
    movsd   168(%rsp), %xmm10
    divsd   %xmm9, %xmm10
    movsd   %xmm10, 176(%rsp)    # left face before mix

    # ---- Mix with flat ----
    # flat[i]
    leaq    (%r14,%rbx,8), %rax
    movsd   (%rax), %xmm9

    # right = flat*right + (1-flat)*s2
    movsd   136(%rsp), %xmm10
    mulsd   %xmm9, %xmm10
    movsd   .Lc1(%rip), %xmm11
    subsd   %xmm9, %xmm11
    movsd   %xmm2, %xmm11
    mulsd   %xmm11, %xmm11
    # Wait, I need (1-flat)*s2
    # Let me redo:
    movsd   136(%rsp), %xmm10
    movsd   %xmm9, %xmm11
    mulsd   %xmm11, %xmm10       # flat*right
    movsd   .Lc1(%rip), %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm12, %xmm11       # 1-flat
    movsd   %xmm2, %xmm12
    mulsd   %xmm12, %xmm11       # (1-flat)*s2
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 184(%rsp)    # right after mix

    # left = flat*left + (1-flat)*s2
    movsd   176(%rsp), %xmm10
    movsd   %xmm9, %xmm11
    mulsd   %xmm11, %xmm10       # flat*left
    movsd   .Lc1(%rip), %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm12, %xmm11       # 1-flat
    movsd   %xmm2, %xmm12
    mulsd   %xmm12, %xmm11       # (1-flat)*s2
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 192(%rsp)    # left after mix

    # ---- Check (right-s2)*(s2-left) <= 0 ----
    movsd   184(%rsp), %xmm9
    movsd   %xmm2, %xmm10
    subsd   %xmm10, %xmm9        # right - s2
    movsd   %xmm2, %xmm10
    movsd   192(%rsp), %xmm11
    subsd   %xmm11, %xmm10       # s2 - left
    mulsd   %xmm10, %xmm9        # (right-s2)*(s2-left)
    movsd   %xmm9, %xmm10
    comisd  %xmm10, %xmm10
    jg      .Lno_clamp
    # If <= 0, both = s2
    movsd   %xmm2, %xmm9
    movsd   %xmm9, 184(%rsp)
    movsd   %xmm9, 192(%rsp)
.Lno_clamp:

    # ---- Store to qm and qp ----
    # qm[7*i+v] and qp[7*i+v]
    leaq    (%r15,%rbx,56,%r14,8), %rax
    movsd   184(%rsp), %xmm9
    movsd   %xmm9, (%rax)
    leaq    (%r11,%rbx,56,%r14,8), %rax
    movsd   192(%rsp), %xmm9
    movsd   %xmm9, (%rax)

    # Next variable
    addq    $1, %r14
    cmpq    $7, %r14
    jne     .Lvar

    # ---- Clamp density and pressure ----
    # qm[7*i+0] >= smalldens
    leaq    (%r15,%rbx,56), %rax
    movsd   8(%rsp), %xmm9       # smalldens
    movsd   (%rax), %xmm10
    comisd  %xmm9, %xmm10
    jge     .Ldens_ok_qm
    movsd   %xmm9, (%rax)
.Ldens_ok_qm:
    # qm[7*i+4] >= smallpres
    movsd   0(%rsp), %xmm9       # smallpres
    movsd   32(%rax), %xmm10
    comisd  %xmm9, %xmm10
    jge     .Lpres_ok_qm
    movsd   %xmm9, 32(%rax)
.Lpres_ok_qm:
    # qp[7*i+0] >= smalldens
    leaq    (%r11,%rbx,56), %rax
    movsd   8(%rsp), %xmm9
    movsd   (%rax), %xmm10
    comisd  %xmm9, %xmm10
    jge     .Ldens_ok_qp
    movsd   %xmm9, (%rax)
.Ldens_ok_qp:
    # qp[7*i+4] >= smallpres
    movsd   0(%rsp), %xmm9
    movsd   32(%rax), %xmm10
    comisd  %xmm9, %xmm10
    jge     .Lpres_ok_qp
    movsd   %xmm9, 32(%rax)
.Lpres_ok_qp:

    # Next cell
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jne     .Lcell

.Lret:
    addq    $128, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
