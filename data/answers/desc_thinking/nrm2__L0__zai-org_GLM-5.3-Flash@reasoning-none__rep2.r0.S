/* nrm2.S — double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]).  The square root is taken
 * with the VSQRTSD instruction, so no external function is called.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI:
 *   %rdi = n   (element count, >= 1; treated as signed long)
 *   %rsi = x   (pointer to n doubles, alignment not assumed)
 *   result returned in %xmm0
 *
 * Uses AVX (256-bit) for the main loop, VEX-encoded scalar ops for the
 * tail; no AVX-512, no memory assumptions beyond the ABI.
 */

    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    /* %xmm0 is the scalar accumulator and finally the result. */
    vxorpd      %xmm0, %xmm0, %xmm0          /* acc = 0.0 */
    testq       %rdi, %rdi
    jle         .Lempty                      /* defensive: n <= 0 -> 0.0 */

    /* Split n into a multiple-of-8 vector part and a scalar tail. */
    movq        %rdi, %rax
    andq        $7, %rax                     /* tail count  = n & 7  */
    movq        %rdi, %rcx
    andq        $-8, %rcx                    /* vector count = n & ~7 */
    testq       %rcx, %rcx
    jz          .Ltail                       /* n < 8: vector loop skipped */

    /* Main loop: 8 doubles per iteration, two 4-lane accumulators. */
    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
.Lvector:
    vmovupd     (%rsi), %ymm3                /* x[i..i+3]  (unaligned OK) */
    vmovupd     32(%rsi), %ymm4              /* x[i+4..i+7]               */
    vmulpd      %ymm3, %ymm3, %ymm3          /* square */
    vmulpd      %ymm4, %ymm4, %ymm4
    vaddpd      %ymm3, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm2, %ymm2
    addq        $64, %rsi
    subq        $8, %rcx
    jnz         .Lvector

    /* Horizontal reduction: collapse both accumulators into lane 0. */
    vaddpd      %ymm2, %ymm1, %ymm1          /* lane-wise sum of the two accs */
    vhaddpd     %ymm1, %ymm1, %ymm1          /* {l0+l1, l2+l3, l0+l1, l2+l3}  */
    vhaddpd     %ymm1, %ymm1, %ymm1          /* total of all four lanes       */
    vaddsd      %xmm1, %xmm0, %xmm0          /* fold into scalar accumulator  */

    vzeroupper                               /* leave clean state for SSE/legacy code */

    /* Scalar tail: the remaining (n & 7) elements. */
.Ltail:
    testq       %rax, %rax
    jz          .Lfinish
.Ltail_loop:
    vmovsd      (%rsi), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $8, %rsi
    decq        %rax
    jnz         .Ltail_loop

.Lfinish:
    vsqrtsd     %xmm0, %xmm0, %xmm0          /* result = sqrt(sum of squares) */
    ret

.Lempty:
    ret                                      /* %xmm0 already holds 0.0 */

    .size nrm2, .-nrm2
