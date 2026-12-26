/*
 * syrk: C := alpha * A * A^T + beta * C  (lower triangle only)
 * C: n×n row-major, A: n×m row-major
 * Only elements C[i][j] with j <= i are updated.
 */
.section .text
.global syrk
.type syrk, @function
syrk:
    /* ---- Prologue: save callee-saved registers ---- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---- Argument mapping (System V AMD64) ---- */
    /* rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = m */
    movq    %rdx, %r14          /* r14 = C base */
    movq    %rcx, %r15          /* r15 = A base */

    vmovapd %xmm0, %xmm6        /* xmm6 = alpha */
    vmovapd %xmm1, %xmm7        /* xmm7 = beta */

    /* ---- Precompute constant byte strides ---- */
    movq    %r13, %rdx          /* rdx = m */
    shlq    $3, %rdx            /* rdx = m_byte = m * 8 */

    movq    %r13, %r10
    andq    $-4, %r10           /* r10 = m & ~3 */
    shlq    $3, %r10            /* r10 = m_vec_byte = (m & ~3) * 8 */

    /* ---- Outer loop over i ---- */
    xorq    %rbx, %rbx          /* rbx = i = 0 */
.Loop_i:
    cmpq    %r12, %rbx
    jge     .Lend_i

    /* Compute row_i_A = A + i * m_byte */
    movq    %rbx, %rsi
    imulq   %r13, %rsi
    shlq    $3, %rsi
    addq    %r15, %rsi          /* rsi = row_i_A */

    /* Compute C_row_base = C + i * n * 8 */
    movq    %rbx, %r9
    imulq   %r12, %r9
    shlq    $3, %r9
    addq    %r14, %r9           /* r9 = C_row_base */

    /* Vectorized j-loop processes 4 j's at a time while j <= i-3 */
    cmpq    $3, %rbx
    jl      .Lscalar_j_loop     /* if i < 3, skip vectorized j-loop */

    /* Vectorized j-loop */
    xorq    %rbp, %rbp          /* rbp = j = 0 */
.Lvector_j_loop:
    /* limit = i - 3 */
    leaq    -3(%rbx), %rax
    cmpq    %rbp, %rax
    jl      .Lscalar_j_loop     /* if j > i-3, exit vector loop */

    /* ---- Process j, j+1, j+2, j+3 ---- */
    /* Compute row bases for the four j rows */
    movq    %rbp, %rax
    imulq   %rdx, %rax
    addq    %r15, %rax          /* rax = row_j0_A */
    movq    %rax, %rcx
    addq    %rdx, %rcx          /* rcx = row_j1_A */
    movq    %rcx, %rdi
    addq    %rdx, %rdi          /* rdi = row_j2_A */
    movq    %rdi, %r8
    addq    %rdx, %r8           /* r8 = row_j3_A */

    /* Zero four accumulators (ymm2..ymm5) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    /* Vectorized k-loop: k_byte from 0 to m_vec_byte-1, step 32 */
    xorq    %r11, %r11          /* r11 = k_byte = 0 */
.Lvec_k_loop:
    cmpq    %r10, %r11
    jge     .Lend_vec_k_loop

    /* Load A[i][k:k+3] (4 doubles) */
    vmovupd (%rsi, %r11), %ymm0

    /* j+0 */
    vmovupd (%rax, %r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2
    /* j+1 */
    vmovupd (%rcx, %r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm3
    /* j+2 */
    vmovupd (%rdi, %r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm4
    /* j+3 */
    vmovupd (%r8, %r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm5

    addq    $32, %r11           /* advance by 4 doubles = 32 bytes */
    jmp     .Lvec_k_loop
.Lend_vec_k_loop:

    /* Horizontal reduction of each accumulator to scalar registers:
       ymm2 -> xmm0 (jj=0)
       ymm3 -> xmm1 (jj=1)
       ymm4 -> xmm4 (jj=2)
       ymm5 -> xmm5 (jj=3)
       Use xmm2, xmm3 as temporaries (dead after reduction). */
    /* ymm2 -> xmm0 */
    vextractf128 $1, %ymm2, %xmm2
    vaddpd       %xmm2, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm0
    /* ymm3 -> xmm1 */
    vextractf128 $1, %ymm3, %xmm2
    vaddpd       %xmm2, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm1
    /* ymm4 -> xmm4 */
    vextractf128 $1, %ymm4, %xmm2
    vaddpd       %xmm2, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm4
    /* ymm5 -> xmm5 */
    vextractf128 $1, %ymm5, %xmm2
    vaddpd       %xmm2, %xmm5, %xmm5
    vhaddpd      %xmm5, %xmm5, %xmm5

    /* Scalar remainder k-loop for each of the four j's */
    /* After vector loop, r11 = m_vec_byte. Convert to element index m_vec = r11/8. */

    /* jj = 0: accumulator in xmm0, row_j0_A in rax (still valid) */
    movq    %r11, %rcx
    shrq    $3, %rcx            /* rcx = m_vec */
.Lscalar_k_0:
    cmpq    %r13, %rcx
    jge     .Lend_scalar_k_0
    vmovsd  (%rsi, %rcx, 8), %xmm2        /* A[i][k] */
    vmovsd  (%rax, %rcx, 8), %xmm3        /* A[j][k] */
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_k_0
.Lend_scalar_k_0:

    /* jj = 1: accumulator in xmm1, row_j1_A in rcx (but rcx used as index, so recompute) */
    movq    %rbp, %rax
    addq    $1, %rax
    imulq   %rdx, %rax
    addq    %r15, %rax          /* rax = row_j1_A */
    movq    %r11, %rcx
    shrq    $3, %rcx
.Lscalar_k_1:
    cmpq    %r13, %rcx
    jge     .Lend_scalar_k_1
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmovsd  (%rax, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    jmp     .Lscalar_k_1
.Lend_scalar_k_1:

    /* jj = 2: accumulator in xmm4, row_j2_A in rdi (still valid? rdi not clobbered) */
    /* rdi holds row_j2_A from vector loop */
    movq    %r11, %rcx
    shrq    $3, %rcx
.Lscalar_k_2:
    cmpq    %r13, %rcx
    jge     .Lend_scalar_k_2
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmovsd  (%rdi, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rcx
    jmp     .Lscalar_k_2
.Lend_scalar_k_2:

    /* jj = 3: accumulator in xmm5, row_j3_A in r8 (still valid) */
    movq    %r11, %rcx
    shrq    $3, %rcx
.Lscalar_k_3:
    cmpq    %r13, %rcx
    jge     .Lend_scalar_k_3
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmovsd  (%r8, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rcx
    jmp     .Lscalar_k_3
.Lend_scalar_k_3:

    /* Scale by alpha, add beta*C, store for each jj */
    /* C_row_base is in r9, j base in rbp */

    /* jj = 0: xmm0 holds sum */
    vmulsd  %xmm6, %xmm0, %xmm0           /* alpha * sum */
    vmovsd  (%r9, %rbp, 8), %xmm2         /* C[i][j] */
    vmulsd  %xmm7, %xmm2, %xmm2           /* beta * C */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %rbp, 8)

    /* jj = 1: xmm1 holds sum */
    vmulsd  %xmm6, %xmm1, %xmm1
    vmovsd  8(%r9, %rbp, 8), %xmm2        /* C[i][j+1] */
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r9, %rbp, 8)

    /* jj = 2: xmm4 holds sum */
    vmulsd  %xmm6, %xmm4, %xmm4
    vmovsd  16(%r9, %rbp, 8), %xmm2       /* C[i][j+2] */
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%r9, %rbp, 8)

    /* jj = 3: xmm5 holds sum */
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  24(%r9, %rbp, 8), %xmm2       /* C[i][j+3] */
    vmulsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, 24(%r9, %rbp, 8)

    addq    $4, %rbp            /* j += 4 */
    jmp     .Lvector_j_loop

    /* ---- Scalar j-loop: process remaining j = rbp .. i one by one ---- */
.Lscalar_j_loop:
    cmpq    %rbx, %rbp
    jg      .Lend_j_loop

    /* Compute row_j_A for this j */
    movq    %rbp, %rax
    imulq   %rdx, %rax
    addq    %r15, %rax          /* rax = row_j_A */

    /* Zero one accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vectorized k-loop (single accumulator) */
    xorq    %r11, %r11
.Lvec_k_loop_s:
    cmpq    %r10, %r11
    jge     .Lend_vec_k_loop_s

    vmovupd (%rsi, %r11), %ymm0
    vmovupd (%rax, %r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2

    addq    $32, %r11
    jmp     .Lvec_k_loop_s
.Lend_vec_k_loop_s:

    /* Horizontal reduction of ymm2 -> xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd       %xmm1, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm0

    /* Scalar remainder k-loop */
    movq    %r11, %rcx
    shrq    $3, %rcx            /* rcx = m_vec */
.Lscalar_k_s:
    cmpq    %r13, %rcx
    jge     .Lend_scalar_k_s
    vmovsd  (%rsi, %rcx, 8), %xmm1        /* A[i][k] */
    vmovsd  (%rax, %rcx, 8), %xmm2        /* A[j][k] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_k_s
.Lend_scalar_k_s:

    /* Scale by alpha, add beta*C, store */
    vmulsd  %xmm6, %xmm0, %xmm0           /* alpha * sum */
    vmovsd  (%r9, %rbp, 8), %xmm1         /* C[i][j] */
    vmulsd  %xmm7, %xmm1, %xmm1           /* beta * C */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %rbp, 8)

    incq    %rbp
    jmp     .Lscalar_j_loop
.Lend_j_loop:

    incq    %rbx
    jmp     .Loop_i
.Lend_i:

    /* ---- Epilogue: restore callee-saved registers ---- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
