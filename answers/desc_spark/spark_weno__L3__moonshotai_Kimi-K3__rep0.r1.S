/* spark_weno: fifth-order WENO-Z reconstruction for all 7 primitive vars.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * System V ABI:
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 * cell i, var v lives at q[7*(i+2)+v]  (byte offset 56*(i+2)+8*v).
 */
        .text

/* ---------------------------------------------------------------------
 * WENO_BODY
 *   in : xmm2=s0 xmm3=s1 xmm4=s2 xmm5=s3 xmm6=s4, (rdx) = flat[i]
 *   out: xmm14 = right-face value, xmm15 = left-face value
 *   clobbers xmm7..xmm13
 * ------------------------------------------------------------------- */
        .macro WENO_BODY
        /* beta1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
        vmovsd %xmm3, %xmm7
        vaddsd %xmm3, %xmm7, %xmm7            # 2*s1
        vmovsd %xmm2, %xmm8
        vsubsd %xmm7, %xmm8, %xmm8            # s0 - 2*s1
        vaddsd %xmm4, %xmm8, %xmm8            # s0 - 2*s1 + s2
        vmulsd %xmm8, %xmm8, %xmm8
        vmulsd .LC_13_12(%rip), %xmm8, %xmm8

        vmovsd %xmm3, %xmm7
        vmulsd .LC_four(%rip), %xmm7, %xmm7   # 4*s1
        vmovsd %xmm2, %xmm9
        vsubsd %xmm7, %xmm9, %xmm9            # s0 - 4*s1
        vmovsd %xmm4, %xmm7
        vmulsd .LC_three(%rip), %xmm7, %xmm7  # 3*s2
        vaddsd %xmm7, %xmm9, %xmm9            # s0 - 4*s1 + 3*s2
        vmulsd %xmm9, %xmm9, %xmm9
        vmulsd .LC_quarter(%rip), %xmm9, %xmm9
        vaddsd %xmm9, %xmm8, %xmm8            # xmm8 = beta1

        /* beta2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
        vmovsd %xmm4, %xmm7
        vaddsd %xmm4, %xmm7, %xmm7            # 2*s2
        vmovsd %xmm3, %xmm9
        vsubsd %xmm7, %xmm9, %xmm9            # s1 - 2*s2
        vaddsd %xmm5, %xmm9, %xmm9            # s1 - 2*s2 + s3
        vmulsd %xmm9, %xmm9, %xmm9
        vmulsd .LC_13_12(%rip), %xmm9, %xmm9

        vmovsd %xmm3, %xmm7
        vsubsd %xmm5, %xmm7, %xmm7            # s1 - s3
        vmulsd %xmm7, %xmm7, %xmm7
        vmulsd .LC_quarter(%rip), %xmm7, %xmm7
        vaddsd %xmm7, %xmm9, %xmm9            # xmm9 = beta2

        /* beta3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
        vmovsd %xmm5, %xmm7
        vaddsd %xmm5, %xmm7, %xmm7            # 2*s3
        vmovsd %xmm4, %xmm10
        vsubsd %xmm7, %xmm10, %xmm10          # s2 - 2*s3
        vaddsd %xmm6, %xmm10, %xmm10          # s2 - 2*s3 + s4
        vmulsd %xmm10, %xmm10, %xmm10
        vmulsd .LC_13_12(%rip), %xmm10, %xmm10

        vmovsd %xmm4, %xmm7
        vmulsd .LC_three(%rip), %xmm7, %xmm7  # 3*s2
        vmovsd %xmm5, %xmm11
        vmulsd .LC_four(%rip), %xmm11, %xmm11 # 4*s3
        vsubsd %xmm11, %xmm7, %xmm7           # 3*s2 - 4*s3
        vaddsd %xmm6, %xmm7, %xmm7            # 3*s2 - 4*s3 + s4
        vmulsd %xmm7, %xmm7, %xmm7
        vmulsd .LC_quarter(%rip), %xmm7, %xmm7
        vaddsd %xmm7, %xmm10, %xmm10          # xmm10 = beta3

        /* tau = |beta1 - beta3| */
        vmovsd %xmm8, %xmm7
        vsubsd %xmm10, %xmm7, %xmm7
        vandpd .LC_abs_mask(%rip), %xmm7, %xmm7   # xmm7 = tau

        /* denominators beta_k + 1.0e-36 */
        vaddsd .LC_epsilon(%rip), %xmm8, %xmm8
        vaddsd .LC_epsilon(%rip), %xmm9, %xmm9
        vaddsd .LC_epsilon(%rip), %xmm10, %xmm10

        /* c_k = 1 + tau/(beta_k + eps) */
        vmovsd %xmm7, %xmm11
        vdivsd %xmm8, %xmm11, %xmm11
        vaddsd .LC_one(%rip), %xmm11, %xmm11  # c1
        vmovsd %xmm7, %xmm12
        vdivsd %xmm9, %xmm12, %xmm12
        vaddsd .LC_one(%rip), %xmm12, %xmm12  # c2
        vmovsd %xmm7, %xmm13
        vdivsd %xmm10, %xmm13, %xmm13
        vaddsd .LC_one(%rip), %xmm13, %xmm13  # c3

        /* denomR = 0.1*c1 + 0.6*c2 + 0.3*c3 */
        vmulsd .LC_w01(%rip), %xmm11, %xmm7
        vmulsd .LC_w06(%rip), %xmm12, %xmm8
        vaddsd %xmm8, %xmm7, %xmm7
        vmulsd .LC_w03(%rip), %xmm13, %xmm8
        vaddsd %xmm8, %xmm7, %xmm7            # xmm7 = denomR

        /* denomL = 0.3*c1 + 0.6*c2 + 0.1*c3 */
        vmulsd .LC_w03(%rip), %xmm11, %xmm8
        vmulsd .LC_w06(%rip), %xmm12, %xmm9
        vaddsd %xmm9, %xmm8, %xmm8
        vmulsd .LC_w01(%rip), %xmm13, %xmm9
        vaddsd %xmm9, %xmm8, %xmm8            # xmm8 = denomL

        /* right candidate 1: (2*s0 - 7*s1 + 11*s2)/6, weight 0.1*c1 */
        vmovsd %xmm2, %xmm9
        vaddsd %xmm2, %xmm9, %xmm9            # 2*s0
        vmulsd .LC_seven(%rip), %xmm3, %xmm10 # 7*s1
        vsubsd %xmm10, %xmm9, %xmm9
        vmulsd .LC_eleven(%rip), %xmm4, %xmm10 # 11*s2
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmulsd .LC_w01(%rip), %xmm11, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm9, %xmm14                  # numR

        /* right candidate 2: (-s1 + 5*s2 + 2*s3)/6, weight 0.6*c2 */
        vmovsd %xmm3, %xmm9
        vxorpd .LC_sign_mask(%rip), %xmm9, %xmm9  # -s1
        vmulsd .LC_five(%rip), %xmm4, %xmm10  # 5*s2
        vaddsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm5, %xmm10
        vaddsd %xmm5, %xmm10, %xmm10          # 2*s3
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmulsd .LC_w06(%rip), %xmm12, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm14, %xmm14

        /* right candidate 3: (2*s2 + 5*s3 - s4)/6, weight 0.3*c3 */
        vmovsd %xmm4, %xmm9
        vaddsd %xmm4, %xmm9, %xmm9            # 2*s2
        vmulsd .LC_five(%rip), %xmm5, %xmm10  # 5*s3
        vaddsd %xmm10, %xmm9, %xmm9
        vsubsd %xmm6, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmulsd .LC_w03(%rip), %xmm13, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm14, %xmm14

        /* left candidate 1: (-s0 + 5*s1 + 2*s2)/6, weight 0.3*c1 */
        vmovsd %xmm2, %xmm9
        vxorpd .LC_sign_mask(%rip), %xmm9, %xmm9  # -s0
        vmulsd .LC_five(%rip), %xmm3, %xmm10  # 5*s1
        vaddsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm4, %xmm10
        vaddsd %xmm4, %xmm10, %xmm10          # 2*s2
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmulsd .LC_w03(%rip), %xmm11, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm9, %xmm15                  # numL

        /* left candidate 2: (2*s1 + 5*s2 - s3)/6, weight 0.6*c2 */
        vmovsd %xmm3, %xmm9
        vaddsd %xmm3, %xmm9, %xmm9            # 2*s1
        vmulsd .LC_five(%rip), %xmm4, %xmm10  # 5*s2
        vaddsd %xmm10, %xmm9, %xmm9
        vsubsd %xmm5, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmulsd .LC_w06(%rip), %xmm12, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm15, %xmm15

        /* left candidate 3: (11*s2 - 7*s3 + 2*s4)/6, weight 0.1*c3 */
        vmulsd .LC_eleven(%rip), %xmm4, %xmm9 # 11*s2
        vmulsd .LC_seven(%rip), %xmm5, %xmm10 # 7*s3
        vsubsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm6, %xmm10
        vaddsd %xmm6, %xmm10, %xmm10          # 2*s4
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmulsd .LC_w01(%rip), %xmm13, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm15, %xmm15

        /* normalize weighted sums */
        vdivsd %xmm7, %xmm14, %xmm14          # right
        vdivsd %xmm8, %xmm15, %xmm15          # left

        /* face = flat*face + (1-flat)*s2 */
        vmovsd (%rdx), %xmm9                  # f
        vmovsd .LC_one(%rip), %xmm10
        vsubsd %xmm9, %xmm10, %xmm10          # 1 - f
        vmulsd %xmm9, %xmm14, %xmm14
        vmulsd %xmm9, %xmm15, %xmm15
        vmulsd %xmm4, %xmm10, %xmm11
        vaddsd %xmm11, %xmm14, %xmm14
        vmulsd %xmm4, %xmm10, %xmm11
        vaddsd %xmm11, %xmm15, %xmm15

        /* if (right-s2)*(s2-left) <= 0: both faces = s2 */
        vmovsd %xmm14, %xmm9
        vsubsd %xmm4, %xmm9, %xmm9            # right - s2
        vmovsd %xmm4, %xmm10
        vsubsd %xmm15, %xmm10, %xmm10         # s2 - left
        vmulsd %xmm10, %xmm9, %xmm9
        vxorpd %xmm11, %xmm11, %xmm11
        vucomisd %xmm11, %xmm9                # product ? 0
        jp 1f                                 # NaN: keep
        ja 1f                                 # product > 0: keep
        vmovsd %xmm4, %xmm14
        vmovsd %xmm4, %xmm15
1:
        .endm

        .p2align 4
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq %rdi, %rdi
        jle .Ldone
        xorl %r9d, %r9d                 # i = 0
        .p2align 4
.Lcell_loop:
        xorl %r10d, %r10d               # variable index v = 0
        .p2align 4
.Lvar_loop:
        vmovsd   (%rsi,%r10,8), %xmm2   # s0 = cell i-2, var v
        vmovsd  56(%rsi,%r10,8), %xmm3  # s1 = cell i-1
        vmovsd 112(%rsi,%r10,8), %xmm4  # s2 = cell i
        vmovsd 168(%rsi,%r10,8), %xmm5  # s3 = cell i+1
        vmovsd 224(%rsi,%r10,8), %xmm6  # s4 = cell i+2
        WENO_BODY
        testq %r10, %r10                # density (v == 0)?
        jne .Lno_dens_clamp
        vmaxsd %xmm0, %xmm14, %xmm14    # at least smalldens
        vmaxsd %xmm0, %xmm15, %xmm15
.Lno_dens_clamp:
        cmpq $4, %r10                   # pressure (v == 4)?
        jne .Lno_pres_clamp
        vmaxsd %xmm1, %xmm14, %xmm14    # at least smallpres
        vmaxsd %xmm1, %xmm15, %xmm15
.Lno_pres_clamp:
        vmovsd %xmm15, (%rcx,%r10,8)    # qm[7*i+v] = left face
        vmovsd %xmm14, (%r8,%r10,8)     # qp[7*i+v] = right face
        addq $1, %r10
        cmpq $7, %r10
        jb .Lvar_loop
        addq $56, %rsi                  # next cell: 7 doubles
        addq $8,  %rdx                  # flat[i+1]
        addq $56, %rcx
        addq $56, %r8
        addq $1, %r9
        cmpq %rdi, %r9
        jb .Lcell_loop
.Ldone:
        ret
        .size spark_weno, .-spark_weno

        .section .rodata
        .p2align 4
.LC_abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_sign_mask:  .quad 0x8000000000000000, 0x8000000000000000
.LC_13_12:      .double 1.0833333333333333
.LC_quarter:    .double 0.25
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_six:        .double 6.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_one:        .double 1.0
.LC_w01:        .double 0.1
.LC_w03:        .double 0.3
.LC_w06:        .double 0.6
.LC_epsilon:    .double 1.0e-36
