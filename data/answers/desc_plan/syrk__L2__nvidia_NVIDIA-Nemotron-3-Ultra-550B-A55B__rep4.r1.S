.section .text
.globl syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
     * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
     * r12 = n, r13 = m, r14 = C, r15 = A
     * rbx = i (outer loop), rbp = j (middle loop)
     * r8  = row_i_base, r9 = row_j_base
     * r10 = m4 (m & -4), r11 = m8 (m * 8)
     * rdx = m4_bytes (m4 * 8)
     * ymm0 = alpha broadcast, ymm1 = beta broadcast
     * ymm2 = vector accumulator, ymm3/ymm4 = temporaries
     * xmm5 = scalar remainder accumulator
     */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = m */
    movq    %rdx, %r14        /* r14 = C */
    movq    %rcx, %r15        /* r15 = A */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta */

    /* Precompute m4 = m & -4, m4_bytes = m4 * 8, m8 = m * 8 */
    movq    %r13, %r10
    andq    $-4, %r10             /* r10 = m4 */
    leaq    (,%r10,8), %rdx       /* rdx = m4_bytes = m4 * 8 */
    leaq    (,%r13,8), %r11       /* r11 = m8 = m * 8 */

    /* Outer loop: for (i = 0; i < n; i++) */
    xorq    %rbx, %rbx            /* i = 0 */
.outer_loop:
    /* row_i_base = A + i * m8 */
    movq    %r15, %r8             /* r8 = A */
    imulq   %rbx, %r11, %r9       /* r9 = i * m8 */
    addq    %r9, %r8              /* r8 = row_i_base */

    /* c_row_base = C + i * n * 8 */
    movq    %r14, %rsi            /* rsi = C */
    imulq   %rbx, %r12, %r9       /* r9 = i * n */
    leaq    (%rsi,%r9,8), %rsi    /* rsi = c_row_base */

    /* Middle loop: for (j = 0; j <= i; j++) */
    xorq    %rbp, %rbp            /* j = 0 */
.middle_loop:
    /* row_j_base = A + j * m8 */
    movq    %r15, %r9             /* r9 = A */
    imulq   %rbp, %r11, %rax      /* rax = j * m8 */
    addq    %rax, %r9             /* r9 = row_j_base */

    /* c_ptr = c_row_base + j * 8 */
    leaq    (%rsi,%rbp,8), %rax   /* rax = c_ptr */

    /* Clear vector accumulator ymm2 */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vectorized dot product loop: k = 0 .. m4-1 step 4 */
    xorq    %rcx, %rcx            /* byte offset = 0 */
.vec_loop:
    cmpq    %rdx, %rcx
    jge     .vec_done
    vmovupd (%r8,%rcx), %ymm3     /* load 4 doubles from A[i] */
    vmovupd (%r9,%rcx), %ymm4     /* load 4 doubles from A[j] */
    vfmadd231pd %ymm3, %ymm4, %ymm2  /* acc += A[i] * A[j] */
    addq    $32, %rcx             /* advance by 4*8 bytes */
    jmp     .vec_loop
.vec_done:

    /* Remainder loop: k = m4 .. m-1 (scalar) */
    vxorpd  %xmm5, %xmm5, %xmm5   /* clear scalar remainder accumulator */
    movq    %r10, %rcx            /* rcx = m4 (element index) */
.scalar_loop:
    cmpq    %r13, %rcx
    jge     .scalar_done
    vmovsd  (%r8,%rcx,8), %xmm3   /* load A[i][k] */
    vmovsd  (%r9,%rcx,8), %xmm4   /* load A[j][k] */
    vmulsd  %xmm4, %xmm3, %xmm3   /* xmm3 = A[i][k] * A[j][k] */
    vaddsd  %xmm3, %xmm5, %xmm5   /* accumulate in xmm5 */
    incq    %rcx
    jmp     .scalar_loop
.scalar_done:

    /* Add scalar remainder to lane 0 of vector accumulator */
    vaddsd  %xmm5, %xmm2, %xmm2

    /* Horizontal reduction of ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3     /* xmm3 = high 128 bits of ymm2 */
    vaddpd  %xmm3, %xmm2, %xmm2       /* xmm2 = low128 + high128 */
    vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2 = [a+b, c+d, ...] */
    vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2 = [sum, sum, ...] */

    /* Scale by alpha, combine with beta * C[i][j], store */
    vmulsd  %xmm0, %xmm2, %xmm2       /* xmm2 *= alpha */
    vmovsd  (%rax), %xmm3             /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3       /* xmm3 *= beta */
    vaddsd  %xmm3, %xmm2, %xmm2       /* xmm2 = alpha*dot + beta*C */
    vmovsd  %xmm2, (%rax)             /* store result */

    /* Next j */
    incq    %rbp
    cmpq    %rbp, %rbx
    jge     .middle_loop

    /* Next i */
    incq    %rbx
    cmpq    %rbx, %r12
    jl      .outer_loop

    /* Clean up upper YMM state */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
