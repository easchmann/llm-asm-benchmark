/*
 * mm2 implementation using AVX2 (no FMA, using separate mul/add)
 * Computes: tmp = alpha * A * B; D = beta * D + tmp * C
 * A: ni x nk, B: nk x nj, tmp: ni x nj, C: nj x nl, D: ni x nl (in/out)
 * All matrices row-major.
 */

.section .text
.align 16
.globl mm2
.type mm2, @function

mm2:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment for sizes (callee-saved) */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */

    /* Load stack arguments: B, C, D */
    /* After 6 pushes, stack layout:
     * 0(%rsp): saved rbx
     * 8(%rsp): saved rbp
     * 16(%rsp): saved r12
     * 24(%rsp): saved r13
     * 32(%rsp): saved r14
     * 40(%rsp): saved r15
     * 48(%rsp): return address
     * 56(%rsp): B
     * 64(%rsp): C
     * 72(%rsp): D
     */
    movq    56(%rsp), %r10    /* B */
    movq    64(%rsp), %r11    /* C */
    movq    72(%rsp), %rdx    /* D */

    /* Save D on stack to free %rdx for scratch */
    pushq   %rdx

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0        /* alpha */
    vbroadcastsd  %xmm1, %ymm1        /* beta */

    /* Zero vector for clearing tmp */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* ------------------------------------------------------------------ *
     * Phase 1: Zero tmp (ni x nj)                                        *
     * ------------------------------------------------------------------ */
    movq    %r8, %rax           /* tmp_row = tmp base */
    xorq    %rbx, %rbx          /* i = 0 */

zero_i_loop:
    xorq    %rcx, %rcx          /* j_byte = 0 */
    movq    %r13, %rdx          /* nj */
    shrq    $2, %rdx            /* nj/4 */
    testq   %rdx, %rdx
    jz      zero_rem

zero_vec_loop:
    vmovupd %ymm2, (%rax,%rcx)  /* store 4 zeros */
    addq    $32, %rcx
    decq    %rdx
    jnz     zero_vec_loop

zero_rem:
    movq    %r13, %rdx
    andq    $3, %rdx            /* nj % 4 */
    jz      zero_row_done
    xorq    %rsi, %rsi          /* zero scalar */

zero_scalar_loop:
    movq    %rsi, (%rax,%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     zero_scalar_loop

zero_row_done:
    leaq    (%rax,%r13,8), %rax /* tmp_row += nj*8 */
    incq    %rbx
    cmpq    %r12, %rbx
    jne     zero_i_loop

    /* ------------------------------------------------------------------ *
     * Phase 2: tmp = alpha * A * B                                        *
     * ------------------------------------------------------------------ */
    movq    %r8, %rax           /* tmp_row = tmp base */
    movq    %r9, %rsi           /* A_row = A base */
    xorq    %rbx, %rbx          /* i = 0 */

i_loop:
    movq    %r10, %rdi          /* B_row = B base */
    xorq    %rbp, %rbp          /* k = 0 */

k_loop:
    /* Load a = A[i][k], broadcast and scale by alpha */
    vbroadcastsd  (%rsi,%rbp,8), %ymm2
    vmulpd        %ymm0, %ymm2, %ymm2   /* ymm2 = alpha * a */

    /* Vectorized j loop (step 4) */
    xorq    %rcx, %rcx
    movq    %r13, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      j_rem

j_vec_loop:
    vmovupd (%rdi,%rcx), %ymm3        /* B[k][j:j+4] */
    vmovupd (%rax,%rcx), %ymm4        /* tmp[i][j:j+4] */
    vmulpd  %ymm2, %ymm3, %ymm5       /* ymm5 = alpha*a * B */
    vaddpd  %ymm5, %ymm4, %ymm4       /* tmp += ... */
    vmovupd %ymm4, (%rax,%rcx)        /* store */
    addq    $32, %rcx
    decq    %rdx
    jnz     j_vec_loop

j_rem:
    movq    %r13, %rdx
    andq    $3, %rdx
    jz      k_next
    /* Scalar remainder: extract low 64 bits of ymm2 */
    vmovsd  %xmm2, %xmm5

j_scalar_loop:
    vmovsd  (%rdi,%rcx), %xmm6
    vmovsd  (%rax,%rcx), %xmm7
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rax,%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     j_scalar_loop

k_next:
    leaq    (%rdi,%r13,8), %rdi       /* B_row += nj*8 */
    incq    %rbp
    cmpq    %r14, %rbp
    jne     k_loop

    leaq    (%rax,%r13,8), %rax       /* tmp_row += nj*8 */
    leaq    (%rsi,%r14,8), %rsi       /* A_row += nk*8 */
    incq    %rbx
    cmpq    %r12, %rbx
    jne     i_loop

    /* ------------------------------------------------------------------ *
     * Phase 3: D = beta * D                                               *
     * ------------------------------------------------------------------ */
    popq    %rdx                /* restore D base */
    movq    %rdx, %rdi          /* D_row = D base */
    xorq    %rbx, %rbx          /* i = 0 */

scale_i_loop:
    xorq    %rcx, %rcx          /* l_byte = 0 */
    movq    %r15, %rax          /* nl */
    shrq    $2, %rax
    testq   %rax, %rax
    jz      scale_rem

scale_vec_loop:
    vmovupd (%rdi,%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     scale_vec_loop

scale_rem:
    movq    %r15, %rax
    andq    $3, %rax
    jz      scale_row_done

scale_scalar_loop:
    vmovsd  (%rdi,%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     scale_scalar_loop

scale_row_done:
    leaq    (%rdi,%r15,8), %rdi /* D_row += nl*8 */
    incq    %rbx
    cmpq    %r12, %rbx
    jne     scale_i_loop

    /* ------------------------------------------------------------------ *
     * Phase 4: D += tmp * C                                               *
     * ------------------------------------------------------------------ */
    movq    %r8, %rax           /* tmp_ptr = tmp base */
    movq    %rdx, %rdi          /* D_row = D base */
    xorq    %rbx, %rbx          /* i = 0 */

acc_i_loop:
    movq    %r11, %rsi          /* C_row = C base */
    xorq    %rbp, %rbp          /* k = 0 */

acc_k_loop:
    vbroadcastsd  (%rax), %ymm2 /* broadcast tmp[i][k] */

    /* Vectorized l loop */
    xorq    %rcx, %rcx
    movq    %r15, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      acc_l_rem

acc_l_vec:
    vmovupd (%rsi,%rcx), %ymm3  /* C[k][l:l+4] */
    vmovupd (%rdi,%rcx), %ymm4  /* D[i][l:l+4] */
    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rcx)
    addq    $32, %rcx
    decq    %rdx
    jnz     acc_l_vec

acc_l_rem:
    movq    %r15, %rdx
    andq    $3, %rdx
    jz      acc_k_next
    vmovsd  %xmm2, %xmm5        /* scalar tmp */

acc_l_scalar:
    vmovsd  (%rsi,%rcx), %xmm6
    vmovsd  (%rdi,%rcx), %xmm7
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     acc_l_scalar

acc_k_next:
    addq    $8, %rax            /* next tmp element in row */
    leaq    (%rsi,%r15,8), %rsi /* next C row */
    incq    %rbp
    cmpq    %r13, %rbp
    jne     acc_k_loop

    leaq    (%rdi,%r15,8), %rdi /* next D row */
    incq    %rbx
    cmpq    %r12, %rbx
    jne     acc_i_loop

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
