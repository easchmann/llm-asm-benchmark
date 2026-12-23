.section .text
.globl mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers and set up frame pointer */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save register arguments (System V: rdi, rsi, rdx, rcx, r8, r9) */
    movq    %rdi, -64(%rbp)    /* ni */
    movq    %rsi, -72(%rbp)    /* nj */
    movq    %rdx, -80(%rbp)    /* nk */
    movq    %rcx, -88(%rbp)    /* nl */
    movq    %r8,  -96(%rbp)    /* nm */
    movq    %r9, -104(%rbp)    /* E */

    /* Load stack arguments (7th onward) */
    movq    16(%rbp), %r10     /* A */
    movq    24(%rbp), %r11     /* B */
    movq    32(%rbp), %r12     /* F */
    movq    40(%rbp), %r13     /* C */
    movq    48(%rbp), %r14     /* D */
    movq    56(%rbp), %r15     /* G */

    /* ================================================================
     * First multiplication:  E = A * B
     * A: ni x nk,  B: nk x nj,  E: ni x nj
     * ================================================================ */
    movq    -64(%rbp), %r8     /* I = ni */
    movq    -72(%rbp), %rsi    /* J = nj */
    movq    -80(%rbp), %rdi    /* K = nk */
    movq    16(%rbp), %r10     /* Y_base = A */
    movq    24(%rbp), %r11     /* Z_base = B */
    movq    -104(%rbp), %r12   /* X_base = E */

    /* Strides in bytes */
    movq    %rsi, %rcx
    salq    $3, %rcx           /* stride_Z_X = J*8 */
    movq    %rdi, %rdx
    salq    $3, %rdx           /* stride_Y = K*8 */

    /* Vectorized column limit (J rounded down to multiple of 4) */
    movq    %rsi, %r9
    andq    $-4, %r9           /* J_vec */

    /* Row base pointers */
    movq    %r10, %r14         /* Y_row_base = A */
    /* X_row_base stays in %r12 (E) */
    /* Z_row_base (%r15) will be set per k-loop */

    xorq    %rax, %rax         /* i = 0 */
.L1_i_loop:
    cmpq    %r8, %rax
    jge     .L1_i_done

    /* Vectorized j-loop (step 4) */
    xorq    %rbx, %rbx
    jmp     .L1_j_vec_check
.L1_j_vec_loop:
    vxorpd  %ymm0, %ymm0, %ymm0          /* accumulator = 0 */

    movq    %r11, %r15                    /* Z_row_base = Z_base */
    xorq    %r13, %r13                    /* k = 0 */
.L1_k_loop:
    cmpq    %rdi, %r13
    jge     .L1_k_done

    vbroadcastsd (%r14, %r13, 8), %ymm1   /* broadcast A[i,k] */
    vmovupd      (%r15, %rbx, 8), %ymm2   /* load 4 doubles from B[k, j_block] */
    vmulpd       %ymm1, %ymm2, %ymm3
    vaddpd       %ymm3, %ymm0, %ymm0      /* acc += a * b_vec */

    incq    %r13
    addq    %rcx, %r15                    /* Z_row_base += stride_Z_X */
    jmp     .L1_k_loop
.L1_k_done:
    vmovupd %ymm0, (%r12, %rbx, 8)        /* store to E[i, j_block] */

    addq    $4, %rbx
.L1_j_vec_check:
    cmpq    %r9, %rbx
    jl      .L1_j_vec_loop

    /* Scalar cleanup for remaining columns (nj % 4) */
    movq    %r9, %rbx                     /* j = J_vec */
    jmp     .L1_j_cleanup_check
.L1_j_cleanup_loop:
    vxorpd  %xmm0, %xmm0, %xmm0           /* scalar accumulator */
    movq    %r11, %r15                    /* Z_row_base = Z_base */
    xorq    %r13, %r13                    /* k = 0 */
.L1_k_cleanup_loop:
    cmpq    %rdi, %r13
    jge     .L1_k_cleanup_done
    vmovsd      (%r14, %r13, 8), %xmm1    /* A[i,k] */
    vmovsd      (%r15, %rbx, 8), %xmm2    /* B[k,j] */
    vmulsd      %xmm1, %xmm2, %xmm3
    vaddsd      %xmm3, %xmm0, %xmm0
    incq        %r13
    addq        %rcx, %r15
    jmp         .L1_k_cleanup_loop
.L1_k_cleanup_done:
    vmovsd      %xmm0, (%r12, %rbx, 8)    /* store to E[i,j] */
    incq        %rbx
.L1_j_cleanup_check:
    cmpq    %rsi, %rbx
    jl      .L1_j_cleanup_loop

    /* Advance to next row */
    addq    %rdx, %r14                    /* Y_row_base += stride_Y */
    addq    %rcx, %r12                    /* X_row_base += stride_Z_X */
    incq    %rax
    jmp     .L1_i_loop
.L1_i_done:

    /* ================================================================
     * Second multiplication:  F = C * D
     * C: nj x nm,  D: nm x nl,  F: nj x nl
     * ================================================================ */
    movq    -72(%rbp), %r8     /* I = nj */
    movq    -88(%rbp), %rsi    /* J = nl */
    movq    -96(%rbp), %rdi    /* K = nm */
    movq    40(%rbp), %r10     /* Y_base = C */
    movq    48(%rbp), %r11     /* Z_base = D */
    movq    32(%rbp), %r12     /* X_base = F */

    movq    %rsi, %rcx
    salq    $3, %rcx           /* stride_Z_X = J*8 */
    movq    %rdi, %rdx
    salq    $3, %rdx           /* stride_Y = K*8 */

    movq    %rsi, %r9
    andq    $-4, %r9           /* J_vec */

    movq    %r10, %r14         /* Y_row_base = C */
    /* X_row_base in %r12 (F) */

    xorq    %rax, %rax
.L2_i_loop:
    cmpq    %r8, %rax
    jge     .L2_i_done

    xorq    %rbx, %rbx
    jmp     .L2_j_vec_check
.L2_j_vec_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %r15
    xorq    %r13, %r13
.L2_k_loop:
    cmpq    %rdi, %r13
    jge     .L2_k_done
    vbroadcastsd (%r14, %r13, 8), %ymm1
    vmovupd      (%r15, %rbx, 8), %ymm2
    vmulpd       %ymm1, %ymm2, %ymm3
    vaddpd       %ymm3, %ymm0, %ymm0
    incq         %r13
    addq         %rcx, %r15
    jmp          .L2_k_loop
.L2_k_done:
    vmovupd %ymm0, (%r12, %rbx, 8)
    addq    $4, %rbx
.L2_j_vec_check:
    cmpq    %r9, %rbx
    jl      .L2_j_vec_loop

    movq    %r9, %rbx
    jmp     .L2_j_cleanup_check
.L2_j_cleanup_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %r15
    xorq    %r13, %r13
.L2_k_cleanup_loop:
    cmpq    %rdi, %r13
    jge     .L2_k_cleanup_done
    vmovsd      (%r14, %r13, 8), %xmm1
    vmovsd      (%r15, %rbx, 8), %xmm2
    vmulsd      %xmm1, %xmm2, %xmm3
    vaddsd      %xmm3, %xmm0, %xmm0
    incq        %r13
    addq        %rcx, %r15
    jmp         .L2_k_cleanup_loop
.L2_k_cleanup_done:
    vmovsd      %xmm0, (%r12, %rbx, 8)
    incq        %rbx
.L2_j_cleanup_check:
    cmpq    %rsi, %rbx
    jl      .L2_j_cleanup_loop

    addq    %rdx, %r14
    addq    %rcx, %r12
    incq    %rax
    jmp     .L2_i_loop
.L2_i_done:

    /* ================================================================
     * Third multiplication:  G = E * F
     * E: ni x nj,  F: nj x nl,  G: ni x nl
     * ================================================================ */
    movq    -64(%rbp), %r8      /* I = ni */
    movq    -88(%rbp), %rsi     /* J = nl */
    movq    -72(%rbp), %rdi     /* K = nj */
    movq    -104(%rbp), %r10    /* Y_base = E */
    movq    32(%rbp), %r11      /* Z_base = F */
    movq    56(%rbp), %r12      /* X_base = G */

    movq    %rsi, %rcx
    salq    $3, %rcx            /* stride_Z_X = J*8 */
    movq    %rdi, %rdx
    salq    $3, %rdx            /* stride_Y = K*8 */

    movq    %rsi, %r9
    andq    $-4, %r9            /* J_vec */

    movq    %r10, %r14          /* Y_row_base = E */
    /* X_row_base in %r12 (G) */

    xorq    %rax, %rax
.L3_i_loop:
    cmpq    %r8, %rax
    jge     .L3_i_done

    xorq    %rbx, %rbx
    jmp     .L3_j_vec_check
.L3_j_vec_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %r15
    xorq    %r13, %r13
.L3_k_loop:
    cmpq    %rdi, %r13
    jge     .L3_k_done
    vbroadcastsd (%r14, %r13, 8), %ymm1
    vmovupd      (%r15, %rbx, 8), %ymm2
    vmulpd       %ymm1, %ymm2, %ymm3
    vaddpd       %ymm3, %ymm0, %ymm0
    incq         %r13
    addq         %rcx, %r15
    jmp          .L3_k_loop
.L3_k_done:
    vmovupd %ymm0, (%r12, %rbx, 8)
    addq    $4, %rbx
.L3_j_vec_check:
    cmpq    %r9, %rbx
    jl      .L3_j_vec_loop

    movq    %r9, %rbx
    jmp     .L3_j_cleanup_check
.L3_j_cleanup_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %r15
    xorq    %r13, %r13
.L3_k_cleanup_loop:
    cmpq    %rdi, %r13
    jge     .L3_k_cleanup_done
    vmovsd      (%r14, %r13, 8), %xmm1
    vmovsd      (%r15, %rbx, 8), %xmm2
    vmulsd      %xmm1, %xmm2, %xmm3
    vaddsd      %xmm3, %xmm0, %xmm0
    incq        %r13
    addq        %rcx, %r15
    jmp         .L3_k_cleanup_loop
.L3_k_cleanup_done:
    vmovsd      %xmm0, (%r12, %rbx, 8)
    incq        %rbx
.L3_j_cleanup_check:
    cmpq    %rsi, %rbx
    jl      .L3_j_cleanup_loop

    addq    %rdx, %r14
    addq    %rcx, %r12
    incq    %rax
    jmp     .L3_i_loop
.L3_i_done:

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
