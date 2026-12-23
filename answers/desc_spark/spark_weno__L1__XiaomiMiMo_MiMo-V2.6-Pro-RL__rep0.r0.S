# ------------------------------------------------------------------
#  void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp);
#
#  System V arguments:
#      rdi = n,  rsi = q,  rdx = flat
#      xmm0 = smalldens,  xmm1 = smallpres
#      rcx = qm,  r8 = qp
#
#  Each cell holds 7 doubles (56 bytes), consecutively:
#      0: density, 1: ux, 2: uy, 3: uz, 4: pressure, 5: gamma, 6: eint
#
#  The 7 variables are handled as two overlapping 4-wide vectors:
#      pass 1 : lanes = variables 0..3   (cell byte offset  0)
#      pass 2 : lanes = variables 3..6   (cell byte offset 24)
#  Variable 3 is produced twice; both evaluations use exactly the same
#  lane independent operations on the same inputs, hence they are
#  bit-identical and the overlapping stores agree.
#
#  Register convention inside weno_pass (ymm5 is preserved):
#      ymm0 s0, ymm1 s1, ymm2 s2, ymm3 s3, ymm4 s4
#      ymm5 = f (flatness factor of the cell, preserved)
#      ymm6 c1, ymm7 c2, ymm8 c3
#      ymm9 n1, ymm10 n2, ymm11 n3      (right face numerators)
#      ymm12 m1, ymm13 m2, ymm14 m3     (left face numerators)
#      ymm15 scratch
#      ymm1 (output) = r  -> belongs to the right face (qp)
#      ymm3 (output) = l  -> belongs to the left  face (qm)
#      %rax = base pointer of the s2 cell for the current pass
# ------------------------------------------------------------------

                .macro  weno_pass
        # ---------------- load s0..s4 ------------------------------
        vmovupd   -112(%rax), %ymm0           # s0
        vmovupd    -56(%rax), %ymm1           # s1
        vmovupd      0(%rax), %ymm2           # s2
        vmovupd     56(%rax), %ymm3           # s3
        vmovupd    112(%rax), %ymm4           # s4

        # ---------------- b1 ---------------------------------------
        vmulpd   .LC_two(%rip), %ymm1, %ymm6          # 2*s1
        vsubpd   %ymm6, %ymm0, %ymm6                  # s0 - 2*s1
        vaddpd   %ymm2, %ymm6, %ymm6                  # u1
        vmulpd   .LC_four(%rip), %ymm1, %ymm7         # 4*s1
        vsubpd   %ymm7, %ymm0, %ymm7                  # s0 - 4*s1
        vmulpd   .LC_three(%rip), %ymm2, %ymm8        # 3*s2
        vaddpd   %ymm8, %ymm7, %ymm7                  # v1
        vmulpd   %ymm6, %ymm6, %ymm6                  # u1^2
        vmulpd   %ymm7, %ymm7, %ymm7                  # v1^2
        vmulpd   .LC_1312(%rip), %ymm6, %ymm6
        vmulpd   .LC_quarter(%rip), %ymm7, %ymm7
        vaddpd   %ymm7, %ymm6, %ymm6                  # b1

        # ---------------- b2 ---------------------------------------
        vmulpd   .LC_two(%rip), %ymm2, %ymm7          # 2*s2
        vsubpd   %ymm7, %ymm1, %ymm7                  # s1 - 2*s2
        vaddpd   %ymm3, %ymm7, %ymm7                  # u2
        vsubpd   %ymm3, %ymm1, %ymm8                  # s1 - s3  (v2)
        vmulpd   %ymm7, %ymm7, %ymm7
        vmulpd   %ymm8, %ymm8, %ymm8
        vmulpd   .LC_1312(%rip), %ymm7, %ymm7
        vmulpd   .LC_quarter(%rip), %ymm8, %ymm8
        vaddpd   %ymm8, %ymm7, %ymm7                  # b2

        # ---------------- b3 ---------------------------------------
        vmulpd   .LC_two(%rip), %ymm3, %ymm8          # 2*s3
        vsubpd   %ymm8, %ymm2, %ymm8                  # s2 - 2*s3
        vaddpd   %ymm4, %ymm8, %ymm8                  # u3
        vmulpd   .LC_three(%rip), %ymm2, %ymm9        # 3*s2
        vmulpd   .LC_four(%rip), %ymm3, %ymm10        # 4*s3
        vsubpd   %ymm10, %ymm9, %ymm9                 # 3*s2 - 4*s3
        vaddpd   %ymm4, %ymm9, %ymm9                  # v3
        vmulpd   %ymm8, %ymm8, %ymm8
        vmulpd   %ymm9, %ymm9, %ymm9
        vmulpd   .LC_1312(%rip), %ymm8, %ymm8
        vmulpd   .LC_quarter(%rip), %ymm9, %ymm9
        vaddpd   %ymm9, %ymm8, %ymm8                  # b3

        # ---------------- tau and c1..c3 ---------------------------
        vsubpd   %ymm8, %ymm6, %ymm9                  # b1 - b3
        vandpd   .LC_abs(%rip), %ymm9, %ymm9           # tau = |b1-b3|
        vaddpd   .LC_eps(%rip), %ymm6, %ymm10          # b1 + 1e-36
        vdivpd   %ymm10, %ymm9, %ymm10                 # tau/(b1+eps)
        vaddpd   .LC_one(%rip), %ymm10, %ymm6          # c1
        vaddpd   .LC_eps(%rip), %ymm7, %ymm10          # b2 + 1e-36
        vdivpd   %ymm10, %ymm9, %ymm10                 # tau/(b2+eps)
        vaddpd   .LC_one(%rip), %ymm10, %ymm7          # c2
        vaddpd   .LC_eps(%rip), %ymm8, %ymm10          # b3 + 1e-36
        vdivpd   %ymm10, %ymm9, %ymm10                 # tau/(b3+eps)
        vaddpd   .LC_one(%rip), %ymm10, %ymm8          # c3

        # ---------------- right face numerators --------------------
        vmulpd   .LC_two(%rip), %ymm0, %ymm9           # 2*s0
        vmulpd   .LC_seven(%rip), %ymm1, %ymm15        # 7*s1
        vsubpd   %ymm15, %ymm9, %ymm9                  # 2*s0 - 7*s1
        vmulpd   .LC_eleven(%rip), %ymm2, %ymm15       # 11*s2
        vaddpd   %ymm15, %ymm9, %ymm9                  # n1

        vmulpd   .LC_five(%rip), %ymm2, %ymm10         # 5*s2
        vsubpd   %ymm1, %ymm10, %ymm10                 # 5*s2 - s1
        vmulpd   .LC_two(%rip), %ymm3, %ymm15          # 2*s3
        vaddpd   %ymm15, %ymm10, %ymm10                # n2

        vmulpd   .LC_two(%rip), %ymm2, %ymm11          # 2*s2
        vmulpd   .LC_five(%rip), %ymm3, %ymm15         # 5*s3
        vaddpd   %ymm15, %ymm11, %ymm11                # 2*s2 + 5*s3
        vsubpd   %ymm4, %ymm11, %ymm11                 # n3

        # ---------------- left face numerators ---------------------
        vmulpd   .LC_five(%rip), %ymm1, %ymm12         # 5*s1
        vsubpd   %ymm0, %ymm12, %ymm12                 # 5*s1 - s0
        vmulpd   .LC_two(%rip), %ymm2, %ymm15          # 2*s2
        vaddpd   %ymm15, %ymm12, %ymm12                # m1

        vmulpd   .LC_two(%rip), %ymm1, %ymm13          # 2*s1
        vmulpd   .LC_five(%rip), %ymm2, %ymm15         # 5*s2
        vaddpd   %ymm15, %ymm13, %ymm13                # 2*s1 + 5*s2
        vsubpd   %ymm3, %ymm13, %ymm13                 # m2

        vmulpd   .LC_eleven(%rip), %ymm2, %ymm14       # 11*s2
        vmulpd   .LC_seven(%rip), %ymm3, %ymm15        # 7*s3
        vsubpd   %ymm15, %ymm14, %ymm14                # 11*s2 - 7*s3
        vmulpd   .LC_two(%rip), %ymm4, %ymm15          # 2*s4
        vaddpd   %ymm15, %ymm14, %ymm14                # m3

        # ---------------- sum of the alpha's -----------------------
        vmulpd   .LC_r0(%rip), %ymm6, %ymm15           # 0.1*c1
        vmulpd   .LC_r1(%rip), %ymm7, %ymm4            # 0.6*c2
        vaddpd   %ymm4, %ymm15, %ymm15
        vmulpd   .LC_r2(%rip), %ymm8, %ymm4            # 0.3*c3
        vaddpd   %ymm4, %ymm15, %ymm15                 # sumR
        vmulpd   .LC_l0(%rip), %ymm6, %ymm0            # 0.3*c1
        vmulpd   .LC_l1(%rip), %ymm7, %ymm4            # 0.6*c2
        vaddpd   %ymm4, %ymm0, %ymm0
        vmulpd   .LC_l2(%rip), %ymm8, %ymm4            # 0.1*c3
        vaddpd   %ymm4, %ymm0, %ymm0                   # sumL

        vxorpd   %ymm1, %ymm1, %ymm1                   # accR = 0
        vxorpd   %ymm3, %ymm3, %ymm3                   # accL = 0

        # ---------------- k = 1 ------------------------------------
        vmulpd   .LC_r0(%rip), %ymm6, %ymm4            # aR1
        vdivpd   %ymm15, %ymm4, %ymm4                  # wR1 = aR1/sumR
        vmulpd   %ymm9, %ymm4, %ymm4                   # wR1*n1
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm1, %ymm1                   # accR += term
        vmulpd   .LC_l0(%rip), %ymm6, %ymm4            # aL1
        vdivpd   %ymm0, %ymm4, %ymm4                   # wL1 = aL1/sumL
        vmulpd   %ymm12, %ymm4, %ymm4                  # wL1*m1
        vdivpd   .LC_six(%rip), %ymm4, %ymm4
        vaddpd   %ymm4, %ymm3, %ymm3                   # accL += term

        # ---------------- k = 2 ------------------------------------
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

        # ---------------- k = 3 ------------------------------------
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

        # ---------------- flatness and limiter ---------------------
        # r = f*r + (1-f)*s2
        vmulpd   %ymm5, %ymm1, %ymm1                   # f*r
        vsubpd   %ymm5, .LC_one(%rip), %ymm4           # 1 - f
        vmulpd   %ymm2, %ymm4, %ymm4                   # (1-f)*s2
        vaddpd   %ymm4, %ymm1, %ymm1                   # r

        # l = f*l + (1-f)*s2
        vmulpd   %ymm5, %ymm3, %ymm3                   # f*l
        vsubpd   %ymm5, .LC_one(%rip), %ymm4           # 1 - f
        vmulpd   %ymm2, %ymm4, %ymm4                   # (1-f)*s2
        vaddpd   %ymm4, %ymm3, %ymm3                   # l

        # if ((r - s2)*(s2 - l) <= 0)  r = l = s2
        vsubpd   %ymm2, %ymm1, %ymm4                   # r - s2
        vsubpd   %ymm3, %ymm2, %ymm6                   # s2 - l
        vmulpd   %ymm6, %ymm4, %ymm4                   # product
        vcmppd   $2, .LC_zero(%rip), %ymm4, %ymm6      # mask = (product <= 0)
        vblendvpd %ymm6, %ymm2, %ymm1, %ymm1           # r
        vblendvpd %ymm6, %ymm2, %ymm3, %ymm3           # l
                .endm


                .text
                .globl  spark_weno
                .type   spark_weno, @function
spark_weno:
        subq     $16, %rsp
        movsd    %xmm0, (%rsp)              # smalldens
        movsd    %xmm1, 8(%rsp)             # smallpres
        movq     %rdi, %r10                 # counter = n
        addq     $112, %rsi                 # rsi -> s2 of cell 0  (q + 56*2)
        testq    %r10, %r10
        jle      .Ldone

.Lloop:
        vbroadcastsd (%rdx), %ymm5          # f = flat[i]

        # ---- variables 0 .. 3 ---------------------------------------
        movq     %rsi, %rax
        weno_pass
        vmovupd  %ymm3, (%rcx)              # qm : left face
        vmovupd  %ymm1, (%r8)               # qp : right face

        # ---- variables 3 .. 6 ---------------------------------------
        leaq     24(%rsi), %rax
        weno_pass
        vmovupd  %ymm3, 24(%rcx)            # qm : left face
        vmovupd  %ymm1, 24(%r8)             # qp : right face

        # ---- density / pressure floors -------------------------------
        movsd    (%rcx), %xmm2              # qm density
        maxsd    (%rsp), %xmm2
        movsd    %xmm2, (%rcx)
        movsd    (%r8), %xmm2               # qp density
        maxsd    (%rsp), %xmm2
        movsd    %xmm2, (%r8)
        movsd    32(%rcx), %xmm2            # qm pressure
        maxsd    8(%rsp), %xmm2
        movsd    %xmm2, 32(%rcx)
        movsd    32(%r8), %xmm2             # qp pressure
        maxsd    8(%rsp), %xmm2
        movsd    %xmm2, 32(%r8)

        addq     $56, %rsi                  # next cell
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
.LC_1312:        .double 1.0833333333333333, 1.0833333333333333, \
                         1.0833333333333333, 1.0833333333333333
        .align 32
.LC_quarter:     .double 0.25, 0.25, 0.25, 0.25
        .align 32
.LC_eps:         .double 1e-36, 1e-36, 1e-36, 1e-36
        .align 32
.LC_abs:         .quad  0x7fffffffffffffff, 0x7fffffffffffffff, \
                        0x7fffffffffffffff, 0x7fffffffffffffff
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
