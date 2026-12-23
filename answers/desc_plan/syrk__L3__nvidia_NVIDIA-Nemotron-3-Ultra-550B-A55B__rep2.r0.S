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
.loop_i:
    cmpq    %r12, %rbx
    jge     .end_i

    /* Compute i * m * 8 (byte offset of row i in A) */
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r8           /* r8 = i * m * 8 */

    /* Compute i * n * 8 (byte offset of row i in C) */
    movq    %rbx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r9           /* r9 = i * n * 8 */

    /* Vectorized j-loop processes 4 j's at a time while j <= i-3 */
    cmpq    $3, %rbx
    jl      .scalar_j_loop      /* if i < 3, skip vectorized j-loop */

    /* Vectorized j-loop */
    xorq    %rbp, %rbp          /* rbp = j = 0 */
.vector_j_loop:
    /* limit = i - 3 */
    leaq    -3(%rbx), %rax
    cmpq    %rbp, %rax
    jl      .scalar_j_loop      /* if j > i-3, exit vector loop */

    /* ---- Process j, j+1, j+2, j+3 ---- */
    /* Zero four accumulators (ymm2..ymm5) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    /* Vectorized k-loop: k_byte from 0 to m_vec_byte-1, step 32 */
    xorq    %r11, %r11          /* r11 = k_byte = 0 */
.vec_k_loop:
    cmpq    %r10, %r11
    jge     .end_vec_k_loop

    /* Load A[i][k:k+3] (4 doubles) */
    vmovupd (%r15,%r8,%r11), %ymm0

    /* Base address for row j: A + j * m_byte */
    movq    %rbp, %rax
    imulq   %rdx, %rax          /* rax = j * m_byte */

    /* j+0 */
    vmovupd (%r15,%rax,%r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2
    /* j+1 */
    vmovupd (%r15,%rax,%r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm3
    /* j+2 */
    leaq    (%rax,%rdx), %rcx   /* rcx = rax + m_byte */
    vmovupd (%r15,%rcx,%r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm4
    /* j+3 */
    leaq    (%rcx,%rdx), %rcx   /* rcx = rax + 2*m_byte */
    vmovupd (%r15,%rcx,%r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm5

    addq    $32, %r11           /* advance by 4 doubles = 32 bytes */
    jmp     .vec_k_loop
.end_vec_k_loop:

    /* Horizontal reduction of each accumulator (ymm2..ymm5) -> xmm0..xmm3 */
    /* ymm2 -> xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd       %xmm1, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm0
    /* ymm3 -> xmm1 */
    vextractf128 $1, %ymm3, %xmm1
    vaddpd       %xmm1, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm1
    /* ymm4 -> xmm2 */
    vextractf128 $1, %ymm4, %xmm3
    vaddpd       %xmm3, %xmm4, %xmm4
    vhaddpd      %xmm4, %xmm4, %xmm2
    /* ymm5 -> xmm3 */
    vextractf128 $1, %ymm5, %xmm3
    vaddpd       %xmm3, %xmm5, %xmm5
    vhaddpd      %xmm5, %xmm5, %xmm3

    /* Scalar remainder k-loop for each of the four j's */
    /* m_vec = m_vec_byte / 8 */
    movq    %r10, %rcx
    shrq    $3, %rcx            /* rcx = m_vec (element index) */

    /* Base address for row j in A: A + j * m_byte */
    movq    %rbp, %rax
    imulq   %rdx, %rax          /* rax = j * m_byte */

    /* Process jj = 0 */
.scalar_k_loop_0:
    cmpq    %r13, %rcx
    jge     .end_scalar_k_0
    vmovsd  (%r15,%r8,%rcx,8), %xmm4        /* A[i][k] */
    vmovsd  (%r15,%rax,%rcx,8), %xmm5       /* A[j][k] */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rcx
    jmp     .scalar_k_loop_0
.end_scalar_k_0:

    /* jj = 1 */
    movq    %r10, %rcx
    shrq    $3, %rcx
.scalar_k_loop_1:
    cmpq    %r13, %rcx
    jge     .end_scalar_k_1
    vmovsd  (%r15,%r8,%rcx,8), %xmm4
    vmovsd  (%r15,%rax,%rcx,8), %xmm5
    vmovsd  %rdx, %rsi
    addq    %rsi, %rax                    /* rax += m_byte for j+1 */
    vmovsd  (%r15,%rax,%rcx,8), %xmm5
    subq    %rsi, %rax                    /* restore rax */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    incq    %rcx
    jmp     .scalar_k_loop_1
.end_scalar_k_1:

    /* jj = 2 */
    movq    %r10, %rcx
    shrq    $3, %rcx
.scalar_k_loop_2:
    cmpq    %r13, %rcx
    jge     .end_scalar_k_2
    vmovsd  (%r15,%r8,%rcx,8), %xmm4
    vmovsd  (%r15,%rax,%rcx,8), %xmm5
    vmovsd  %rdx, %rsi
    addq    %rsi, %rax
    addq    %rsi, %rax                    /* rax += 2*m_byte for j+2 */
    vmovsd  (%r15,%rax,%rcx,8), %xmm5
    subq    %rsi, %rax
    subq    %rsi, %rax
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    jmp     .scalar_k_loop_2
.end_scalar_k_2:

    /* jj = 3 */
    movq    %r10, %rcx
    shrq    $3, %rcx
.scalar_k_loop_3:
    cmpq    %r13, %rcx
    jge     .end_scalar_k_3
    vmovsd  (%r15,%r8,%rcx,8), %xmm4
    vmovsd  (%r15,%rax,%rcx,8), %xmm5
    vmovsd  %rdx, %rsi
    addq    %rsi, %rax
    addq    %rsi, %rax
    addq    %rsi, %rax                    /* rax += 3*m_byte for j+3 */
    vmovsd  (%r15,%rax,%rcx,8), %xmm5
    subq    %rsi, %rax
    subq    %rsi, %rax
    subq    %rsi, %rax
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rcx
    jmp     .scalar_k_loop_3
.end_scalar_k_3:

    /* Scale by alpha, add beta*C, store for each jj */
    /* C base for row i: C + i*n*8 = r14 + r9 */
    /* Column offsets: (j+jj)*8 */

    /* jj = 0: xmm0 holds sum */
    vmulsd  %xmm6, %xmm0, %xmm0           /* alpha * sum */
    leaq    (%r14,%r9,%rbp,8), %rax       /* C[i][j] */
    vmovsd  (%rax), %xmm4                 /* C[i][j] */
    vmulsd  %xmm7, %xmm4, %xmm4           /* beta * C */
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    /* jj = 1: xmm1 holds sum */
    vmulsd  %xmm6, %xmm1, %xmm1
    leaq    8(%r14,%r9,%rbp,8), %rax      /* C[i][j+1] */
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    /* jj = 2: xmm2 holds sum */
    vmulsd  %xmm6, %xmm2, %xmm2
    leaq    16(%r14,%r9,%rbp,8), %rax     /* C[i][j+2] */
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    /* jj = 3: xmm3 holds sum */
    vmulsd  %xmm6, %xmm3, %xmm3
    leaq    24(%r14,%r9,%rbp,8), %rax     /* C[i][j+3] */
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    addq    $4, %rbp            /* j += 4 */
    jmp     .vector_j_loop

    /* ---- Scalar j-loop: process remaining j = rbp .. i one by one ---- */
.scalar_j_loop:
    cmpq    %rbx, %rbp
    jg      .end_j_loop

    /* Zero one accumulator */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vectorized k-loop (same as before, single accumulator) */
    xorq    %r11, %r11
.vec_k_loop_s:
    cmpq    %r10, %r11
    jge     .end_vec_k_loop_s

    vmovupd (%r15,%r8,%r11), %ymm0

    movq    %rbp, %rax
    imulq   %rdx, %rax          /* rax = j * m_byte */
    vmovupd (%r15,%rax,%r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2

    addq    $32, %r11
    jmp     .vec_k_loop_s
.end_vec_k_loop_s:

    /* Horizontal reduction of ymm2 -> xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd       %xmm1, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm0

    /* Scalar remainder k-loop */
    movq    %r10, %rcx
    shrq    $3, %rcx            /* rcx = m_vec */
    movq    %rbp, %rax
    imulq   %rdx, %rax          /* rax = j * m_byte */
.scalar_k_loop_s:
    cmpq    %r13, %rcx
    jge     .end_scalar_k_s
    vmovsd  (%r15,%r8,%rcx,8), %xmm1        /* A[i][k] */
    vmovsd  (%r15,%rax,%rcx,8), %xmm2       /* A[j][k] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .scalar_k_loop_s
.end_scalar_k_s:

    /* Scale by alpha, add beta*C, store */
    vmulsd  %xmm6, %xmm0, %xmm0           /* alpha * sum */
    leaq    (%r14,%r9,%rbp,8), %rax       /* C[i][j] */
    vmovsd  (%rax), %xmm1                 /* C[i][j] */
    vmulsd  %xmm7, %xmm1, %xmm1           /* beta * C */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %rbp
    jmp     .scalar_j_loop
.end_j_loop:

    incq    %rbx
    jmp     .loop_i
.end_i:

    /* ---- Epilogue: restore callee-saved registers ---- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
