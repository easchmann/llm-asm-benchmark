/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * System V AMD64 ABI:
 *   rdi = n   (number of cells, >= 1)
 *   rsi = q   (primitive state of the cells, no guard cells)
 *   xmm0 = dx
 *   xmm1 = cfl
 *   result returned in xmm0
 *
 * Cell i owns 7 consecutive doubles:
 *   q[7*i+0] = density            (rho > 0)
 *   q[7*i+1] = x-velocity         (u)
 *   q[7*i+2] = y-velocity
 *   q[7*i+3] = z-velocity
 *   q[7*i+4] = pressure           (p >= 0)
 *   q[7*i+5] = gamma              (gamma > 1)
 *   q[7*i+6] = internal energy
 *
 * For every cell:
 *      rate = (|u| + sqrt(gamma * p / rho)) * (1 / dx)
 * maxrate is the maximum of all rates, and
 *      result = maxrate != 0 ? cfl / maxrate : DBL_MAX
 *
 * Only SSE2 instructions are used (baseline x86-64), no stack frame is
 * needed and no callee-saved registers are touched, and no function is
 * called.
 *
 * The main loop processes 4 cells at a time (224 bytes) to amortize the
 * pointer update/branch and to allow 4 independent rate pipelines; the
 * remaining 0..3 cells are handled one at a time.
 */

        .section .rodata
        .p2align 3
.Lconst_one:
        .double 1.0
        .p2align 3
.Lconst_dblmax:
        .quad   0x7fefffffffffffff          /* DBL_MAX */

        .text
        .p2align 5
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        /* Register assignment for the hot loop / epilogue:
           xmm12 = cfl
           xmm13 = running maxrate
           xmm14 = 1.0/dx
           xmm15 = |x| mask (0x7fffffffffffffff in both 64-bit lanes)
           xmm0..xmm7 = scratch, rdi = cell counter, rsi = run pointer  */

        /* build the absolute-value mask in xmm15 */
        pcmpeqd %xmm15, %xmm15              /* all ones                */
        psrlq   $1, %xmm15                  /* 0x7ff..f in both lanes  */

        /* invdx = 1.0 / dx */
        movsd   .Lconst_one(%rip), %xmm14
        divsd   %xmm0, %xmm14

        /* keep cfl and initialise the maximum */
        movapd  %xmm1, %xmm12
        pxor    %xmm13, %xmm13              /* maxrate = 0.0           */

        cmpq    $4, %rdi
        jb      .Ltail_head

        .p2align 4
.Lloop4:
        /* ---------------- cell 0 ---------------- */
        movsd   8(%rsi), %xmm0              /* u                       */
        andpd   %xmm15, %xmm0               /* |u|                     */
        movsd   32(%rsi), %xmm1             /* p                       */
        mulsd   40(%rsi), %xmm1             /* gamma * p               */
        divsd   (%rsi), %xmm1               /* gamma * p / rho         */
        sqrtsd  %xmm1, %xmm1                /* sound speed             */
        addsd   %xmm0, %xmm1                /* |u| + sound speed       */
        mulsd   %xmm14, %xmm1               /* rate                    */

        /* ---------------- cell 1 ---------------- */
        movsd   64(%rsi), %xmm2
        andpd   %xmm15, %xmm2
        movsd   88(%rsi), %xmm3
        mulsd   96(%rsi), %xmm3
        divsd   56(%rsi), %xmm3
        sqrtsd  %xmm3, %xmm3
        addsd   %xmm2, %xmm3
        mulsd   %xmm14, %xmm3

        /* ---------------- cell 2 ---------------- */
        movsd   120(%rsi), %xmm4
        andpd   %xmm15, %xmm4
        movsd   144(%rsi), %xmm5
        mulsd   152(%rsi), %xmm5
        divsd   112(%rsi), %xmm5
        sqrtsd  %xmm5, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm14, %xmm5

        /* ---------------- cell 3 ---------------- */
        movsd   176(%rsi), %xmm6
        andpd   %xmm15, %xmm6
        movsd   200(%rsi), %xmm7
        mulsd   208(%rsi), %xmm7
        divsd   168(%rsi), %xmm7
        sqrtsd  %xmm7, %xmm7
        addsd   %xmm6, %xmm7
        mulsd   %xmm14, %xmm7

        /* reduce the four rates and fold into the running maximum */
        maxsd   %xmm3, %xmm1
        maxsd   %xmm5, %xmm1
        maxsd   %xmm7, %xmm1
        maxsd   %xmm1, %xmm13

        prefetcht0 1024(%rsi)

        addq    $224, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop4

.Ltail_head:
        testq   %rdi, %rdi
        jz      .Lfinal

        .p2align 4
.Ltail:
        movsd   8(%rsi), %xmm0
        andpd   %xmm15, %xmm0
        movsd   32(%rsi), %xmm1
        mulsd   40(%rsi), %xmm1
        divsd   (%rsi), %xmm1
        sqrtsd  %xmm1, %xmm1
        addsd   %xmm0, %xmm1
        mulsd   %xmm14, %xmm1
        maxsd   %xmm1, %xmm13

        addq    $56, %rsi
        decq    %rdi
        jnz     .Ltail

.Lfinal:
        /* maxrate is non-negative; its bit pattern is all zeros exactly
           when no cell contributed a non-zero rate (the remainder is never
           observed here because every rate is finite and non-negative). */
        movq    %xmm13, %rax
        testq   %rax, %rax
        jz      .Lmax_is_zero

        movapd  %xmm12, %xmm0
        divsd   %xmm13, %xmm0              /* cfl / maxrate           */
        ret

.Lmax_is_zero:
        movsd   .Lconst_dblmax(%rip), %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
