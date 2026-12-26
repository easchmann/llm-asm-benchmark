.text
.globl spark_weno

.section .rodata
.align 8
.Lc1312: .quad 0x3FF4924924924924
.Lc14:   .quad 0x3F80000000000000
.Lc1e36: .quad 0x012C000000000000
.Lc01:   .quad 0x3FACCCCCCCCCCCCD
.Lc03:   .quad 0x3FD3333333333333
.Lc06:   .quad 0x3FE3333333333333
.Lc16:   .quad 0x3FC5555555555555
.Lc56:   .quad 0x3FECCCCCCCCCCCCD
.Lc76:   .quad 0x3FE7333333333333
.Lc116:  .quad 0x3FF1333333333333
.Lcn16:  .quad 0xBFE5555555555555
.Lcn76:  .quad 0xBFE7333333333333
.Lcn13:  .quad 0xBFC5555555555555
.Lcn56:  .quad 0xBFECCCCCCCCCCCCD
.Lc1:    .quad 0x3FF0000000000000
.Lcm1:   .quad 0xBFF0000000000000
.Lc2:    .quad 0x4000000000000000
.Lc3:    .quad 0x4008000000000000
.Lc4:    .quad 0x4010000000000000

.section .text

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
    subq    $512, %rsp

    movq    %rdi,  %r12
    movq    %rsi,  %r13
    movq    %rdx,  %r14
    movsd   %xmm0, 8(%rsp)
    movsd   %xmm1, 0(%rsp)
    movq    %rcx,  %r15
    movq    %r8,   %r11

    testq   %r12, %r12
    jle     .Lret

    xorq    %rbx, %rbx
.Lcell:
    xorq    %r10, %r10
.Lvar:
    movq    %rbx, %rax
    imulq   $56, %rax
    addq    %r13, %rax
    movq    %r10, %rdx
    shll    $3, %edx
    addq    %rdx, %rax

    movsd   0(%rax),   %xmm2
    movsd   56(%rax),  %xmm3
    movsd   112(%rax), %xmm4
    movsd   168(%rax), %xmm5
    movsd   224(%rax), %xmm6

    movsd   .Lc1312(%rip), %xmm7
    movsd   .Lc14(%rip),   %xmm8

    # b1
    movsd   %xmm2, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lc2(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    subsd   %xmm11, %xmm9
    movsd   %xmm2, %xmm10
    movsd   %xmm3, %xmm11
    movsd   .Lc4(%rip), %xmm13
    mulsd   %xmm11, %xmm13
    subsd   %xmm13, %xmm10
    movsd   %xmm4, %xmm11
    movsd   .Lc3(%rip), %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm10
    mulsd   %xmm9, %xmm9
    mulsd   %xmm7, %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 16(%rsp)

    # b2
    movsd   %xmm3, %xmm10
    addsd   %xmm5, %xmm10
    movsd   %xmm4, %xmm11
    movsd   .Lc2(%rip), %xmm13
    mulsd   %xmm11, %xmm13
    subsd   %xmm13, %xmm10
    movsd   %xmm3, %xmm11
    subsd   %xmm5, %xmm11
    mulsd   %xmm10, %xmm10
    mulsd   %xmm7, %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 24(%rsp)

    # b3
    movsd   %xmm4, %xmm11
    addsd   %xmm6, %xmm11
    movsd   %xmm5, %xmm13
    movsd   .Lc2(%rip), %xmm14
    mulsd   %xmm13, %xmm14
    subsd   %xmm14, %xmm11
    movsd   %xmm4, %xmm13
    movsd   .Lc3(%rip), %xmm14
    mulsd   %xmm13, %xmm14
    movsd   %xmm5, %xmm15
    movsd   .Lc4(%rip), %xmm0
    mulsd   %xmm15, %xmm0
    subsd   %xmm0, %xmm14
    addsd   %xmm6, %xmm14
    mulsd   %xmm11, %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm14, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm11
    movsd   %xmm11, 32(%rsp)

    # tau
    movsd   16(%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2
    comisd  %xmm2, %xmm2
    jns     .Ltau_ok
    mulsd   .Lcm1(%rip), %xmm0
.Ltau_ok:
    movsd   %xmm0, 40(%rsp)

    # c1
    movsd   16(%rsp), %xmm0
    addsd   .Lc1e36(%rip), %xmm0
    movsd   40(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lc1(%rip), %xmm1
    movsd   %xmm1, 48(%rsp)
    # c2
    movsd   24(%rsp), %xmm0
    addsd   .Lc1e36(%rip), %xmm0
    movsd   40(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lc1(%rip), %xmm1
    movsd   %xmm1, 56(%rsp)
    # c3
    movsd   32(%rsp), %xmm0
    addsd   .Lc1e36(%rip), %xmm0
    movsd   40(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lc1(%rip), %xmm1
    movsd   %xmm1, 64(%rsp)

    # Right face: candidates and weights
    # R0 = 1/3*s0 - 7/6*s1 + 11/6*s2
    movsd   %xmm2, %xmm0
    movsd   .Lc16(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm3, %xmm1
    movsd   .Lcn76(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm4, %xmm1
    movsd   .Lc116(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 72(%rsp)
    # R1 = -1/6*s1 + 5/6*s2 + 1/3*s3
    movsd   %xmm3, %xmm0
    movsd   .Lcn16(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm4, %xmm1
    movsd   .Lc56(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm5, %xmm1
    movsd   .Lc16(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 80(%rsp)
    # R2 = 1/3*s2 + 5/6*s3 - 1/6*s4
    movsd   %xmm4, %xmm0
    movsd   .Lc16(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm5, %xmm1
    movsd   .Lc56(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    movsd   .Lcn16(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 88(%rsp)

    # Weighted right
    movsd   48(%rsp), %xmm0
    movsd   .Lc01(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   56(%rsp), %xmm1
    movsd   .Lc06(%rip), %xmm3
    mulsd   %xmm3, %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    movsd   .Lc03(%rip), %xmm3
    mulsd   %xmm3, %xmm1
    movsd   88(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)

    # Weight sum for right
    movsd   48(%rsp), %xmm0
    movsd   .Lc01(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    movsd   .Lc06(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    movsd   .Lc03(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)

    # right = 96/104
    movsd   96(%rsp), %xmm0
    movsd   104(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 112(%rsp)

    # Left face
    # L0 = -1/6*s0 + 5/6*s1 + 1/3*s2
    movsd   %xmm2, %xmm0
    movsd   .Lcn16(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm3, %xmm1
    movsd   .Lc56(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm4, %xmm1
    movsd   .Lc16(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 120(%rsp)
    # L1 = 1/3*s1 + 5/6*s2 - 1/6*s3
    movsd   %xmm3, %xmm0
    movsd   .Lc16(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm4, %xmm1
    movsd   .Lc56(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm5, %xmm1
    movsd   .Lcn16(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)
    # L2 = 11/6*s2 - 7/6*s3 + 1/3*s4
    movsd   %xmm4, %xmm0
    movsd   .Lc116(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm5, %xmm1
    movsd   .Lcn76(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm6, %xmm1
    movsd   .Lc16(%rip), %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)

    # Weighted left
    movsd   48(%rsp), %xmm0
    movsd   .Lc03(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   120(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   56(%rsp), %xmm1
    movsd   .Lc06(%rip), %xmm3
    mulsd   %xmm3, %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    movsd   .Lc01(%rip), %xmm3
    mulsd   %xmm3, %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)

    # Weight sum for left
    movsd   48(%rsp), %xmm0
    movsd   .Lc03(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    movsd   .Lc06(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    movsd   .Lc01(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)

    # left = 144/152
    movsd   144(%rsp), %xmm0
    movsd   152(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)

    # Mix with flat
    movq    %rbx, %rax
    shll    $3, %eax
    addq    %r14, %rax
    movsd   (%rax), %xmm4

    # right = flat*right + (1-flat)*s2
    movsd   112(%rsp), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    movsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm4, %xmm2
    # Wait, I need s2 which is in xmm4 but I just used it for flat. Let me reload.
    movsd   112(%rsp), %xmm0
    movsd   %xmm5, %xmm2  # s2
    movsd   %xmm4, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    movsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm1
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, 168(%rsp)

    # left = flat*left + (1-flat)*s2
    movsd   160(%rsp), %xmm0
    movsd   %xmm5, %xmm2
    movsd   %xmm4, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    movsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm1
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, 176(%rsp)

    # Check (right-s2)*(s2-left) <= 0
    movsd   168(%rsp), %xmm0
    movsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm5, %xmm1
    movsd   176(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    # If xmm0 <= 0, both = s2
    movsd   %xmm0, %xmm1
    comisd  %xmm1, %xmm1
    jg      .Lno_clamp
    movsd   %xmm5, %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   %xmm0, 176(%rsp)
.Lno_clamp:

    # Write to qm and qp
    # qm[7*i+v] and qp[7*i+v]
    movq    %rbx, %rax
    imulq   $56, %rax
    movq    %r10, %rdx
    shll    $3, %edx
    addq    %rdx, %rax

    movsd   168(%rsp), %xmm0
    movsd   %xmm0, (%r15,%rax)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, (%r11,%rax)

    # Next variable
    addq    $1, %r10
    cmpq    $7, %r10
    jne     .Lvar

    # After all 7 vars, clamp density and pressure
    # qm[7*i+0] >= smalldens, qm[7*i+4] >= smallpres
    # qp[7*i+0] >= smalldens, qp[7*i+4] >= smallpres
    movq    %rbx, %rax
    imulq   $56, %rax

    # Density of qm (offset 0)
    movsd   8(%rsp), %xmm0  # smalldens
    movsd   (%r15,%rax), %xmm1
    comisd  %xmm0, %xmm1
    jge     .Ldens_ok_qm
    movsd   %xmm0, (%r15,%rax)
.Ldens_ok_qm:
    # Pressure of qm (offset 4*8=32)
    movsd   0(%rsp), %xmm0  # smallpres
    movsd   32(%r15,%rax), %xmm1
    comisd  %xmm0, %xmm1
    jge     .Lpres_ok_qm
    movsd   %xmm0, 32(%r15,%rax)
.Lpres_ok_qm:
    # Density of qp
    movsd   8(%rsp), %xmm0
    movsd   (%r11,%rax), %xmm1
    comisd  %xmm0, %xmm1
    jge     .Ldens_ok_qp
    movsd   %xmm0, (%r11,%rax)
.Ldens_ok_qp:
    # Pressure of qp
    movsd   0(%rsp), %xmm0
    movsd   32(%r11,%rax), %xmm1
    comisd  %xmm0, %xmm1
    jge     .Lpres_ok_qp
    movsd   %xmm0, 32(%r11,%rax)
.Lpres_ok_qp:

    addq    $1, %rbx
    cmpq    %r12, %rbx
    jne     .Lcell

.Lret:
    addq    $512, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
