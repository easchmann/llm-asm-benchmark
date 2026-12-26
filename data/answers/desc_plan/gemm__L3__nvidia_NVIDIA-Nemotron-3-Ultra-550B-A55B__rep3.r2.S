.file "gemm.S"
.text
.globl gemm
.type gemm, @function

gemm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save loop bounds in callee-saved registers */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    /* RCX = C, R8 = A, R9 = B (caller-saved, kept in place) */

    /* Broadcast alpha to YMM6 using AVX1 instructions (vmovddup + vinsertf128) */
    vmovddup %xmm0, %xmm6       /* xmm6 = {alpha, alpha} */
    vinsertf128 $0, %xmm6, %ymm6, %ymm6  /* ymm6[127:0] = xmm6 */
    vinsertf128 $1, %xmm6, %ymm6, %ymm6  /* ymm6[255:128] = xmm6 */

    /* Broadcast beta to YMM7 */
    vmovddup %xmm1, %xmm7       /* xmm7 = {beta, beta} */
    vinsertf128 $0, %xmm7, %ymm7, %ymm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    /* ============================================================
     * Pass 1: C <- beta * C
     * ============================================================ */
    xorq    %rbx, %rbx          /* i = 0 */
.L_loop_i_pass1:
    /* base_C_row = C + i * nj * 8 */
    movq    %rcx, %r15          /* C base */
    imulq   %r13, %rbx, %rax    /* i * nj */
    leaq    (%r15,%rax,8), %r15 /* r15 = C + i*nj*8 */

    xorq    %rax, %rax          /* j = 0 */
.L_loop_j_pass1:
    /* Check if 4 elements remain (j + 3 < nj) */
    leaq    3(%rax), %rdx
    cmpq    %r13, %rdx
    jge     .L_scalar_pass1

    /* Vectorized: 4 doubles */
    vmovupd (%r15,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .L_loop_j_pass1

.L_scalar_pass1:
    /* Scalar cleanup for remaining 1..3 elements */
    cmpq    %r13, %rax
    jge     .L_end_j_pass1
    vmovsd  (%r15,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    addq    $1, %rax
    jmp     .L_scalar_pass1

.L_end_j_pass1:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_loop_i_pass1

    /* ============================================================
     * Pass 2: C += alpha * A * B  (rank-1 updates)
     * ============================================================ */
    xorq    %rbx, %rbx          /* i = 0 */
.L_loop_i_pass2:
    /* base_A_row = A + i * nk * 8 */
    movq    %r8, %r10           /* A base */
    imulq   %r14, %rbx, %rax    /* i * nk */
    leaq    (%r10,%rax,8), %r10 /* r10 = base_A_row */

    /* base_C_row = C + i * nj * 8 */
    movq    %rcx, %r15          /* C base */
    imulq   %r13, %rbx, %rax    /* i * nj */
    leaq    (%r15,%rax,8), %r15 /* r15 = base_C_row */

    xorq    %rbp, %rbp          /* k = 0 */
.L_loop_k_pass2:
    /* Load A[i,k] and scale by alpha */
    vmovsd  (%r10,%rbp,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0     /* xmm0 low = A[i,k] * alpha */
    /* Broadcast to YMM0 using AVX1 */
    vmovddup %xmm0, %xmm0           /* xmm0 = {a_alpha, a_alpha} */
    vinsertf128 $0, %xmm0, %ymm0, %ymm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    /* base_B_row = B + k * nj * 8 */
    movq    %r9, %r11           /* B base */
    imulq   %r13, %rbp, %rax    /* k * nj */
    leaq    (%r11,%rax,8), %r11 /* r11 = base_B_row */

    xorq    %rax, %rax          /* j = 0 */
.L_loop_j_pass2:
    /* Check if 4 elements remain */
    leaq    3(%rax), %rdx
    cmpq    %r13, %rdx
    jge     .L_scalar_pass2

    /* Vectorized update: C[j:j+3] += a_alpha * B[k, j:j+3] */
    vmovupd (%r15,%rax,8), %ymm1   /* load C */
    vmovupd (%r11,%rax,8), %ymm2   /* load B */
    vmulpd  %ymm0, %ymm2, %ymm2    /* a_alpha * B */
    vaddpd  %ymm2, %ymm1, %ymm1    /* C + ... */
    vmovupd %ymm1, (%r15,%rax,8)   /* store C */
    addq    $4, %rax
    jmp     .L_loop_j_pass2

.L_scalar_pass2:
    /* Scalar cleanup for remaining 1..3 elements */
    cmpq    %r13, %rax
    jge     .L_end_j_pass2
    vmovsd  (%r15,%rax,8), %xmm1   /* load C */
    vmovsd  (%r11,%rax,8), %xmm2   /* load B */
    vmulsd  %xmm0, %xmm2, %xmm2    /* a_alpha * B (low lane of xmm0) */
    vaddsd  %xmm2, %xmm1, %xmm1    /* C + ... */
    vmovsd  %xmm1, (%r15,%rax,8)   /* store C */
    addq    $1, %rax
    jmp     .L_scalar_pass2

.L_end_j_pass2:
    incq    %rbp
    cmpq    %r14, %rbp
    jl      .L_loop_k_pass2

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_loop_i_pass2

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
