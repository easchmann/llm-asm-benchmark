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

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* m */
    /* xmm0 = alpha, xmm1 = beta */
    movq    %rdx, %r14        /* C */
    movq    %rcx, %r15        /* A */

    /* Compute stride_A = m * 8 (bytes per row of A) */
    movq    %r13, %r8
    shlq    $3, %r8

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0        /* ymm0 = alpha */
    vbroadcastsd  %xmm1, %ymm1        /* ymm1 = beta */

    /* Outer loop over i (0 .. n-1) */
    xorq    %rbx, %rbx                /* i = 0 */
.loop_i:
    cmpq    %r12, %rbx
    jge     .end_i

    /* base_C_i = C + i * n * 8 */
    movq    %rbx, %rax
    mulq    %r12
    leaq    (%r14,%rax,8), %rdi       /* rdi = base_C_i */

    /* base_A_i = A + i * m * 8 */
    movq    %rbx, %rax
    mulq    %r13
    leaq    (%r15,%rax,8), %rsi       /* rsi = base_A_i */

    /* Loop over j in chunks of 4 */
    xorq    %r9, %r9                  /* j_chunk = 0 */
.loop_j_chunk:
    cmpq    %rbx, %r9
    jg      .end_j_chunk              /* j_chunk > i -> done with this i */

    /* Check if at least 4 elements remain: i - j_chunk >= 3 */
    movq    %rbx, %rax
    subq    %r9, %rax
    cmpq    $3, %rax
    jl      .j_chunk_scalar           /* fewer than 4 left -> scalar cleanup */

    /* ---- Vector chunk (4 elements) ---- */
    /* Load C[i, j_chunk..j_chunk+3] and scale by beta */
    vmovupd (%rdi,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2

    /* Precompute base addresses for A[j_chunk..j_chunk+3, k] */
    imulq   %r9, %r8, %rax            /* rax = j_chunk * stride_A */
    addq    %r15, %rax                /* rax = A + j_chunk * m * 8 */
    movq    %rax, %r10                /* base_A_j0 */
    leaq    (%r10,%r8), %r11          /* base_A_j1 */
    leaq    (%r11,%r8), %rdx          /* base_A_j2 */
    leaq    (%rdx,%r8), %rbp          /* base_A_j3 */

    /* Inner loop over k */
    xorq    %rcx, %rcx                /* k = 0 */
.loop_k:
    cmpq    %r13, %rcx
    jge     .end_k

    /* Load A[i, k] and broadcast */
    vmovsd  (%rsi,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* Load A[j_chunk..j_chunk+3, k] (strided) */
    vmovsd  (%r10,%rcx,8), %xmm4
    vmovsd  (%r11,%rcx,8), %xmm5
    vunpcklpd %xmm5, %xmm4, %xmm4     /* xmm4 = [A_j0k, A_j1k] */
    vmovsd  (%rdx,%rcx,8), %xmm5
    vmovsd  (%rbp,%rcx,8), %xmm6
    vunpcklpd %xmm6, %xmm5, %xmm5     /* xmm5 = [A_j2k, A_j3k] */
    vinsertf128 $1, %xmm5, %ymm4, %ymm4   /* ymm4 = [A_j0k, A_j1k, A_j2k, A_j3k] */

    /* Multiply and accumulate: C += alpha * A_ik * A_jk */
    vmulpd  %ymm3, %ymm4, %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    incq    %rcx
    jmp     .loop_k
.end_k:

    /* Store updated C chunk */
    vmovupd %ymm2, (%rdi,%r9,8)

    addq    $4, %r9
    jmp     .loop_j_chunk

/* ---- Scalar cleanup for remaining 1-3 elements ---- */
.j_chunk_scalar:
    movq    %r9, %r10                 /* j = j_chunk */
.loop_j_scalar:
    cmpq    %rbx, %r10
    jg      .end_j_scalar

    /* Precompute base_A_j for this j */
    movq    %r10, %rax
    mulq    %r8
    addq    %r15, %rax
    movq    %rax, %r11                /* base_A_j */

    /* Load C[i, j] and scale by beta */
    vmovsd  (%rdi,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2

    /* Accumulator for dot product */
    vxorpd  %xmm3, %xmm3, %xmm3

    /* k loop */
    xorq    %rcx, %rcx
.loop_k_scalar:
    cmpq    %r13, %rcx
    jge     .end_k_scalar

    vmovsd  (%rsi,%rcx,8), %xmm4      /* A_ik */
    vmovsd  (%r11,%rcx,8), %xmm5      /* A_jk */
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4       /* multiply by alpha (xmm0 holds alpha) */
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %rcx
    jmp     .loop_k_scalar
.end_k_scalar:

    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%r10,8)

    incq    %r10
    jmp     .loop_j_scalar
.end_j_scalar:
    jmp     .end_j_chunk

.end_j_chunk:
    incq    %rbx
    jmp     .loop_i

.end_i:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
