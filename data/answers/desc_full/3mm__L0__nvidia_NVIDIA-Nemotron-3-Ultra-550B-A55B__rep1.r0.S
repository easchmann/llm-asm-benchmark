.section .text
.globl mm3
.type mm3, @function

mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move size arguments into callee-saved registers */
    movq    %rdi, %r15        /* ni */
    movq    %rsi, %r14        /* nj */
    movq    %rdx, %r13        /* nk */
    movq    %rcx, %r12        /* nl */
    movq    %r8,  %rbx        /* nm */
    movq    %r9,  %rbp        /* E (base) */

    /* Load pointer arguments from stack (after 6 pushes) */
    movq    56(%rsp), %r8     /* A */
    movq    64(%rsp), %r9     /* B */
    movq    72(%rsp), %r10    /* F */
    movq    80(%rsp), %r11    /* C */
    movq    88(%rsp), %rdi    /* D */
    movq    96(%rsp), %rsi    /* G */

    /* Save values we will need later into the red zone */
    movq    %r12, -8(%rsp)    /* nl */
    movq    %rbx, -16(%rsp)   /* nm */
    movq    %r11, -24(%rsp)   /* C */
    movq    %rdi, -32(%rsp)   /* D */
    movq    %r10, -40(%rsp)   /* F */
    movq    %rsi, -48(%rsp)   /* G */
    movq    %rbp, -56(%rsp)   /* E base */

    /* Keep E base in a caller-saved register */
    movq    %rbp, %r10        /* r10 = E base */
    /* rbp now free for use as loop counter */

    /* ============================================================
     * First GEMM:  E = A * B
     * A: ni x nk, B: nk x nj, E: ni x nj
     * ============================================================ */
    /* r8 = A, r9 = B, r10 = E, r15 = ni, r14 = nj, r13 = nk */
    movq    %r13, %rax
    shlq    $3, %rax          /* stride_A = nk * 8 */
    movq    %r14, %rcx
    shlq    $3, %rcx          /* stride_B = nj * 8, stride_E = nj * 8 */

    movq    %r8,  %rsi        /* row_A = A */
    movq    %r10, %rdi        /* row_E = E */
    xorq    %rbx, %rbx        /* i = 0 */

.L_i_loop1:
    xorq    %rdx, %rdx        /* j = 0 */

.L_j_loop1:
    leaq    4(%rdx), %r11
    cmpq    %r14, %r11
    jg      .L_j_remainder1

    /* Vectorized 4-column block */
    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r9,%rdx,8), %r12    /* B_ptr = B + j*8 */
    xorq    %rbp, %rbp            /* k = 0 */

.L_k_loop1:
    vmovsd      (%rsi,%rbp,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd     (%r12), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq        %rbp
    addq        %rcx, %r12
    cmpq        %r13, %rbp
    jl          .L_k_loop1

    vmovupd %ymm0, (%rdi,%rdx,8)
    addq    $4, %rdx
    jmp     .L_j_loop1

.L_j_remainder1:
    cmpq    %r14, %rdx
    jge     .L_i_loop1_next

    /* Scalar remainder columns */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
    leaq    (%r9,%rdx,8), %r11    /* B_ptr_rem */

.L_k_loop1_rem:
    vmovsd      (%rsi,%rbp,8), %xmm1
    vmovsd      (%r11), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq        %rbp
    addq        %rcx, %r11
    cmpq        %r13, %rbp
    jl          .L_k_loop1_rem

    vmovsd %xmm0, (%rdi,%rdx,8)
    incq   %rdx
    jmp    .L_j_remainder1

.L_i_loop1_next:
    addq    %rax, %rsi
    addq    %rcx, %rdi
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L_i_loop1

    /* ============================================================
     * Second GEMM:  F = C * D
     * C: nj x nm, D: nm x nl, F: nj x nl
     * ============================================================ */
    /* Restore nl, nm */
    movq    -8(%rsp),  %r12   /* nl */
    movq    -16(%rsp), %rbx   /* nm */
    /* Load C, D, F */
    movq    -24(%rsp), %r8    /* C */
    movq    -32(%rsp), %r9    /* D */
    movq    -40(%rsp), %r10   /* F */

    movq    %rbx, %rax
    shlq    $3, %rax          /* stride_C = nm * 8 */
    movq    %r12, %rcx
    shlq    $3, %rcx          /* stride_D = nl * 8, stride_F = nl * 8 */

    movq    %r8,  %rsi        /* row_C = C */
    movq    %r10, %rdi        /* row_F = F */
    xorq    %r11, %r11        /* i = 0 */

.L_i_loop2:
    xorq    %rdx, %rdx        /* j = 0 */

.L_j_loop2:
    leaq    4(%rdx), %r8      /* r8 free after row_C init */
    cmpq    %r12, %r8
    jg      .L_j_remainder2

    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r9,%rdx,8), %r8 /* D_ptr = D + j*8 */
    xorq    %rbp, %rbp        /* k = 0 */

.L_k_loop2:
    vmovsd      (%rsi,%rbp,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd     (%r8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq        %rbp
    addq        %rcx, %r8
    cmpq        %rbx, %rbp
    jl          .L_k_loop2

    vmovupd %ymm0, (%rdi,%rdx,8)
    addq    $4, %rdx
    jmp     .L_j_loop2

.L_j_remainder2:
    cmpq    %r12, %rdx
    jge     .L_i_loop2_next

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
    leaq    (%r9,%rdx,8), %r8 /* D_ptr_rem */

.L_k_loop2_rem:
    vmovsd      (%rsi,%rbp,8), %xmm1
    vmovsd      (%r8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq        %rbp
    addq        %rcx, %r8
    cmpq        %rbx, %rbp
    jl          .L_k_loop2_rem

    vmovsd %xmm0, (%rdi,%rdx,8)
    incq   %rdx
    jmp    .L_j_remainder2

.L_i_loop2_next:
    addq    %rax, %rsi
    addq    %rcx, %rdi
    incq    %r11
    cmpq    %r14, %r11
    jl      .L_i_loop2

    /* ============================================================
     * Third GEMM:  G = E * F
     * E: ni x nj, F: nj x nl, G: ni x nl
     * ============================================================ */
    /* Restore E base, F base, G base */
    movq    -56(%rsp), %r8    /* E base */
    movq    %r10, %r9         /* F base (was in r10 after 2nd GEMM) */
    movq    -48(%rsp), %r10   /* G base */

    movq    %r14, %rax
    shlq    $3, %rax          /* stride_E = nj * 8 */
    movq    %r12, %rcx
    shlq    $3, %rcx          /* stride_F = nl * 8, stride_G = nl * 8 */

    movq    %r8,  %rsi        /* row_E = E */
    movq    %r10, %rdi        /* row_G = G */
    xorq    %rbx, %rbx        /* i = 0 */

.L_i_loop3:
    xorq    %rdx, %rdx        /* j = 0 */

.L_j_loop3:
    leaq    4(%rdx), %r11
    cmpq    %r12, %r11
    jg      .L_j_remainder3

    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r9,%rdx,8), %r11 /* F_ptr = F + j*8 */
    xorq    %rbp, %rbp         /* k = 0 */

.L_k_loop3:
    vmovsd      (%rsi,%rbp,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd     (%r11), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq        %rbp
    addq        %rcx, %r11
    cmpq        %r14, %rbp
    jl          .L_k_loop3

    vmovupd %ymm0, (%rdi,%rdx,8)
    addq    $4, %rdx
    jmp     .L_j_loop3

.L_j_remainder3:
    cmpq    %r12, %rdx
    jge     .L_i_loop3_next

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
    leaq    (%r9,%rdx,8), %r11 /* F_ptr_rem */

.L_k_loop3_rem:
    vmovsd      (%rsi,%rbp,8), %xmm1
    vmovsd      (%r11), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq        %rbp
    addq        %rcx, %r11
    cmpq        %r14, %rbp
    jl          .L_k_loop3_rem

    vmovsd %xmm0, (%rdi,%rdx,8)
    incq   %rdx
    jmp    .L_j_remainder3

.L_i_loop3_next:
    addq    %rax, %rsi
    addq    %rcx, %rdi
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L_i_loop3

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
