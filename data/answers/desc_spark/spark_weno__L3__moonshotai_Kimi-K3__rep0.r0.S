```asm
        .text
        .p2align 4
        .globl spark_weno
        .type spark_weno, @function

        /* Load s0, s1, s2, s3, s4 into xmm2 through xmm6. */
        .macro LOAD_STENCIL o0, o1, o2, o3, o4
        vmovsd \o0(%rsi), %xmm2
        vmovsd \o1(%rsi), %xmm3
        vmovsd \o2(%rsi), %xmm4
        vmovsd \o3(%rsi), %xmm5
        vmovsd \o4(%rsi), %xmm6
        .endm

        /*
         * Input:
         *   xmm2 = s0, xmm3 = s1, xmm4 = s2, xmm5 = s3, xmm6 = s4
         *   rdx points to flat[i]
         * Output:
         *   xmm14 = reconstructed right-face value
         *   xmm15 = reconstructed left-face value
         */
        .macro WENO_BODY
        /* beta1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
        vmovsd %xmm2, %xmm7
        vmovsd %xmm3, %xmm8
        vaddsd %xmm3, %xmm8, %xmm8
        vsubsd %xmm8, %xmm7, %xmm7
        vaddsd %xmm4, %xmm7, %xmm7
        vmulsd %xmm7, %xmm7, %xmm7
        vmulsd .LC_thirteen_twelfths(%rip), %xmm7, %xmm7

        vmovsd %xmm2, %xmm8
        vmovsd %xmm3, %xmm9
        vmulsd .LC_four(%rip), %xmm9, %xmm9
        vsubsd %xmm9, %xmm8, %xmm8
        vmovsd %xmm4, %xmm9
        vmulsd .LC_three(%rip), %xmm9, %xmm9
        vaddsd %xmm9, %xmm8, %xmm8
        vmulsd %xmm8, %xmm8, %xmm8
        vmulsd .LC_quarter(%rip), %xmm8, %xmm8
        vaddsd %xmm8, %xmm7, %xmm7

        /* beta2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
        vmovsd %xmm3, %xmm8
        vmovsd %xmm4, %xmm9
        vaddsd %xmm4, %xmm9, %xmm9
        vsubsd %xmm9, %xmm8, %xmm8
        vaddsd %xmm5, %xmm8, %xmm8
        vmulsd %xmm8, %xmm8, %xmm8
        vmulsd .LC_thirteen_twelfths(%rip), %xmm8, %xmm8

        vmovsd %xmm3, %xmm9
        vsubsd %xmm5, %xmm9, %xmm9
        vmulsd %xmm9, %xmm9, %xmm9
        vmulsd .LC_quarter(%rip), %xmm9, %xmm9
        vaddsd %xmm9, %xmm8, %xmm8

        /* beta3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
        vmovsd %xmm4, %xmm9
        vmovsd %xmm5, %xmm10
        vaddsd %xmm5, %xmm10, %xmm10
        vsubsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm6, %xmm9, %xmm9
        vmulsd %xmm9, %xmm9, %xmm9
        vmulsd .LC_thirteen_twelfths(%rip), %xmm9, %xmm9

        vmovsd %xmm4, %xmm10
        vmulsd .LC_three(%rip), %xmm10, %xmm10
        vmovsd %xmm5, %xmm11
        vmulsd .LC_four(%rip), %xmm11, %xmm11
        vsubsd %xmm11, %xmm10, %xmm10
        vaddsd %xmm6, %xmm10, %xmm10
        vmulsd %xmm10, %xmm10, %xmm10
        vmulsd .LC_quarter(%rip), %xmm10, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9

        /* tau = fabs(beta1-beta3) */
        vmovsd %xmm7, %xmm10
        vsubsd %xmm9, %xmm10, %xmm10
        vandpd .LC_abs_mask(%rip), %xmm10, %xmm10

        /* Denominators beta_k + 1.0e-36 */
        vaddsd .LC_epsilon(%rip), %xmm7, %xmm7
        vaddsd .LC_epsilon(%rip), %xmm8, %xmm8
        vaddsd .LC_epsilon(%rip), %xmm9, %xmm9

        /* c_k = 1 + tau/(beta_k + epsilon) */
        vmovsd %xmm10, %xmm11
        vdivsd %xmm7, %xmm11, %xmm11
        vaddsd .LC_one(%rip), %xmm11, %xmm11

        vmovsd %xmm10, %xmm12
        vdivsd %xmm8, %xmm12, %xmm12
        vaddsd .LC_one(%rip), %xmm12, %xmm12

        vmovsd %xmm10, %xmm13
        vdivsd %xmm9, %xmm13, %xmm13
        vaddsd .LC_one(%rip), %xmm13, %xmm13

        /* Right denominator: 0.1*c1 + 0.6*c2 + 0.3*c3 */
        vmulsd .LC_w01(%rip), %xmm11, %xmm7
        vmulsd .LC_w06(%rip), %xmm12, %xmm14
        vaddsd %xmm14, %xmm7, %xmm7
        vmulsd .LC_w03(%rip), %xmm13, %xmm14
        vaddsd %xmm14, %xmm7, %xmm7

        /* Left denominator: 0.3*c1 + 0.6*c2 + 0.1*c3 */
        vmulsd .LC_w03(%rip), %xmm11, %xmm8
        vmulsd .LC_w06(%rip), %xmm12, %xmm15
        vaddsd %xmm15, %xmm8, %xmm8
        vmulsd .LC_w01(%rip), %xmm13, %xmm15
        vaddsd %xmm15, %xmm8, %xmm8

        /* Right candidate 1: (2*s0 - 7*s1 + 11*s2)/6 */
        vmulsd .LC_two(%rip), %xmm2, %xmm9
        vmulsd .LC_seven(%rip), %xmm3, %xmm10
        vsubsd %xmm10, %xmm9, %xmm9
        vmulsd .LC_eleven(%rip), %xmm4, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmovsd %xmm11, %xmm10
        vmulsd .LC_w01(%rip), %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm9, %xmm14

        /* Left candidate 1: (-s0 + 5*s1 + 2*s2)/6 */
        vmovsd %xmm2, %xmm9
        vxorpd .LC_sign_mask(%rip), %xmm9, %xmm9
        vmulsd .LC_five(%rip), %xmm3, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vmulsd .LC_two(%rip), %xmm4, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmovsd %xmm11, %xmm10
        vmulsd .LC_w03(%rip), %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vmovsd %xmm9, %xmm15

        /* Right candidate 2: (-s1 + 5*s2 + 2*s3)/6 */
        vmovsd %xmm3, %xmm9
        vxorpd .LC_sign_mask(%rip), %xmm9, %xmm9
        vmulsd .LC_five(%rip), %xmm4, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vmulsd .LC_two(%rip), %xmm5, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmovsd %xmm12, %xmm10
        vmulsd .LC_w06(%rip), %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm14, %xmm14

        /* Left candidate 2: (2*s1 + 5*s2 - s3)/6 */
        vmulsd .LC_two(%rip), %xmm3, %xmm9
        vmulsd .LC_five(%rip), %xmm4, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vsubsd %xmm5, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmovsd %xmm12, %xmm10
        vmulsd .LC_w06(%rip), %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm15, %xmm15

        /* Right candidate 3: (2*s2 + 5*s3 - s4)/6 */
        vmulsd .LC_two(%rip), %xmm4, %xmm9
        vmulsd .LC_five(%rip), %xmm5, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vsubsd %xmm6, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmovsd %xmm13, %xmm10
        vmulsd .LC_w03(%rip), %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm14, %xmm14

        /* Left candidate 3: (11*s2 - 7*s3 + 2*s4)/6 */
        vmulsd .LC_eleven(%rip), %xmm4, %xmm9
        vmulsd .LC_seven(%rip), %xmm5, %xmm10
        vsubsd %xmm10, %xmm9, %xmm9
        vmulsd .LC_two(%rip), %xmm6, %xmm10
        vaddsd %xmm10, %xmm9, %xmm9
        vdivsd .LC_six(%rip), %xmm9, %xmm9
        vmovsd %xmm13, %xmm10
        vmulsd .LC_w01(%rip), %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vaddsd %xmm9, %xmm15, %xmm15

        /* Normalize the weighted sums. */
        vdivsd %xmm7, %xmm14, %xmm14
        vdivsd %xmm8, %xmm15, %xmm15

        /* face = flat*face + (1-flat)*s2 */
        vmovsd (%rdx), %xmm9
        vmovsd .LC_one(%rip), %xmm10
        vsubsd %xmm9, %xmm10, %xmm10
        vmovsd %xmm10, %xmm11

        vmulsd %xmm9, %xmm14, %xmm14
        vmulsd %xmm4, %xmm10, %xmm10
        vaddsd %xmm10, %xmm14, %xmm14

        vmulsd %xmm9, %xmm15, %xmm15
        vmulsd %xmm4, %xmm11, %xmm11
        vaddsd %xmm11, %xmm15, %xmm15

        /* If (right-s2)*(s2-left) <= 0, reset both faces to s2. */
        vmovsd %xmm14, %xmm9
        vsubsd %xmm4, %xmm9, %xmm9
        vmovsd %xmm4, %xmm10
        vsubsd %xmm15, %xmm10, %xmm10
        vmulsd %xmm10, %xmm9, %xmm9
        vxorpd %xmm11, %xmm11, %xmm11
        vucomisd %xmm11, %xmm9
        jp 1f
        ja 1f
        vmovsd %xmm4, %xmm14
        vmovsd %xmm4, %xmm15
1:
        .endm

        .macro STORE_FACES off
        vmovsd %xmm15, \off(%rcx)
        vmovsd %xmm14, \off(%r8)
        .endm

spark_weno:
        .cfi_startproc
        testq %rdi, %rdi
        jle .Ldone

        movq %rdi, %r9

        .p2align 4
.Lcell_loop:
        /* Variable 0: density */
        LOAD_STENCIL 0, 56, 112, 168, 224
        WENO_BODY
        vmaxsd %xmm0, %xmm14, %xmm14
        vmaxsd %xmm0, %xmm15, %xmm15
        STORE_FACES 0

        /* Variable 1: x-velocity */
        LOAD_STENCIL 8, 64, 120, 176, 232
        WENO_BODY
        STORE_FACES 8

        /* Variable 2: y-velocity */
        LOAD_STENCIL 16, 72, 128, 184, 240
        WENO_BODY
        STORE_FACES 16

        /* Variable 3: z-velocity */
        LOAD_STENCIL 24, 80, 136, 192, 248
