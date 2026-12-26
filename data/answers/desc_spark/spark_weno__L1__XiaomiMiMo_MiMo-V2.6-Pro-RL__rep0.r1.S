        .file   "spark_weno.S"                  # WENO5 JS reconstruction of primitives
        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .macro  weno_pass
        vmovupd   -112(%rax), %ymm0           # s0
        vmovupd    -56(%rax), %ymm1           # s1
        vmovupd      0(%rax), %ymm2           # s2
        vmovupd     56(%rax), %ymm3           # s3
        vmovupd    112(%rax), %ymm4           # s4
        vmulpd   .LC_two(%rip), %ymm1, %ymm6       # 2*s1
        vsubpd   %ymm6, %ymm0, %ymm6               # s0 - 2*s1
        vaddpd   %ymm2, %ymm6, %ymm6               # u1
        vmulpd   .LC_four(%rip), %ymm1, %ymm7      # 4*s1
        vsubpd   %ymm7, %ymm0, %ymm7               # s0 - 4*s1
        vmulpd   .LC_three(%rip), %ymm2, %ymm8     # 3*s2
        vaddpd   %ymm8, %ymm7, %ymm7               # v1
        vmulpd   %ymm6, %ymm6, %ymm6               # u1^2
        vmulpd   %ymm7, %ymm7, %ymm7               # v1^2
        vmulpd   .LC_1312(%rip), %ymm6, %ymm6
        vmulpd   .LC_quarter(%rip), %ymm7, %ymm7
        vaddpd   %ymm7, %ymm6, %ymm6               # b1
        vmulpd   .LC_two(%rip), %ymm2, %ymm7       # 2*s2
        vsubpd   %ymm7, %ymm1, %ymm7               # s1 - 2*s2
        vaddpd   %ymm3, %ymm7, %ymm7               # u2
        vsubpd   %ymm3, %ymm1, %ymm8               # s1 - s3
        vmulpd   %ymm7, %ymm7, %ymm7               # u2^2
        vmulpd   %ymm8, %ymm8, %ymm8               # v2^2
        vmulpd   .LC_1312(%rip), %ymm7, %ymm7
        vmulpd   .LC_quarter(%rip), %ymm8, %ymm8
        vaddpd   %ymm8, %ymm7, %ymm7               # b2
        vmulpd   .LC_two(%rip), %ymm3, %ymm8       # 2*s3
        vsubpd   %ymm8, %ymm2, %ymm8               # s2 - 2*s3
        vaddpd   %ymm4, %ymm8, %ymm8               # u3
        vmulpd   .LC_three(%rip), %ymm2, %ymm9     # 3*s2
        vmulpd   .LC_four(%rip), %ymm3, %ymm10     # 4*s3
        vsubpd   %ymm10, %ymm9, %ymm9              # 3*s2 - 4*s3
        vaddpd   %ymm4, %ymm9, %ymm9               # v3
        vmulpd   %ymm8, %ymm8, %ymm8               # u3^2
        vmulpd   %ymm9, %ymm9, %ymm9               # v3^2
        vmulpd   .LC_1312(%rip), %ymm8, %ymm8
        vmulpd   .LC_quarter(%rip), %ymm9, %ymm9
        vaddpd   %ymm9, %ymm8, %ymm8               # b3
        vsubpd   %ymm8, %ymm6, %ymm9               # b1 - b3
        vandpd   .LC_abs(%rip), %ymm9, %ymm9       # tau = |b1 - b3|
        vaddpd   .LC_eps(%rip), %ymm6, %ymm10      # b1 + 1e-36
        vdivpd   %ymm10, %ymm9, %ymm10             # tau/(b1+1e-36)
        vaddpd   .LC_one(%rip), %ymm10, %ymm6      # c1
        vaddpd   .LC_eps(%rip), %ymm7, %ymm10      # b2 + 1e-36
        vdivpd   %ymm10, %ymm9, %ymm10             # tau/(b2+1e-36)
        vaddpd   .LC_one(%rip), %ymm10, %ymm7      # c2
        vaddpd   .LC_eps(%rip), %ymm8, %ymm10      # b3 + 1e-36
        vdivpd   %ymm10, %ymm9, %ymm10             # tau/(b3+1e-36)
        vaddpd   .LC_one(%rip), %ymm10, %ymm8      # c3
        vmulpd   .LC_two(%rip), %ymm0, %ymm9       # 2*s0
        vmulpd   .LC_seven(%rip), %ymm1, %ymm15    # 7*s1
        vsubpd   %ymm15, %ymm9, %ymm9              # 2*s0 - 7*s1
        vmulpd   .LC_eleven(%rip), %ymm2, %ymm15   # 11*s2
        vaddpd   %ymm15, %ymm9, %ymm9              # n1
        vmulpd   .LC_five(%rip), %ymm2, %ymm10     # 5*s2
        vsubpd   %ymm1, %ymm10, %ymm10             # 5*s2 - s1
        vmulpd   .LC_two(%rip), %ymm3, %ymm15      # 2*s3
        vaddpd   %ymm15, %ymm10, %ymm10            # n2
        vmulpd   .LC_two(%rip), %ymm2, %ymm11      # 2*s2
        vmulpd   .LC_five(%rip), %ymm3, %ymm15     # 5*s3
        vaddpd   %ymm15, %ymm11, %ymm11            # 2*s2 + 5*s3
        vsubpd   %ymm4, %ymm11, %ymm11             # n3
        vmulpd   .LC_five(%rip), %ymm1, %ymm12     # 5*s1
        vsubpd   %ymm0, %ymm12, %ymm12             # 5*s1 - s0
        vmulpd   .LC_two(%rip), %ymm2, %ymm15      # 2*s2
        vaddpd   %ymm15, %ymm12, %ymm12            # m1
        vmulpd   .LC_two(%rip), %ymm1, %ymm13      # 2*s1
        vmulpd   .LC_five(%rip), %ymm2, %ymm15     # 5*s2
        vaddpd   %ymm15, %ymm13, %ymm13            # 2*s1 + 5*s2
        vsubpd   %ymm3, %ymm13, %ymm13             # m2
        vmulpd   .LC_eleven(%rip), %ymm2, %ymm14   # 11*s2
        vmulpd   .LC_seven(%rip), %ymm3, %ymm15    # 7*s3
        vsubpd   %ymm15, %ymm14, %ymm14            # 11*s2 - 7*s3
        vmulpd   .LC_two(%rip), %ymm4, %ymm15      # 2*s4
        vaddpd   %ymm15, %ymm14, %ymm14            # m3
        vmulpd   .LC_r0(%rip), %ymm6, %ymm15       # 0.1*c1
        vmulpd   .LC_r1(%rip), %ymm7, %ymm4        # 0.6*c2
        vaddpd   %ymm4, %ymm15, %ymm15
        vmulpd   .LC_r2(%rip), %ymm8, %ymm4        # 0.3*c3
        vaddpd   %ymm4, %ymm15, %ymm15             # sumR
        vmulpd   .LC_l0(%rip), %ymm6, %ymm0        # 0.3*c1
        vmulpd   .LC_l1(%rip), %ymm7, %ymm4        # 0.6*c2
        vaddpd   %ymm4, %ymm0, %ymm0
        vmulpd   .LC_l2(%rip), %ymm8, %ymm4        # 0.1*c3
        vaddpd   %ymm4, %ymm0, %ymm0               # sumL
        vxorpd   %ymm1, %ymm1, %ymm1               # accR = 0
        vxorpd   %ymm3, %ymm3, %ymm3               # accL = 0
        vmulpd   .LC_r0(%rip), %ymm6, %ymm4
        vdivpd   %ymm15, %ymm4, %ymm4
        vmulpd   %ymm9, %ymm4, %ymm4
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm1, %ymm1
        vmulpd   .LC_l0(%rip), %ymm6, %ymm4
        vdivpd   %ymm0, %ymm4, %ymm4
        vmulpd   %ymm12, %ymm4, %ymm4
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm3, %ymm3
        vmulpd   .LC_r1(%rip), %ymm7, %ymm4
        vdivpd   %ymm15, %ymm4, %ymm4
        vmulpd   %ymm10, %ymm4, %ymm4
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm1, %ymm1
        vmulpd   .LC_l1(%rip), %ymm7, %ymm4
        vdivpd   %ymm0, %ymm4, %ymm4
        vmulpd   %ymm13, %ymm4, %ymm4
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm3, %ymm3
        vmulpd   .LC_r2(%rip), %ymm8, %ymm4
        vdivpd   %ymm15, %ymm4, %ymm4
        vmulpd   %ymm11, %ymm4, %ymm4
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm1, %ymm1
        vmulpd   .LC_l2(%rip), %ymm8, %ymm4
        vdivpd   %ymm0, %ymm4, %ymm4
        vmulpd   %ymm14, %ymm4, %ymm4
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm3, %ymm3
        vmulpd   %ymm5, %ymm1, %ymm1               # f*r
        vsubpd   %ymm5, .LC_one(%rip), %ymm4       # 1 - f
        vmulpd   %ymm2, %ymm4, %ymm4               # (1-f)*s2
        vaddpd   %ymm4, %ymm1, %ymm1               # r
        vmulpd   %ymm5, %ymm3, %ymm3               # f*l
        vsubpd   %ymm5, .LC_one(%rip), %ymm4       # 1 - f
        vmulpd   %ymm2, %ymm4, %ymm4               # (1-f)*s2
        vaddpd   %ymm4, %ymm3, %ymm3               # l
        vsubpd   %ymm2, %ymm1, %ymm4               # r - s2
        vsubpd   %ymm3, %ymm2, %ymm6               # s2 - l
        vmulpd   %ymm6, %ymm4, %ymm4
        vcmppd   $2, .LC_zero(%rip), %ymm4, %ymm6  # mask = (prod <= 0)
        vblendvpd %ymm6, %ymm2, %ymm1, %ymm1       # r = s2 if mask
        vblendvpd %ymm6, %ymm2, %ymm3, %ymm3       # l = s2 if mask
        .endm
spark_weno:
        subq     $16, %rsp
        vmovsd   %xmm0, (%rsp)                   # smalldens
        vmovsd   %xmm1, 8(%rsp)                  # smallpres
        movq     %rdi, %r10                      # loop counter = n
        addq     $112, %rsi                      # q base of cell 0 of q
        testq    %r10, %r10
        jle      .Ldone
.Lloop:
        vbroadcastsd (%rdx), %ymm5              # f = flat[i]
        movq     %rsi, %rax                      # pass 1: variables 0..3
        weno_pass
        vmovupd  %ymm3, (%rcx)                   # qm vars 0..3
        vmovupd  %ymm1, (%r8)                    # qp vars 0..3
        leaq     24(%rsi), %rax                  # pass 2: variables 3..6
        weno_pass
        vmovupd  %ymm3, 24(%rcx)                 # qm vars 3..6
        vmovupd  %ymm1, 24(%r8)                  # qp vars 3..6
        vmovsd   (%rcx), %xmm2                   # qm density
        vmaxsd   (%rsp), %xmm2, %xmm2
        vmovsd   %xmm2, (%rcx)
        vmovsd   (%r8), %xmm2                    # qp density
        vmaxsd   (%rsp), %xmm2, %xmm2
        vmovsd   %xmm2, (%r8)
        vmovsd   32(%rcx), %xmm2                 # qm pressure
        vmaxsd   8(%rsp), %xmm2, %xmm2
        vmovsd   %xmm2, 32(%rcx)
        vmovsd   32(%r8), %xmm2                  # qp pressure
        vmaxsd   8(%rsp), %xmm2, %xmm2
        vmovsd   %xmm2, 32(%r8)
        addq     $56, %rsi
        addq     $8, %rdx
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
.LC_zero:        .double 0.0, 0.0, 0.0, 0.0
        .align 32
.LC_one:         .double 1.0, 1.0, 1.0, 1.0
        .align 32
.LC_two:         .double 2.0, 2.0, 2.0, 2.0
        .align 32
.LC_three:       .double 3.0, 3.0, 3.0, 3.0
        .align 32
.LC_four:        .double 4.0, 4.0, 4.0, 4.0
        .align 32
.LC_five:        .double 5.0, 5.0, 5.0, 5.0
        .align 32
.LC_six:         .double 6.0, 6.0, 6.0, 6.0
        .align 32
.LC_seven:       .double 7.0, 7.0, 7.0, 7.0
        .align 32
.LC_eleven:      .double 11.0, 11.0, 11.0, 11.0
        .align 32
.LC_1312:        .quad   0x3ff1555555555555, 0x3ff1555555555555, 0x3ff1555555555555, 0x3ff1555555555555
        .align 32
.LC_quarter:     .double 0.25, 0.25, 0.25, 0.25
        .align 32
.LC_eps:         .double 1e-36, 1e-36, 1e-36, 1e-36
        .align 32
.LC_abs:         .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 32
.LC_r0:          .double 0.1, 0.1, 0.1, 0.1
        .align 32
.LC_r1:          .double 0.6, 0.6, 0.6, 0.6
        .align 32
.LC_r2:          .double 0.3, 0.3, 0.3, 0.3
        .align 32
.LC_l0:          .double 0.3, 0.3, 0.3, 0.3
        .align 32
.LC_l1:          .double 0.6, 0.6, 0.6, 0.6
        .align 32
.LC_l2:          .double 0.1, 0.1, 0.1, 0.1
        .section .note.GNU-stack,"",@progbits
