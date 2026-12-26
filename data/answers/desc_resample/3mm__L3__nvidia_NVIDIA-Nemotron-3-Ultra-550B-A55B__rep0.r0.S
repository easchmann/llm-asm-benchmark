/* 
 * Matrix multiplication chain: G = (A * B) * (C * D)
 * A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
 * E: ni x nj (scratch for A*B), F: nj x nl (scratch for C*D), G: ni x nl (output)
 * All matrices row-major. Dimensions >= 1.
 * Uses AVX2 (256-bit) for 4 doubles at a time.
 */
#include <sys/asm.h>

.text
.global mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register arguments (System V AMD64):
     *  1: ni  -> rdi
     *  2: nj  -> rsi
     *  3: nk  -> rdx
     *  4: nl  -> rcx
     *  5: nm  -> r8
     *  6: E   -> r9
     * Stack arguments (7-12):
     *  7: A   -> 16(%rbp)
     *  8: B   -> 24(%rbp)
     *  9: F   -> 32(%rbp)
     * 10: C   -> 40(%rbp)
     * 11: D   -> 48(%rbp)
     * 12: G   -> 56(%rbp)
     */

    /* Save dimension arguments to callee-saved registers */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */
    movq    %r8,  %rbx        /* nm */

    /* Load stack arguments */
    movq    16(%rbp), %r10    /* A */
    movq    24(%rbp), %r11    /* B */
    movq    32(%rbp), %r8     /* F */
    movq    40(%rbp), %rax    /* C */
    movq    48(%rbp), %rcx    /* D */
    movq    56(%rbp), %rdx    /* G */

    /* ============================================================
     * 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj
     *    E is at %r9, A at %r10, B at %r11
     *    Dimensions: ni=%r12, nj=%r13, nk=%r14
     * ============================================================ */

    /* Zero E (ni * nj doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0          /* zero vector */
    movq    %r12, %rdi                    /* i = 0 */
.zero_E_outer:
    testq   %rdi, %rdi
    jz      .zero_E_outer_done
    movq    %r9, %rsi                     /* base_E_i = E + i*nj*8 */
    imulq   $8, %r13, %rax                /* row_stride_E = nj*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %rsi
    movq    %r13, %rcx                    /* j = 0 */
.zero_E_inner_vec:
    cmpq    $4, %rcx
    jl      .zero_E_inner_scalar
    vmovupd %ymm0, (%rsi)                 /* store 4 zeros */
    addq    $32, %rsi                     /* advance by 4 doubles */
    subq    $4, %rcx
    jmp     .zero_E_inner_vec
.zero_E_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_E_next_i
    movq    $0, (%rsi)                    /* scalar zero */
    addq    $8, %rsi
    decq    %rcx
    jmp     .zero_E_inner_scalar
.zero_E_next_i:
    decq    %rdi
    jmp     .zero_E_outer
.zero_E_outer_done:

    /* Accumulate E += A * B */
    /* Loop order: i (0..ni-1), k (0..nk-1), j (0..nj-1 vectorized by 4) */
    movq    %r12, %rdi                    /* i = 0 */
.acc_AB_outer_i:
    testq   %rdi, %rdi
    jz      .acc_AB_outer_i_done

    /* base_A_i = A + i*nk*8 */
    movq    %r10, %rsi
    imulq   $8, %r14, %rax                /* nk*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %rsi

    /* base_E_i = E + i*nj*8 */
    movq    %r9, %r8
    imulq   $8, %r13, %rax                /* nj*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %r8

    movq    %r14, %rcx                    /* k = 0 */
.acc_AB_middle_k:
    testq   %rcx, %rcx
    jz      .acc_AB_middle_k_done

    /* Load a = A[i*nk + k] (scalar) and broadcast to ymm1 */
    vmovsd  (%rsi), %xmm1                 /* load a */
    vbroadcastsd %xmm1, %ymm1             /* broadcast to 4 lanes */

    /* base_B_k = B + k*nj*8 */
    movq    %r11, %r9
    imulq   $8, %r13, %rax                /* nj*8 */
    imulq   %rcx, %rax, %rax
    addq    %rax, %r9

    /* Inner loop over j (vectorized by 4) */
    movq    %r13, %rdx                    /* j = 0 */
    movq    %r8, %r10                     /* base_E_i copy */
.acc_AB_inner_j_vec:
    cmpq    $4, %rdx
    jl      .acc_AB_inner_j_scalar

    /* Load 4 doubles from B */
    vmovupd (%r9), %ymm2
    /* Load 4 doubles from E */
    vmovupd (%r10), %ymm3
    /* Multiply: ymm2 = a * B */
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Add: ymm3 = E + a*B */
    vaddpd  %ymm2, %ymm3, %ymm3
    /* Store back to E */
    vmovupd %ymm3, (%r10)

    addq    $32, %r9                      /* advance B by 4 doubles */
    addq    $32, %r10                     /* advance E by 4 doubles */
    subq    $4, %rdx
    jmp     .acc_AB_inner_j_vec

.acc_AB_inner_j_scalar:
    testq   %rdx, %rdx
    jz      .acc_AB_next_k
    /* Scalar remainder */
    vmovsd  (%r9), %xmm2                  /* load B[k*nj + j] */
    vmulsd  %xmm1, %xmm2, %xmm2           /* a * B */
    vaddsd  (%r10), %xmm2, %xmm2          /* E + a*B */
    vmovsd  %xmm2, (%r10)                 /* store */
    addq    $8, %r9
    addq    $8, %r10
    decq    %rdx
    jmp     .acc_AB_inner_j_scalar

.acc_AB_next_k:
    addq    $8, %rsi                      /* advance A to next k */
    decq    %rcx
    jmp     .acc_AB_middle_k
.acc_AB_middle_k_done:

    decq    %rdi
    jmp     .acc_AB_outer_i
.acc_AB_outer_i_done:

    /* ============================================================
     * 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl
     *    F at %r8, C at %rax, D at %rcx
     *    Dimensions: nj=%r13, nm=%rbx, nl=%r15
     * ============================================================ */

    /* Zero F (nj * nl doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %rdi                    /* j = 0 */
.zero_F_outer:
    testq   %rdi, %rdi
    jz      .zero_F_outer_done
    movq    %r8, %rsi                     /* base_F_j = F + j*nl*8 */
    imulq   $8, %r15, %rax                /* nl*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %rsi
    movq    %r15, %rcx                    /* l = 0 */
.zero_F_inner_vec:
    cmpq    $4, %rcx
    jl      .zero_F_inner_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .zero_F_inner_vec
.zero_F_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_F_next_j
    movq    $0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .zero_F_inner_scalar
.zero_F_next_j:
    decq    %rdi
    jmp     .zero_F_outer
.zero_F_outer_done:

    /* Accumulate F += C * D */
    /* Loop order: j (0..nj-1), m (0..nm-1), l (0..nl-1 vectorized by 4) */
    movq    %r13, %rdi                    /* j = 0 */
.acc_CD_outer_j:
    testq   %rdi, %rdi
    jz      .acc_CD_outer_j_done

    /* base_C_j = C + j*nm*8 */
    movq    %rax, %rsi
    imulq   $8, %rbx, %rax                /* nm*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %rsi

    /* base_F_j = F + j*nl*8 */
    movq    %r8, %r9
    imulq   $8, %r15, %rax                /* nl*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %r9

    movq    %rbx, %rcx                    /* m = 0 */
.acc_CD_middle_m:
    testq   %rcx, %rcx
    jz      .acc_CD_middle_m_done

    /* Load c = C[j*nm + m] and broadcast */
    vmovsd  (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* base_D_m = D + m*nl*8 */
    movq    %rcx, %r10                    /* save m */
    imulq   $8, %r15, %rax                /* nl*8 */
    imulq   %rcx, %rax, %rax
    addq    %rax, %rdx                    /* %rdx = D + m*nl*8 */

    /* Inner loop over l (vectorized by 4) */
    movq    %r15, %r11                    /* l = 0 */
    movq    %r9, %r12                     /* base_F_j copy */
.acc_CD_inner_l_vec:
    cmpq    $4, %r11
    jl      .acc_CD_inner_l_scalar

    vmovupd (%rdx), %ymm2                 /* load D */
    vmovupd (%r12), %ymm3                 /* load F */
    vmulpd  %ymm1, %ymm2, %ymm2           /* c * D */
    vaddpd  %ymm2, %ymm3, %ymm3           /* F + c*D */
    vmovupd %ymm3, (%r12)                 /* store */

    addq    $32, %rdx
    addq    $32, %r12
    subq    $4, %r11
    jmp     .acc_CD_inner_l_vec

.acc_CD_inner_l_scalar:
    testq   %r11, %r11
    jz      .acc_CD_next_m
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r12), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12)
    addq    $8, %rdx
    addq    $8, %r12
    decq    %r11
    jmp     .acc_CD_inner_l_scalar

.acc_CD_next_m:
    addq    $8, %rsi                      /* advance C to next m */
    movq    %r10, %rcx                    /* restore m */
    decq    %rcx
    jmp     .acc_CD_middle_m
.acc_CD_middle_m_done:

    decq    %rdi
    jmp     .acc_CD_outer_j
.acc_CD_outer_j_done:

    /* ============================================================
     * 3) G = E * F   (ni x nj) * (nj x nl) -> ni x nl
     *    G at %rdx, E at %r9, F at %r8
     *    Dimensions: ni=%r12, nj=%r13, nl=%r15
     * ============================================================ */

    /* Zero G (ni * nl doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rdi                    /* i = 0 */
.zero_G_outer:
    testq   %rdi, %rdi
    jz      .zero_G_outer_done
    movq    %rdx, %rsi                    /* base_G_i = G + i*nl*8 */
    imulq   $8, %r15, %rax                /* nl*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %rsi
    movq    %r15, %rcx                    /* l = 0 */
.zero_G_inner_vec:
    cmpq    $4, %rcx
    jl      .zero_G_inner_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .zero_G_inner_vec
.zero_G_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_G_next_i
    movq    $0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .zero_G_inner_scalar
.zero_G_next_i:
    decq    %rdi
    jmp     .zero_G_outer
.zero_G_outer_done:

    /* Accumulate G += E * F */
    /* Loop order: i (0..ni-1), j (0..nj-1), l (0..nl-1 vectorized by 4) */
    movq    %r12, %rdi                    /* i = 0 */
.acc_EF_outer_i:
    testq   %rdi, %rdi
    jz      .acc_EF_outer_i_done

    /* base_E_i = E + i*nj*8 */
    movq    %r9, %rsi
    imulq   $8, %r13, %rax                /* nj*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %rsi

    /* base_G_i = G + i*nl*8 */
    movq    %rdx, %r9
    imulq   $8, %r15, %rax                /* nl*8 */
    imulq   %rdi, %rax, %rax
    addq    %rax, %r9

    movq    %r13, %rcx                    /* j = 0 */
.acc_EF_middle_j:
    testq   %rcx, %rcx
    jz      .acc_EF_middle_j_done

    /* Load e = E[i*nj + j] and broadcast */
    vmovsd  (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* base_F_j = F + j*nl*8 */
    movq    %r8, %r10
    imulq   $8, %r15, %rax                /* nl*8 */
    imulq   %rcx, %rax, %rax
    addq    %rax, %r10

    /* Inner loop over l (vectorized by 4) */
    movq    %r15, %r11                    /* l = 0 */
    movq    %r9, %r12                     /* base_G_i copy */
.acc_EF_inner_l_vec:
    cmpq    $4, %r11
    jl      .acc_EF_inner_l_scalar

    vmovupd (%r10), %ymm2                 /* load F */
    vmovupd (%r12), %ymm3                 /* load G */
    vmulpd  %ymm1, %ymm2, %ymm2           /* e * F */
    vaddpd  %ymm2, %ymm3, %ymm3           /* G + e*F */
    vmovupd %ymm3, (%r12)                 /* store */

    addq    $32, %r10
    addq    $32, %r12
    subq    $4, %r11
    jmp     .acc_EF_inner_l_vec

.acc_EF_inner_l_scalar:
    testq   %r11, %r11
    jz      .acc_EF_next_j
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r12), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12)
    addq    $8, %r10
    addq    $8, %r12
    decq    %r11
    jmp     .acc_EF_inner_l_scalar

.acc_EF_next_j:
    addq    $8, %rsi                      /* advance E to next j */
    decq    %rcx
    jmp     .acc_EF_middle_j
.acc_EF_middle_j_done:

    decq    %rdi
    jmp     .acc_EF_outer_i
.acc_EF_outer_i_done:

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
