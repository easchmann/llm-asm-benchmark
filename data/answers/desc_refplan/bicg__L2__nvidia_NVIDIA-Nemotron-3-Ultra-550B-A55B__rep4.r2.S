/* bicg.S - AVX implementation of bicg kernel */
/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
 *   r (7th arg) at 8(%rsp)
 * Returns: void
 */
.text
.globl bicg
.type bicg, @function
.align 16
bicg:
    /* Load 7th argument r into r10 */
    movq    8(%rsp), %r10

    /* Compute vector loop limit: r11 = m & -4 */
    movq    %rdi, %r11
    andq    $-4, %r11

    /* ------------------------------------------------------------
     * 1) Clear s[0..m-1] = 0
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0          /* ymm0 = 4 zeros */
    xorq    %rax, %rax                   /* j = 0 */

    /* Vector clear (4 elements per iteration) */
    testq   %r11, %r11
    jz      2f
1:  vmovupd %ymm0, (%rcx,%rax,8)        /* store 4 zeros to s[j..j+3] */
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      1b

    /* Scalar clear for remainder */
2:  cmpq    %rdi, %rax
    jge     3f
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     2b

    /* ------------------------------------------------------------
     * 2) Main loop over rows i = 0 .. n-1
     * ------------------------------------------------------------ */
3:  testq   %rsi, %rsi
    jz      9f                          /* n == 0 (should not happen per spec) */

row_loop:
    /* Broadcast r[i] to ymm3 */
    vbroadcastsd (%r10), %ymm3

    /* Clear dot-product accumulator ymm2 */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vector part: j = 0 .. r11-1 step 4 */
    xorq    %rax, %rax
    testq   %r11, %r11
    jz      vec_done

vec_loop:
    /* Load A[i, j..j+3] */
    vmovupd (%rdx,%rax,8), %ymm4
    /* Load p[j..j+3] */
    vmovupd (%r9,%rax,8), %ymm5

    /* ymm5 = A * p */
    vmulpd  %ymm4, %ymm5, %ymm5
    /* Accumulate dot product */
    vaddpd  %ymm5, %ymm2, %ymm2

    /* ymm4 = A * r[i] */
    vmulpd  %ymm3, %ymm4, %ymm4
    /* Load s[j..j+3], add, store back */
    vmovupd (%rcx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jl      vec_loop

vec_done:
    /* Horizontal reduction of ymm2 -> xmm2 (scalar sum) */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2        /* xmm2 = sum of 4 lanes */

    /* Scalar part: j = r11 .. m-1 */
    cmpq    %rdi, %rax
    jge     scalar_done

scalar_loop:
    /* q[i] += A[i,j] * p[j] */
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   (%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm2                /* xmm2 += xmm3 */

    /* s[j] += A[i,j] * r[i] */
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   (%r10), %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4                /* xmm4 += xmm3 */
    movsd   %xmm4, (%rcx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      scalar_loop

scalar_done:
    /* Store q[i] */
    movsd   %xmm2, (%r8)

    /* Advance to next row:
     *   A += m*8 bytes  (rdx = rdx + rdi*8)
     *   r  += 8         (r10)
     *   q  += 8         (r8)
     */
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8

    decq    %rsi
    jnz     row_loop

    /* ------------------------------------------------------------
     * 3) Epilogue
     * ------------------------------------------------------------ */
9:  vzeroupper
    ret

.size bicg, .-bicg
