/* gesummv.S - AVX implementation of gesummv */

.text
.global gesummv
.type   gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y) */
/* Calling convention:
 * rdi = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi = A
 * rdx = B
 * rcx = tmp
 * r8 = x
 * r9 = y
 */
gesummv:
        movq    %rdi, %rax                /* rax = n */
        andq    $-4, %rax                 /* rax = n & -4 (multiple of 4) */

        xorq    %r10, %r10                /* i = 0 */

.Louter:
        cmpq    %rdi, %r10                /* if i >= n break */
        jge     .Lend_outer

        vxorpd  %ymm2, %ymm2, %ymm2       /* clear A accumulator */
        vxorpd  %ymm3, %ymm3, %ymm3       /* clear B accumulator */

        xorq    %r11, %r11                /* j = 0 */

.Lvec_loop:
        cmpq    %rax, %r11                /* if j >= n_mul4 break */
        jge     .Lvec_done

        vmovupd (%r8,%r11,8), %ymm4       /* load x[j..j+3] */

        vmovupd (%rsi,%r11,8), %ymm5      /* load A[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd (%rdx,%r11,8), %ymm5      /* load B[i][j..j+3] */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $4, %r11
        jmp     .Lvec_loop

.Lvec_done:
        /* reduce ymm2 -> scalar in xmm2 */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2[0] = sum of 4 lanes */

        /* reduce ymm3 -> scalar in xmm3 */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3

        /* scalar tail j = rax .. n-1 */
        movq    %rax, %r11
.Lscalar_loop:
        cmpq    %rdi, %r11
        jge     .Lscalar_done

        vmovsd  (%r8,%r11,8), %xmm4       /* x[j] */

        vmovsd  (%rsi,%r11,8), %xmm5      /* A[i][j] */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        vmovsd  (%rdx,%r11,8), %xmm5      /* B[i][j] */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        incq    %r11
        jmp     .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = A_sum */
        vmovsd  %xmm2, (%rcx,%r10,8)

        /* y[i] = alpha*A_sum + beta*B_sum */
        vmulsd  %xmm2, %xmm0, %xmm4       /* alpha * A_sum */
        vmulsd  %xmm3, %xmm1, %xmm5       /* beta  * B_sum */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)

        incq    %r10                      /* i++ */

        /* advance row pointers by 8*n bytes */
        leaq    (%rsi,%rdi,8), %rsi
        leaq    (%rdx,%rdi,8), %rdx

        jmp     .Louter

.Lend_outer:
        vzeroupper
        ret

.size gesummv, .-gesummv
