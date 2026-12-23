.globl gemver
.type gemver, @function

.section .text
.align 16
gemver:
    /* ---------- Prologue ---------- */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                 /* space for saved XMM6, XMM7 */
    vmovupd %xmm6, (%rsp)
    vmovupd %xmm7, 16(%rsp)

    /* ---------- Save arguments in callee-saved registers ---------- */
    movq    %rdi, %rbx                /* n */
    movq    %rsi, %r12                /* A */
    movq    %rdx, %r13                /* u1 */
    movq    %rcx, %r14                /* v1 */
    movq    %r8,  %r15                /* u2 */
    /* v2 stays in %r9 (caller-saved, but we preserve it manually) */
    vmovapd %xmm0, %xmm6              /* alpha -> XMM6 (callee-saved) */
    vmovapd %xmm1, %xmm7              /* beta  -> XMM7 (callee-saved) */

    /* ============================================================
     * Kernel 1: A += u1*v1^T + u2*v2^T
     * ============================================================ */
    xorq    %rcx, %rcx                /* i = 0 */
.Lk1_outer:
    /* row_ptr = A + i * n * 8 */
    movq    %r12, %rdi                /* A */
    movq    %rcx, %rax
    imulq   %rbx, %rax                /* i * n */
    shlq    $3, %rax                  /* *8 */
    addq    %rax, %rdi                /* row_ptr in RDI */

    /* broadcast u1[i] and u2[i] */
    vmovsd  (%r13,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    /* running pointers for v1, v2, and A row */
    movq    %r14, %r8                 /* v1_ptr */
    movq    %r9,  %r11                /* v2_ptr (save base in R11) */
    movq    %rdi, %r10                /* a_ptr */

    /* vector loop count = n & ~3 */
    movq    %rbx, %rdx
    andq    $-4, %rdx                 /* n_vec */
    testq   %rdx, %rdx
    jz      .Lk1_scalar

.Lk1_vec:
    vmovupd (%r8),   %ymm2            /* load v1[j..j+3] */
    vmovupd (%r11),  %ymm3            /* load v2[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2       /* u1_i * v1 */
    vmulpd  %ymm1, %ymm3, %ymm3       /* u2_i * v2 */
    vaddpd  %ymm3, %ymm2, %ymm2       /* u1_i*v1 + u2_i*v2 */
    vaddpd  (%r10), %ymm2, %ymm2      /* + A[i][j..j+3] */
    vmovupd %ymm2, (%r10)             /* store back */
    addq    $32, %r8
    addq    $32, %r11
    addq    $32, %r10
    subq    $4, %rdx
    jnz     .Lk1_vec

.Lk1_scalar:
    /* scalar tail: j = n_vec .. n-1 */
    movq    %rbx, %rdx
    andq    $-4, %rdx                 /* n_vec */
.Lk1_scalar_loop:
    cmpq    %rbx, %rdx
    jge     .Lk1_outer_next
    vmovsd  (%r14,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r9,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rdi,%rdx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .Lk1_scalar_loop

.Lk1_outer_next:
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lk1_outer

    /* ============================================================
     * Kernel 2: x += beta * A^T * y   (x += beta * y[j] * row_j)
     * ============================================================ */
    movq    32(%rbp), %rsi            /* y */
    movq    24(%rbp), %rdi            /* x */
    xorq    %rcx, %rcx                /* j = 0 */

.Lk2_outer:
    vmovsd  (%rsi,%rcx,8), %xmm0      /* y_j */
    vmulsd  %xmm7, %xmm0, %xmm0       /* beta * y_j */
    vbroadcastsd %xmm0, %ymm0         /* broadcast scale */

    /* row_ptr = A + j * n * 8 */
    movq    %r12, %r8
    movq    %rcx, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r8                 /* row_ptr in R8 */

    /* vector loop over i */
    xorq    %r9, %r9                  /* byte offset = 0 */
    movq    %rbx, %r10
    andq    $-4, %r10
    shlq    $3, %r10                  /* vec_limit_bytes = n_vec*8 */
    testq   %r10, %r10
    jz      .Lk2_scalar

.Lk2_vec:
    vmovupd (%r8,%r9), %ymm1
    vmovupd (%rdi,%r9), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r9)
    addq    $32, %r9
    cmpq    %r10, %r9
    jl      .Lk2_vec

.Lk2_scalar:
    movq    %rbx, %r9
    andq    $-4, %r9                  /* n_vec */
.Lk2_scalar_loop:
    cmpq    %rbx, %r9
    jge     .Lk2_outer_next
    vmovsd  (%r8,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi,%r9,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r9,8)
    incq    %r9
    jmp     .Lk2_scalar_loop

.Lk2_outer_next:
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lk2_outer

    /* ============================================================
     * Kernel 3: x += z
     * ============================================================ */
    movq    24(%rbp), %rcx            /* x */
    movq    40(%rbp), %rsi            /* z */
    xorq    %r8, %r8                  /* byte offset */
    movq    %rbx, %r10
    andq    $-4, %r10
    shlq    $3, %r10                  /* vec_limit_bytes */
    testq   %r10, %r10
    jz      .Lk3_scalar

.Lk3_vec:
    vmovupd (%rcx,%r8), %ymm0
    vaddpd  (%rsi,%r8), %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8)
    addq    $32, %r8
    cmpq    %r10, %r8
    jl      .Lk3_vec

.Lk3_scalar:
    movq    %rbx, %r8
    andq    $-4, %r8                  /* n_vec */
.Lk3_scalar_loop:
    cmpq    %rbx, %r8
    jge     .Lk3_done
    vmovsd  (%rcx,%r8,8), %xmm0
    vaddsd  (%rsi,%r8,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lk3_scalar_loop

.Lk3_done:

    /* ============================================================
     * Kernel 4: w += alpha * A * x
     * ============================================================ */
    movq    16(%rbp), %r9             /* w */
    movq    24(%rbp), %rcx            /* x */
    xorq    %rdi, %rdi                /* i = 0 */

.Lk4_outer:
    /* row_ptr = A + i * n * 8 */
    movq    %r12, %r8
    movq    %rdi, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r8                 /* row_ptr in R8 */

    vxorpd  %ymm2, %ymm2, %ymm2       /* vector accumulator = 0 */
    vxorpd  %xmm3, %xmm3, %xmm3       /* scalar accumulator = 0 */
    xorq    %r10, %r10                /* byte offset = 0 */
    movq    %rbx, %r11
    andq    $-4, %r11
    shlq    $3, %r11                  /* vec_limit_bytes */
    testq   %r11, %r11
    jz      .Lk4_scalar

.Lk4_vec:
    vmovupd (%r8,%r10), %ymm0
    vmovupd (%rcx,%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r10
    cmpq    %r11, %r10
    jl      .Lk4_vec

    /* horizontal sum of vector accumulator -> xmm2 (low 64 bits) */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd       %xmm1, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2

.Lk4_scalar:
    movq    %rbx, %r10
    andq    $-4, %r10                 /* n_vec */
.Lk4_scalar_loop:
    cmpq    %rbx, %r10
    jge     .Lk4_combine
    vmovsd  (%r8,%r10,8), %xmm0
    vmovsd  (%rcx,%r10,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3       /* scalar accumulator */
    incq    %r10
    jmp     .Lk4_scalar_loop

.Lk4_combine:
    /* add scalar sum to vector sum */
    vaddsd  %xmm3, %xmm2, %xmm2
    /* scale by alpha and add w[i] */
    vmulsd  %xmm6, %xmm2, %xmm0       /* * alpha */
    vaddsd  (%r9,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdi,8)

    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .Lk4_outer

    /* ---------- Epilogue ---------- */
    vmovupd (%rsp), %xmm6
    vmovupd 16(%rsp), %xmm7
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
