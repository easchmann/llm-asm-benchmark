/* 
 * GEMM: C = alpha * A * B + beta * C
 * A: ni x nk (row-major)
 * B: nk x nj (row-major)
 * C: ni x nj (row-major, input/output)
 * 
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 */
.section .text
.globl gemm
.type gemm, @function
gemm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* C */
    movq    %r8,  %rbx        /* A */
    movq    %r9,  %r10        /* B (base pointer) */

    /* Broadcast alpha to YMM4: duplicate low 64 bits of xmm0 to all 4 lanes */
    vmovapd %xmm0, %xmm4
    vunpckldq %xmm4, %xmm4, %xmm4     /* xmm4 = [alpha, alpha] */
    vinsertf128 $1, %xmm4, %ymm4, %ymm4   /* ymm4 = [alpha, alpha, alpha, alpha] */

    /* Broadcast beta to YMM5: duplicate low 64 bits of xmm1 to all 4 lanes */
    vmovapd %xmm1, %xmm5
    vunpckldq %xmm5, %xmm5, %xmm5     /* xmm5 = [beta, beta] */
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   /* ymm5 = [beta, beta, beta, beta] */

    /* Precompute B stride (nj * 8) */
    movq    %r13, %r11
    shlq    $3, %r11          /* r11 = nj * 8 */

    /* Main loop over i (rows of A and C) */
    xorq    %rdi, %rdi        /* i = 0 */
.L_loop_i:
    cmpq    %r12, %rdi
    jge     .L_end_i

    /* Compute A_row = A + i * nk * 8 */
    movq    %rbx, %r8
    movq    %rdi, %rax
    imulq   %r14, %rax        /* i * nk */
    shlq    $3, %rax          /* * 8 */
    addq    %rax, %r8         /* r8 = A_row */

    /* Compute C_row = C + i * nj * 8 */
    movq    %r15, %r9
    movq    %rdi, %rax
    imulq   %r13, %rax        /* i * nj */
    shlq    $3, %rax          /* * 8 */
    addq    %rax, %r9         /* r9 = C_row */

    /* Loop over j (columns of B and C) in steps of 4 (AVX2 width) */
    xorq    %rsi, %rsi        /* j = 0 */
.L_loop_j_vec:
    leaq    4(%rsi), %rax
    cmpq    %r13, %rax
    jg      .L_loop_j_scalar  /* Remaining 1-3 columns */

    /* Load C[i, j:j+3] and scale by beta */
    leaq    (%r9,%rsi,8), %rcx        /* C_ptr = C_row + j*8 */
    vmovupd (%rcx), %ymm0             /* Load 4 doubles */
    vmulpd  %ymm5, %ymm0, %ymm0       /* ymm0 = beta * C */

    /* B_col_base = B + j*8 */
    leaq    (%r10,%rsi,8), %rdx
    movq    %rdx, %rax                 /* B_row_ptr = B_col_base */

    /* Inner loop over k */
    xorq    %rdi, %rdi                /* k = 0 (reuse rdi) */
.L_loop_k:
    cmpq    %r14, %rdi
    jge     .L_end_k

    /* Load A[i, k], broadcast, scale by alpha */
    vbroadcastsd (%r8,%rdi,8), %ymm1  /* Load and broadcast A_ik to 4 lanes */
    vmulpd  %ymm4, %ymm1, %ymm1       /* ymm1 = alpha * A_ik */

    /* Load B[k, j:j+3] */
    vmovupd (%rax), %ymm2             /* Load 4 doubles from B */

    /* FMA: C += alpha*A_ik * B_kj */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* ymm0 = ymm2*ymm1 + ymm0 */

    /* Next k */
    addq    %r11, %rax                /* B_row_ptr += nj*8 */
    incq    %rdi
    jmp     .L_loop_k
.L_end_k:

    /* Store result to C */
    vmovupd %ymm0, (%rcx)

    /* Next j block */
    addq    $4, %rsi
    jmp     .L_loop_j_vec

    /* Scalar cleanup for remaining columns (nj % 4 != 0) */
.L_loop_j_scalar:
    cmpq    %r13, %rsi
    jge     .L_end_j

    /* C_ptr = C_row + j*8 */
    leaq    (%r9,%rsi,8), %rcx
    vmovsd  (%rcx), %xmm0             /* Load C_ij */
    mulsd   %xmm5, %xmm0              /* xmm0 = beta * C_ij */

    /* B_ptr = B + j*8 */
    leaq    (%r10,%rsi,8), %rax

    /* Scalar inner loop over k */
    xorq    %rdi, %rdi
.L_loop_k_scalar:
    cmpq    %r14, %rdi
    jge     .L_end_k_scalar

    /* alpha * A_ik */
    vmovsd  (%r8,%rdi,8), %xmm1
    mulsd   %xmm4, %xmm1              /* xmm1 = alpha * A_ik */

    /* B_kj */
    vmovsd  (%rax), %xmm2
    mulsd   %xmm2, %xmm1              /* xmm1 = alpha * A_ik * B_kj */
    addsd   %xmm1, %xmm0              /* Accumulate */

    addq    %r11, %rax                /* Next row of B */
    incq    %rdi
    jmp     .L_loop_k_scalar
.L_end_k_scalar:

    vmovsd  %xmm0, (%rcx)             /* Store C_ij */
    incq    %rsi
    jmp     .L_loop_j_scalar

.L_end_j:
    incq    %rdi                      /* increment i (was used as k in inner loops, now restored) */
    jmp     .L_loop_i

.L_end_i:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemm, .-gemm
