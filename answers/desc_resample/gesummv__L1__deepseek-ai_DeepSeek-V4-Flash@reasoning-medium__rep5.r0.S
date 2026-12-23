/* gesummv: compute y[i] = alpha * (A[i,:] dot x) + beta * (B[i,:] dot x)
   for each row i, and store tmp[i] = A[i,:] dot x.
   AVX2 implementation, no external calls. */

.globl gesummv
.text

gesummv:
    /* Save callee-saved registers we use */
    pushq %r12
    pushq %r13
    pushq %r14

    /* System V register assignments:
       rdi = n, xmm0 = alpha, xmm1 = beta,
       rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    */
    movq %rdi, %r10         /* r10 = n */

    /* Outer loop over i = 0..n-1 */
    xorl %r11d, %r11d       /* i = 0 */

.Louter_loop:
    cmpq %r10, %r11
    jge .Lend

    /* Compute row base pointers: pA = A + i*n*8, pB = B + i*n*8 */
    movq %r11, %rax
    imulq %r10, %rax        /* rax = i*n */
    leaq (%rsi,%rax,8), %rdi    /* rdi = pA */
    leaq (%rdx,%rax,8), %r12    /* r12 = pB */

    /* Dot product for this row */
    vxorpd %ymm2, %ymm2, %ymm2 /* sumA vector = 0 */
    vxorpd %ymm3, %ymm3, %ymm3 /* sumB vector = 0 */

    /* n_main = n & ~3 (largest multiple of 4 ≤ n) */
    movq %r10, %r14
    andq $-4, %r14

    /* Vectorized loop over full 4-element chunks */
    xorl %r13d, %r13d       /* j = 0 */
    testq %r14, %r14
    jz .Lscalar_tail

.Lvec_loop:
    vmovupd (%r8,%r13,8), %ymm4    /* x[j..j+3] */
    vmovupd (%rdi,%r13,8), %ymm5   /* A[i][j..j+3] */
    vmovupd (%r12,%r13,8), %ymm6   /* B[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5    /* A * x */
    vaddpd  %ymm5, %ymm2, %ymm2    /* sumA += A * x */
    vmulpd  %ymm4, %ymm6, %ymm6    /* B * x */
    vaddpd  %ymm6, %ymm3, %ymm3    /* sumB += B * x */
    addq    $4, %r13
    cmpq    %r14, %r13
    jl .Lvec_loop

    /* Horizontal reduce sumA_vec (ymm2) to scalar in xmm2[0] */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* Horizontal reduce sumB_vec (ymm3) to scalar in xmm3[0] */
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscalar_tail:
    /* Scalar tail for remaining elements (j = r13 .. n-1) */
    cmpq %r10, %r13
    jge .Lrow_done

.Ltail_loop:
    movq %r13, %rax
    movsd (%r8,%rax,8), %xmm4   /* x[j] */
    movsd (%rdi,%rax,8), %xmm5  /* A[i][j] */
    movsd (%r12,%rax,8), %xmm6  /* B[i][j] */

    vmulsd %xmm4, %xmm5, %xmm7  /* A*x */
    vaddsd %xmm7, %xmm2, %xmm2  /* sumA += A*x */

    vmulsd %xmm4, %xmm6, %xmm7  /* B*x */
    vaddsd %xmm7, %xmm3, %xmm3  /* sumB += B*x */

    incq %r13
    cmpq %r10, %r13
    jl .Ltail_loop

.Lrow_done:
    /* Store tmp[i] = sumA */
    movq %r11, %rax
    movsd %xmm2, (%rcx,%rax,8)

    /* y[i] = alpha*sumA + beta*sumB */
    vmulsd %xmm0, %xmm2, %xmm4   /* alpha * sumA */
    vmulsd %xmm1, %xmm3, %xmm5   /* beta  * sumB */
    vaddsd %xmm4, %xmm5, %xmm6   /* result */
    movsd %xmm6, (%r9,%rax,8)

    incq %r11
    jmp .Louter_loop

.Lend:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    ret
