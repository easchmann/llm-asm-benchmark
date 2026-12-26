.text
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

    /* Save nl (in rcx) before overwriting rcx */
    subq    $8, %rsp
    movq    %rcx, (%rsp)          # save nl

    /* Load B, C, D from stack (offsets: 6 pushes + 8 bytes = 56 bytes from original rsp) */
    movq    64(%rsp), %r10        # B
    movq    72(%rsp), %r11        # C
    movq    80(%rsp), %r12        # D

    /* Broadcast beta to ymm3 for phase 2 */
    vbroadcastsd  %xmm1, %ymm3

    /* rcx will hold nj & -4 (vector loop limit for phase 1) */
    movq    %rsi, %rcx
    andq    $-4, %rcx

    /* ------------------------------------------------------------
     * Phase 1: tmp = alpha * A * B
     * ------------------------------------------------------------ */
    xorq    %rbx, %rbx            # i = 0
.Lphase1_i_loop:
    cmpq    %rdi, %rbx
    jge     .Lphase1_done

    /* r13 = tmp + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r13

    /* Zero tmp row i */
    vxorps  %ymm4, %ymm4, %ymm4   # zero vector (do not overwrite xmm0 = alpha)
    xorq    %rax, %rax
    testq   %rcx, %rcx
    je      .Lphase1_zero_scalar
.Lphase1_zero_vec:
    vmovupd %ymm4, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jne     .Lphase1_zero_vec

.Lphase1_zero_scalar:
    cmpq    %rsi, %rax
    jge     .Lphase1_zero_done
.Lphase1_zero_scalar_loop:
    movq    $0, (%r13, %rax, 8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lphase1_zero_scalar_loop

.Lphase1_zero_done:

    /* r14 = A + i * nk * 8 (A is in r9) */
    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r9, %rax, 8), %r14

    /* Loop over k */
    xorq    %rbp, %rbp            # k = 0
.Lphase1_k_loop:
    cmpq    %rdx, %rbp
    jge     .Lphase1_k_done

    /* s = alpha * A[i][k] */
    vmovsd  (%r14, %rbp, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm0 = alpha
    vbroadcastsd %xmm2, %ymm2

    /* r15 = B + k * nj * 8 */
    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%r10, %rax, 8), %r15

    /* Vectorized j loop */
    xorq    %rax, %rax
    testq   %rcx, %rcx
    je      .Lphase1_j_scalar
.Lphase1_j_vec:
    vmovupd (%r15, %rax, 8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13, %rax, 8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jne     .Lphase1_j_vec

.Lphase1_j_scalar:
    cmpq    %rsi, %rax
    jge     .Lphase1_j_done
.Lphase1_j_scalar_loop:
    vmovsd  (%r15, %rax, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13, %rax, 8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lphase1_j_scalar_loop

.Lphase1_j_done:
    incq    %rbp
    jmp     .Lphase1_k_loop

.Lphase1_k_done:
    incq    %rbx
    jmp     .Lphase1_i_loop

.Lphase1_done:

    /* ------------------------------------------------------------
     * Phase 2: D = beta * D + tmp * C
     * ------------------------------------------------------------ */
    /* Restore nl from stack */
    movq    (%rsp), %rcx
    /* r9 = nl & -4 */
    movq    %rcx, %r9
    andq    $-4, %r9

    xorq    %rbx, %rbx            # i = 0
.Lphase2_i_loop:
    cmpq    %rdi, %rbx
    jge     .Lphase2_done

    /* r13 = tmp + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r13

    /* r14 = D + i * nl * 8 */
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14

    /* Scale D row by beta (vector part) */
    xorq    %rax, %rax
    testq   %r9, %r9
    je      .Lphase2_scale_scalar
.Lphase2_scale_vec:
    vmovupd (%r14, %rax, 8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .Lphase2_scale_vec

.Lphase2_scale_scalar:
    cmpq    %rcx, %rax
    jge     .Lphase2_scale_done
.Lphase2_scale_scalar_loop:
    vmovsd  (%r14, %rax, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rax, 8)
    incq    %rax
    cmpq    %rcx, %rax
    jne     .Lphase2_scale_scalar_loop

.Lphase2_scale_done:

    /* Loop over j */
    xorq    %rbp, %rbp            # j = 0
.Lphase2_j_loop:
    cmpq    %rsi, %rbp
    jge     .Lphase2_j_done

    /* t = tmp[i][j] */
    vmovsd  (%r13, %rbp, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* r15 = C + j * nl * 8 */
    movq    %rbp, %rax
    imulq   %rcx, %rax
    leaq    (%r11, %rax, 8), %r15

    /* Vectorized l loop */
    xorq    %rax, %rax
    testq   %r9, %r9
    je      .Lphase2_l_scalar
.Lphase2_l_vec:
    vmovupd (%r15, %rax, 8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r14, %rax, 8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .Lphase2_l_vec

.Lphase2_l_scalar:
    cmpq    %rcx, %rax
    jge     .Lphase2_l_done
.Lphase2_l_scalar_loop:
    vmovsd  (%r15, %rax, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rax, 8)
    incq    %rax
    cmpq    %rcx, %rax
    jne     .Lphase2_l_scalar_loop

.Lphase2_l_done:
    incq    %rbp
    jmp     .Lphase2_j_loop

.Lphase2_j_done:
    incq    %rbx
    jmp     .Lphase2_i_loop

.Lphase2_done:

    /* Epilogue */
    addq    $8, %rsp              # deallocate saved nl
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
