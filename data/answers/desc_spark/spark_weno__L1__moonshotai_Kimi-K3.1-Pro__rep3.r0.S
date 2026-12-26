    .section .rodata
    .p2align 5
.Lc_two:
    .double 2.0, 2.0, 2.0, 2.0
.Lc_three:
    .double 3.0, 3.0, 3.0, 3.0
.Lc_four:
    .double 4.0, 4.0, 4.0, 4.0
.Lc_five:
    .double 5.0, 5.0, 5.0, 5.0
.Lc_seven:
    .double 7.0, 7.0, 7.0, 7.0
.Lc_eleven:
    .double 11.0, 11.0, 11.0, 11.0
.Lc_thirteen_twelfths:
    .double 1.083333333333333333333333333333,
            1.083333333333333333333333333333,
            1.083333333333333333333333333333,
            1.083333333333333333333333333333
.Lc_quarter:
    .double 0.25, 0.25, 0.25, 0.25
.Lc_eps:
    .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
.Lc_one:
    .double 1.0, 1.0, 1.0, 1.0
.Lc_sixth:
    .double 0.166666666666666666666666666667,
            0.166666666666666666666666666667,
            0.166666666666666666666666666667,
            0.166666666666666666666666666667
.Lc_d01:
    .double 0.1, 0.1, 0.1, 0.1
.Lc_d03:
    .double 0.3, 0.3, 0.3, 0.3
.Lc_d06:
    .double 0.6, 0.6, 0.6, 0.6
.Lc_abs:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    # rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
    # xmm0 = smalldens, xmm1 = smallpres
    subq    $16, %rsp
    vmovsd  %xmm0, 0(%rsp)
    vmovsd  %xmm1, 8(%rsp)

    .p2align 4
.Lcell_loop:
    vbroadcastsd (%rdx), %ymm15       # f, broadcast to four lanes
    xorl    %eax, %eax                # variable offset: first 0, then 24

    # Process variables 0..3, then variables 3..6.  Variable 3 is
    # deliberately computed twice so that every load and store is a full,
    # in-bounds four-double vector.
    .p2align 4
.Lvariable_group:
    vmovupd   0(%rsi,%rax), %ymm4     # s0
    vmovupd  56(%rsi,%rax), %ymm5     # s1
    vmovupd 112(%rsi,%rax), %ymm6     # s2
    vmovupd 168(%rsi,%rax), %ymm7     # s3
    vmovupd 224(%rsi,%rax), %ymm8     # s4

    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    vmulpd  .Lc_two(%rip), %ymm5, %ymm3
    vmovapd %ymm4, %ymm0
    vsubpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm0, %ymm0

    vmulpd  .Lc_four(%rip), %ymm5, %ymm3
    vmulpd  .Lc_three(%rip), %ymm6, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9
    vsubpd  %ymm3, %ymm9, %ymm3

    vmulpd  %ymm0, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  .Lc_thirteen_twelfths(%rip), %ymm0, %ymm0
    vmulpd  .Lc_quarter(%rip), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0       # b1

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    vmulpd  .Lc_two(%rip), %ymm6, %ymm3
    vmovapd %ymm5, %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm1, %ymm1

    vmovapd %ymm5, %ymm3
    vsubpd  %ymm7, %ymm3, %ymm3

    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  .Lc_thirteen_twelfths(%rip), %ymm1, %ymm1
    vmulpd  .Lc_quarter(%rip), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1       # b2

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    vmulpd  .Lc_two(%rip), %ymm7, %ymm3
    vmovapd %ymm6, %ymm2
    vsubpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm2, %ymm2

    vmulpd  .Lc_three(%rip), %ymm6, %ymm9
    vmulpd  .Lc_four(%rip), %ymm7, %ymm3
    vsubpd  %ymm3, %ymm9, %ymm3
    vaddpd  %ymm8, %ymm3, %ymm3

    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vmulpd  .Lc_thirteen_twelfths(%rip), %ymm2, %ymm2
    vmulpd  .Lc_quarter(%rip), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2       # b3

    # tau = abs(b1-b3)
    vsubpd  %ymm2, %ymm0, %ymm3
    vandpd  .Lc_abs(%rip), %ymm3, %ymm3

    # Replace b1,b2,b3 by c1,c2,c3, where ck = 1+tau/(bk+1e-36).
    vaddpd  .Lc_eps(%rip), %ymm0, %ymm9
    vdivpd  %ymm9, %ymm3, %ymm0
    vaddpd  .Lc_one(%rip), %ymm0, %ymm0

    vaddpd  .Lc_eps(%rip), %ymm1, %ymm9
    vdivpd  %ymm9, %ymm3, %ymm1
    vaddpd  .Lc_one(%rip), %ymm1, %ymm1

    vaddpd  .Lc_eps(%rip), %ymm2, %ymm9
    vdivpd  %ymm9, %ymm3, %ymm2
    vaddpd  .Lc_one(%rip), %ymm2, %ymm2

    # Right face: a = (0.1*c1, 0.6*c2, 0.3*c3).
    vmulpd  .Lc_d01(%rip), %ymm0, %ymm9
    vmulpd  .Lc_d06(%rip), %ymm1, %ymm10
    vmulpd  .Lc_d03(%rip), %ymm2, %ymm11
    vaddpd  %ymm10, %ymm9, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12    # sum(a)

    # a1 * (2*s0 - 7*s1 + 11*s2)
    vmulpd  .Lc_two(%rip), %ymm4, %ymm13
    vmulpd  .Lc_seven(%rip), %ymm5, %ymm14
    vsubpd  %ymm14, %ymm13, %ymm13
    vmulpd  .Lc_eleven(%rip), %ymm6, %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13
    vmulpd  %ymm9, %ymm13, %ymm13

    # Plus a2 * (-s1 + 5*s2 + 2*s3)
    vmulpd  .Lc_five(%rip), %ymm6, %ymm14
    vsubpd  %ymm5, %ymm14, %ymm14
    vmulpd  .Lc_two(%rip), %ymm7, %ymm3
    vaddpd  %ymm3, %ymm14, %ymm14
    vmulpd  %ymm10, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13

    # Plus a3 * (2*s2 + 5*s3 - s4)
    vmulpd  .Lc_two(%rip), %ymm6, %ymm14
    vmulpd  .Lc_five(%rip), %ymm7, %ymm3
    vaddpd  %ymm3, %ymm14, %ymm14
    vsubpd  %ymm8, %ymm14, %ymm14
    vmulpd  %ymm11, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13

    vmulpd  .Lc_sixth(%rip), %ymm13, %ymm13
    vdivpd  %ymm12, %ymm13, %ymm13    # r

    # Left face: a = (0.3*c1, 0.6*c2, 0.1*c3).
    vmulpd  .Lc_d03(%rip), %ymm0, %ymm9
    vmulpd  .Lc_d06(%rip), %ymm1, %ymm10
    vmulpd  .Lc_d01(%rip), %ymm2, %ymm11
    vaddpd  %ymm10, %ymm9, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12    # sum(a)

    # a1 * (-s0 + 5*s1 + 2*s2)
    vmulpd  .Lc_five(%rip), %ymm5, %ymm14
    vsubpd  %ymm4, %ymm14, %ymm14
    vmulpd  .Lc_two(%rip), %ymm6, %ymm3
    vaddpd  %ymm3, %ymm14, %ymm14
    vmulpd  %ymm9, %ymm14, %ymm14

    # Plus a2 * (2*s1 + 5*s2 - s3)
    vmulpd  .Lc_two(%rip), %ymm5, %ymm0
    vmulpd  .Lc_five(%rip), %ymm6, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vsubpd  %ymm7, %ymm0, %ymm0
    vmulpd  %ymm10, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm14, %ymm14

    # Plus a3 * (11*s2 - 7*s3 + 2*s4)
    vmulpd  .Lc_eleven(%rip), %ymm6, %ymm0
    vmulpd  .Lc_seven(%rip), %ymm7, %ymm3
    vsubpd  %ymm3, %ymm0, %ymm0
    vmulpd  .Lc_two(%rip), %ymm8, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm14, %ymm14

    vmulpd  .Lc_sixth(%rip), %ymm14, %ymm14
    vdivpd  %ymm12, %ymm14, %ymm14    # l

    # Flattening: r = f*r+(1-f)*s2, l = f*l+(1-f)*s2.
    vmovapd .Lc_one(%rip), %ymm9
    vsubpd  %ymm15, %ymm9, %ymm9      # 1-f

    vmulpd  %ymm15, %ymm13, %ymm13
    vmulpd  %ymm9, %ymm6, %ymm10
    vaddpd  %ymm10, %ymm13, %ymm13

    vmulpd  %ymm15, %ymm14, %ymm14
    vmulpd  %ymm9, %ymm6, %ymm10
    vaddpd  %ymm10, %ymm14, %ymm14

    # Select s2 for both states where (r-s2)*(s2-l) <= 0.
    vsubpd  %ymm6, %ymm13, %ymm9
    vsubpd  %ymm14, %ymm6, %ymm10
    vmulpd  %ymm10, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vcmppd  $2, %ymm10, %ymm9, %ymm9
    vblendvpd %ymm9, %ymm6, %ymm13, %ymm13
    vblendvpd %ymm9, %ymm6, %ymm14, %ymm14

    vmovupd %ymm14, (%rcx,%rax)       # qm = l
    vmovupd %ymm13, (%r8,%rax)        # qp = r

    cmpl    $24, %eax
    je      .Lgroups_done
    movl    $24, %eax
    jmp     .Lvariable_group

.Lgroups_done:
    # Density floors.
    vmovsd  (%rcx), %xmm0
    vmaxsd  0(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)

    vmovsd  (%r8), %xmm0
    vmaxsd  0(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    # Pressure floors (variable 4, byte offset 32).
    vmovsd  32(%rcx), %xmm0
    vmaxsd  8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rcx)

    vmovsd  32(%r8), %xmm0
    vmaxsd  8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r8)

    addq    $56, %rsi
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jnz     .Lcell_loop

    addq    $16, %rsp
    vzeroupper
    ret
    .size spark_weno, .-spark_weno

    .section .note.GNU-stack,"",@progbits
