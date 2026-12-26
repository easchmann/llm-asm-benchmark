.text
.globl bicg
.type bicg, @function
bicg:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64 ABI):
       rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+56] = r (after 6 pushes) */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A base */
    movq    %rcx, %r15        /* r15 = s base */
    movq    %r8,  %rbx        /* rbx = q base */
    movq    %r9,  %rbp        /* rbp = p base */
    movq    56(%rsp), %r10    /* r10 = r base (7th argument on stack) */

    /* Precompute m*8 for row stride */
    leaq    (%r12,%r12,4), %rcx   /* rcx = m*5? Wait, need m*8. Let's do: leaq (%r12,%r12,2), %rcx -> m*3? No. */
    /* Better: leaq (,%r12,8), %rcx */
    leaq    (,%r12,8), %rcx       /* rcx = m * 8 (row stride in bytes) */

    /* Zero s array (size m) */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0 */
    movq    %r12, %rdi
    shrq    $2, %rdi              /* rdi = m / 4 (number of vectors) */
    testq   %rdi, %rdi
    jz      .Lzero_remainder
    movq    %r15, %rsi            /* rsi = s base */
.Lzero_loop:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rdi
    jnz     .Lzero_loop

.Lzero_remainder:
    movq    %r12, %rdi
    andq    $3, %rdi              /* rdi = m % 4 */
    jz      .Lzero_done
    /* compute start of remainder: s_base + (m & ~3)*8 */
    movq    %r12, %rax
    andq    $-4, %rax
    leaq    (%r15,%rax,8), %rsi
    xorq    %rax, %rax
.Lzero_rem_loop:
    movq    %rax, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lzero_rem_loop

.Lzero_done:
    /* Row loop: for i = 0 to n-1 */
    movq    %r14, %r11            /* r11 = current row pointer (A_row) */
    xorq    %rsi, %rsi            /* rsi = row index i */

.Lrow_loop:
    /* Load r[i] and broadcast to ymm_r */
    movsd   (%r10,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = r[i] broadcast */

    /* Zero accumulators for q[i] */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = vector accumulator for q */
    vxorpd  %xmm3, %xmm3, %xmm3   /* xmm3 = scalar accumulator for remainder */

    /* Vectorized inner loop (j = 0 to m-1 step 4) */
    movq    %r12, %rdi
    shrq    $2, %rdi              /* rdi = m / 4 */
    testq   %rdi, %rdi
    jz      .Lscalar_part

    movq    %r11, %r8             /* r8 = A_ptr */
    movq    %rbp, %r9             /* r9 = p_ptr */
    movq    %r15, %rdx            /* rdx = s_ptr */

.Lvector_loop:
    vmovupd (%r8), %ymm4          /* ymm4 = A[i][j:j+3] */
    vmovupd (%r9), %ymm5          /* ymm5 = p[j:j+3] */

    /* q[i] += A * p */
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    /* s[j:j+3] += r[i] * A[i][j:j+3] */
    vmulpd  %ymm1, %ymm4, %ymm6
    vmovupd (%rdx), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rdx)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lvector_loop

.Lscalar_part:
    /* Remainder loop (j = m & ~3 to m-1) */
    movq    %r12, %rdi
    andq    $3, %rdi              /* rdi = m % 4 */
    jz      .Lcompute_q

    /* r8, r9, rdx already point to remainder start */
.Lscalar_loop:
    movsd   (%r8), %xmm4          /* A[i][j] */
    movsd   (%r9), %xmm5          /* p[j] */

    mulsd   %xmm5, %xmm4          /* A * p */
    addsd   %xmm4, %xmm3          /* scalar q accumulator */

    mulsd   %xmm1, %xmm4          /* r[i] * A (xmm4 reused) */
    movsd   (%rdx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rdx)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lcompute_q:
    /* Horizontal sum of ymm2 (vector accumulator) */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2   /* xmm2 = low128 + high128 */
    vhaddpd %xmm2, %xmm2, %xmm2   /* xmm2[0] = sum of 4 elements */
    addsd   %xmm3, %xmm2          /* add scalar remainder */

    /* Store q[i] */
    movsd   %xmm2, (%rbx,%rsi,8)

    /* Next row */
    incq    %rsi
    addq    %rcx, %r11            /* r11 += m*8 */
    cmpq    %r13, %rsi
    jl      .Lrow_loop

    /* Restore callee-saved registers and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size bicg, .-bicg
