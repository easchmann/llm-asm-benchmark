        .file   "spark_weno.S"

        # WENO5 (Jiang-Shu) reconstruction of the 7 primitive variables.
        #
        # Registers of weno_pass (entry: %rax = base of cell i):
        #   %ymm0 s0  %ymm1 s1  %ymm2 s2  %ymm3 s3  %ymm4 s4
        #   %ymm5 f   %ymm15 1-f
        #   exit: %ymm1 = r (right face), %ymm3 = l (left face)
        # Each ymm register carries 4 of the 7 variables; two passes per cell
        # cover variables 0..3 and 3..6 (variable 3 is computed twice, harmlessly).

        .text
        .globl  spark_weno
        .type   spark_weno, @function

        .macro  weno_pass
        # ---------- stencil s0..s4 ----------
        vmovupd   -112(%rax), %ymm0              # s0 (cell i-2)
        vmovupd    -56(%rax), %ymm1              # s1 (cell i-1)
        vmovupd      0(%rax), %ymm2              # s2 (cell i)
        vmovupd     56(%rax), %ymm3              # s3 (cell i+1)
        vmovupd    112(%rax), %ymm4              # s4 (cell i+2)

        # ---------- smoothness indicators ----------
        # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
        vmulpd   .LC_two(%rip), %ymm1, %ymm6     # 2*s1
        vsubpd   %ymm6, %ymm0, %ymm6             # s0-2*s1
        vaddpd   %ymm2, %ymm6, %ymm6             # u1
        vmulpd   .LC_four(%rip), %ymm1, %ymm7    # 4*s1
        vsubpd   %ymm7, %ymm0, %ymm7             # s0-4*s1
        vmulpd   .LC_three(%rip), %ymm2, %ymm8   # 3*s2
        vaddpd   %ymm8, %ymm7, %ymm7             # v1
        vmulpd   %ymm6, %ymm6, %ymm6             # u1^2
        vmulpd   %ymm7, %ymm7, %ymm7             # v1^2
        vmulpd   .LC_1312(%rip), %ymm6, %ymm6
        vmulpd   .LC_quarter(%rip), %ymm7, %ymm7
        vaddpd   %ymm7, %ymm6, %ymm6             # b1

        # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
        vmulpd   .LC_two(%rip), %ymm2, %ymm8     # 2*s2
        vsubpd   %ymm8, %ymm1, %ymm8             # s1-2*s2
        vaddpd   %ymm3, %ymm8, %ymm8             # u2
        vsubpd   %ymm3, %ymm1, %ymm7             # s1-s3
        vmulpd   %ymm8, %ymm8, %ymm8             # u2^2
        vmulpd   %ymm7, %ymm7, %ymm7             # v2^2
        vmulpd   .LC_1312(%rip), %ymm8, %ymm8
        vmulpd   .LC_quarter(%rip), %ymm7, %ymm7
        vaddpd   %ymm7, %ymm8, %ymm7             # b2

        # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
        vmulpd   .LC_two(%rip), %ymm3, %ymm8     # 2*s3
        vsubpd   %ymm8, %ymm2, %ymm8             # s2-2*s3
        vaddpd   %ymm4, %ymm8, %ymm8             # u3
        vmulpd   .LC_four(%rip), %ymm3, %ymm9    # 4*s3
        vmulpd   .LC_three(%rip), %ymm2, %ymm10  # 3*s2
        vsubpd   %ymm9, %ymm10, %ymm10           # 3*s2-4*s3
        vaddpd   %ymm4, %ymm10, %ymm10           # v3
        vmulpd   %ymm8, %ymm8, %ymm8             # u3^2
        vmulpd   %ymm10, %ymm10, %ymm10          # v3^2
        vmulpd   .LC_1312(%rip), %ymm8, %ymm8
        vmulpd   .LC_quarter(%rip), %ymm10, %ymm10
        vaddpd   %ymm10, %ymm8, %ymm8            # b3

        # ---------- tau and weights factors c_k = 1 + tau/(bk+1e-36) ----------
        vsubpd   %ymm8, %ymm6, %ymm9             # b1 - b3
        vandpd   .LC_abs(%rip), %ymm9, %ymm9     # tau = |b1-b3|
        vaddpd   .LC_eps(%rip), %ymm6, %ymm6
        vdivpd   %ymm6, %ymm9, %ymm6             # tau/(b1+1e-36)
        vaddpd   .LC_one(%rip), %ymm6, %ymm6     # c1
        vaddpd   .LC_eps(%rip), %ymm7, %ymm7
        vdivpd   %ymm7, %ymm9, %ymm7
        vaddpd   .LC_one(%rip), %ymm7, %ymm7     # c2
        vaddpd   .LC_eps(%rip), %ymm8, %ymm8
        vdivpd   %ymm8, %ymm9, %ymm8
        vaddpd   .LC_one(%rip), %ymm8, %ymm8     # c3

        # ---------- right face numerators ----------
        vmulpd   .LC_two(%rip), %ymm0, %ymm9     # 2*s0
        vmulpd   .LC_seven(%rip), %ymm1, %ymm10  # 7*s1
        vsubpd   %ymm10, %ymm9, %ymm9            # 2*s0-7*s1
        vmulpd   .LC_eleven(%rip), %ymm2, %ymm10 # 11*s2
        vaddpd   %ymm10, %ymm9, %ymm9            # n1
        vmulpd   .LC_five(%rip), %ymm2, %ymm10   # 5*s2
        vsubpd   %ymm1, %ymm10, %ymm10           # -s1+5*s2
        vmulpd   .LC_two(%rip), %ymm3, %ymm11     # 2*s3
        vaddpd   %ymm11, %ymm10, %ymm10          # n2
        vmulpd   .LC_two(%rip), %ymm2, %ymm11     # 2*s2
        vmulpd   .LC_five(%rip), %ymm3, %ymm12    # 5*s3
        vaddpd   %ymm12, %ymm11, %ymm11          # 2*s2+5*s3
        vsubpd   %ymm4, %ymm11, %ymm11           # n3

        # ---------- left face numerators ----------
        vmulpd   .LC_five(%rip), %ymm1, %ymm12   # 5*s1
        vsubpd   %ymm0, %ymm12, %ymm12           # -s0+5*s1
        vmulpd   .LC_two(%rip), %ymm2, %ymm13    # 2*s2
        vaddpd   %ymm13, %ymm12, %ymm12          # m1
        vmulpd   .LC_two(%rip), %ymm1, %ymm13    # 2*s1
        vmulpd   .LC_five(%rip), %ymm2, %ymm14   # 5*s2
        vaddpd   %ymm14, %ymm13, %ymm13          # 2*s1+5*s2
        vsubpd   %ymm3, %ymm13, %ymm13           # m2
        vmulpd   .LC_eleven(%rip), %ymm2, %ymm14 # 11*s2
        vmulpd   .LC_seven(%rip), %ymm3, %ymm3   # 7*s3 (s3 no longer needed)
        vsubpd   %ymm3, %ymm14, %ymm14           # 11*s2-7*s3
        vmulpd   .LC_two(%rip), %ymm4, %ymm4     # 2*s4 (s4 no longer needed)
        vaddpd   %ymm4, %ymm14, %ymm14           # m3

        # ---------- right face: ak = (0.1,0.6,0.3)*ck ----------
        vmulpd   .LC_r0(%rip), %ymm6, %ymm4      # a1
        vmulpd   .LC_r1(%rip), %ymm7, %ymm0      # a2
        vaddpd   %ymm0, %ymm4, %ymm4             # a1+a2
        vmulpd   .LC_r2(%rip), %ymm8, %ymm0      # a3
        vaddpd   %ymm0, %ymm4, %ymm0             # sumR = a1+a2+a3
        vmulpd   .LC_r0(%rip), %ymm6, %ymm4      # a1
        vdivpd   %ymm0, %ymm4, %ymm4             # w1 = a1/sumR
        vmulpd   %ymm9, %ymm4, %ymm1             # w1*n1
        vdivpd   .LC_six(%rip), %ymm1, %ymm1     # /6
        vmulpd   .LC_r1(%rip), %ymm7, %ymm4      # a2
        vdivpd   %ymm0, %ymm4, %ymm4             # w2
        vmulpd   %ymm10, %ymm4, %ymm4            # w2*n2
        vdivpd   .LC_six(%rip), %ymm4, %ymm4     # /6
        vaddpd   %ymm4, %ymm1, %ymm1
        vmulpd   .LC_r2(%rip), %ymm8, %ymm4      # a3
        vdivpd   %ymm0, %ymm4, %ymm4             # w3
        vmulpd   %ymm11, %ymm4, %ymm4            # w3*n3
        vdivpd   .LC_six(%rip), %ymm4, %ymm4     # /6
        vaddpd   %ymm4, %ymm1, %ymm1             # r

        # ---------- left face: ak = (0.3,0.6,0.1)*ck ----------
        vmulpd   .LC_l0(%rip), %ymm6, %ymm4      # a1
        vmulpd   .LC_l1(%rip), %ymm7, %ymm0      # a2
        vaddpd   %ymm0, %ymm4, %ymm4
        vmulpd   .LC_l2(%rip), %ymm8, %ymm0      # a3
        vaddpd   %ymm0, %ymm4, %ymm3             # sumL
        vmulpd   .LC_l0(%rip), %ymm6, %ymm4      # a1
        vdivpd   %ymm3, %ymm4, %ymm4             # w1
        vmulpd   %ymm12, %ymm4, %ymm4            # w1*m1
        vdivpd   .LC_six(%rip), %ymm4, %ymm4     # /6
        vmulpd   .LC_l1(%rip), %ymm7, %ymm0      # a2
        vdivpd   %ymm3, %ymm0, %ymm0             # w2
        vmulpd   %ymm13, %ymm0, %ymm0            # w2*m2
        vdivpd   .LC_six(%rip), %ymm0, %ymm0     # /6
        vaddpd   %ymm0, %ymm4, %ymm4
        vmulpd   .LC_l2(%rip), %ymm8, %ymm0      # a3
        vdivpd   %ymm3, %ymm0, %ymm0             # w3
        vmulpd   %ymm14, %ymm0, %ymm0            # w3*m3
        vdivpd   .LC_six(%rip), %ymm0, %ymm0     # /6
        vaddpd   %ymm0, %ymm4, %ymm3             # l

        # ---------- flattening: v <- f*v + (1-f)*s2 ----------
        vmulpd   %ymm5, %ymm1, %ymm1             # f*r
        vmulpd   %ymm15, %ymm2, %ymm0            # (1-f)*s2
        vaddpd   %ymm0, %ymm1, %ymm1             # r
        vmulpd   %ymm5, %ymm3, %ymm3             # f*l
        vmulpd   %ymm15, %ymm2, %ymm0            # (1-f)*s2
        vaddpd   %ymm0, %ymm3, %ymm3             # l

        # ---------- monotonicity: if (r-s2)*(s2-l) <= 0 then r = l = s2 ----------
        vsubpd   %ymm2, %ymm1, %ymm4             # r - s2
        vsubpd   %ymm3, %ymm2, %ymm6             # s2 - l
        vmulpd   %ymm6, %ymm4, %ymm4             # (r-s2)*(s2-l)
        vxorpd   %ymm0, %ymm0, %ymm0             # 0
        vcmppd   $2, %ymm0, %ymm4, %ymm6         # mask = (product <= 0)
        vblendvpd %ymm6, %ymm2, %ymm1, %ymm1     # r = s2 if mask
        vblendvpd %ymm6, %ymm2, %ymm3, %ymm3     # l = s2 if mask
        .endm

spark_weno:
        subq     $16, %rsp
        vmovsd   %xmm0, (%rsp)                   # smalldens
        vmovsd   %xmm1, 8(%rsp)                  # smallpres
        movq     %rdi, %r10                      # loop counter = n
        testq    %r10, %r10
        jle      .Ldone
        addq     $112, %rsi                      # q base of cell 0 (2 guard cells)
.Lloop:
        vbroadcastsd (%rdx), %ymm5               # f = flat[i]
        vmovupd  .LC_one(%rip), %ymm15            # 1.0
        vsubpd   %ymm5, %ymm15, %ymm15           # 1 - f

        movq     %rsi, %rax
        weno_pass                                # variables 0..3
        vmovupd  %ymm3, (%rcx)                   # qm variables 0..3
        vmovupd  %ymm1, (%r8)                    # qp variables 0..3

        leaq     24(%rsi), %rax
        weno_pass                                # variables 3..6
        vmovupd  %ymm3, 24(%rcx)                 # qm variables 3..6
        vmovupd  %ymm1, 24(%r8)                  # qp variables 3..6

        # density / pressure floors
        vmovsd   (%rsp), %xmm4                   # smalldens
        vmovsd   (%rcx), %xmm2
        vmaxsd   %xmm4, %xmm2, %xmm2
        vmovsd   %xmm2, (%rcx)
        vmovsd   (%r8), %xmm2
        vmaxsd   %xmm4, %xmm2, %xmm2
        vmovsd   %xmm2, (%r8)

        vmovsd   8(%rsp), %xmm3                  # smallpres
        vmovsd   32(%rcx), %xmm2
        vmaxsd   %xmm3, %xmm2, %xmm2
        vmovsd   %xmm2, 32(%rcx)
        vmovsd   32(%r8), %xmm2
        vmaxsd   %xmm3, %xmm2, %xmm2
        vmovsd   %xmm2, 32(%r8)

        addq     $56, %rsi                       # next cell of q (7 doubles)
        addq     $8, %rdx                        # next flat entry
        addq     $56, %rcx
        addq     $56, %r8
        subq     $1, %r10
        jnz      .Lloop

.Ldone:
        addq     $16, %rsp
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align 32
.LC_zero:       .double 0.0, 0.0, 0.0, 0.0
        .align 32
.LC_one:        .double 1.0, 1.0, 1.0, 1.0
        .align 32
.LC_two:        .double 2.0, 2.0, 2.0, 2.0
        .align 32
.LC_three:      .double 3.0, 3.0, 3.0, 3.0
        .align 32
.LC_four:       .double 4.0, 4.0, 4.0, 4.0
        .align 32
.LC_five:       .double 5.0, 5.0, 5.0, 5.0
        .align 32
.LC_six:        .double 6.0, 6.0, 6.0, 6.0
        .align 32
.LC_seven:      .double 7.0, 7.0, 7.0, 7.0
        .align 32
.LC_eleven:     .double 11.0, 11.0, 11.0, 11.0
        .align 32
.LC_1312:       .quad   0x3ff1555555555555, 0x3ff1555555555555, 0x3ff1555555555555, 0x3ff1555555555555
        .align 32
.LC_quarter:    .double 0.25, 0.25, 0.25, 0.25
        .align 32
.LC_eps:        .double 1e-36, 1e-36, 1e-36, 1e-36
        .align 32
.LC_abs:        .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 32
.LC_r0:         .double 0.1, 0.1, 0.1, 0.1
        .align 32
.LC_r1:         .double 0.6, 0.6, 0.6, 0.6
        .align 32
.LC_r2:         .double 0.3, 0.3, 0.3, 0.3
        .align 32
.LC_l0:         .double 0.3, 0.3, 0.3, 0.3
        .align 32
.LC_l1:         .double 0.6, 0.6, 0.6, 0.6
        .align 32
.LC_l2:         .double 0.1, 0.1, 0.1, 0.1

        .section .note.GNU-stack,"",@progbits
