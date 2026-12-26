/* gesummv.S - AVX2 implementation of the GESUMMV kernel */

.text
.global gesummv
.type   gesummv, @function
.align 16

gesummv:
        /* Arguments (System V AMD64 ABI):
         *   rdi = n
         *   xmm0 = alpha
         *   xmm1 = beta
         *   rsi = A (row-major, n x n)
         *   rdx = B (row-major, n x n)
         *   rcx = tmp (scratch, n elements)
         *   r8  = x (input vector, n elements)
         *   r9  = y (output vector, n elements)
         */

        /* rax = n rounded down to a multiple of 4 */
        movq    %rdi, %rax
        andq    $-4, %rax                /* rax = n & -4 */

        /* r10 = row index i */
        xorq    %r10, %r10               /* i = 0 */

.Louter:
        cmpq    %rdi, %r10
        jge     .Lend                    /* if i >= n, done */

        /* Clear accumulators for A and B */
        vxorpd  %ymm2, %ymm2, %ymm2      /* ymm2 = 0 (A accumulator) */
        vxorpd  %ymm3, %ymm3, %ymm3      /* ymm3 = 0 (B accumulator) */

        /* r11 = column index j */
        xorq    %r11, %r11               /* j = 0 */

.Lvec:
        cmpq    %rax, %r11
        jge     .Lscalar                 /* if j >= n_rounded, exit vector loop */

        /* Load 4 elements of x */
        vmovupd (%r8, %r11, 8), %ymm4    /* ymm4 = x[j..j+3] */

        /* A part: ymm2 += A[i][j..j+3] * x[j..j+3] */
        vmovupd (%rsi, %r11, 8), %ymm5   /* ymm5 = A row elements */
        vfmadd231pd %ymm4, %ymm5, %ymm2  /* ymm2 = ymm2 + ymm4 * ymm5 */

        /* B part: ymm3 += B[i][j..j+3] * x[j..j+3] */
        vmovupd (%rdx, %r11, 8), %ymm5   /* ymm5 = B row elements */
        vfmadd231pd %ymm4, %ymm5, %ymm3  /* ymm3 = ymm3 + ymm4 * ymm5 */

        addq    $4, %r11                 /* j += 4 */
        jmp     .Lvec

.Lscalar:
        /* Horizontal reduction of ymm2 (A accumulator) to a scalar in xmm2 */
        vextractf128 $1, %ymm2, %xmm4    /* xmm4 = upper half of ymm2 */
        vaddpd  %xmm4, %xmm2, %xmm2      /* xmm2 = lower + upper (two partial sums) */
        vhaddpd %xmm2, %xmm2, %xmm2      /* xmm2[63:0] = sum of the two partials */

        /* Horizontal reduction of ymm3 (B accumulator) to a scalar in xmm3 */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3

        /* Scalar loop for remaining columns (j from n_rounded to n-1) */
        cmpq    %rdi, %r11
        jge     .Lscalar_done

.Lscalar_loop:
        /* Load x[j] */
        vmovsd  (%r8, %r11, 8), %xmm4

        /* A part */
        vmovsd  (%rsi, %r11, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        /* B part */
        vmovsd  (%rdx, %r11, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = A-sum */
        vmovsd  %xmm2, (%rcx, %r10, 8)

        /* y[i] = alpha * tmp[i] + beta * B-sum */
        vmulsd  %xmm0, %xmm2, %xmm4      /* xmm4 = alpha * A-sum */
        vfmadd231sd %xmm1, %xmm3, %xmm4  /* xmm4 += beta * B-sum */
        vmovsd  %xmm4, (%r9, %r10, 8)

        /* Advance row pointers by n * sizeof(double) = 8*n bytes */
        leaq    (%rsi, %rdi, 8), %rsi    /* A += 8*n */
        leaq    (%rdx, %rdi, 8), %rdx    /* B += 8*n */

        incq    %r10                     /* i++ */
        jmp     .Louter

.Lend:
        vzeroupper
        ret

.size   gesummv, .-gesummv
