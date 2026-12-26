.globl mm2
.type mm2,@function
mm2:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (B, C, D) after the 6 pushes (48 bytes).
       Original stack: return address at (%rsp), 7th arg at 8(%rsp), 8th at 16(%rsp), 9th at 24(%rsp).
       After 6 pushes, new %rsp = old_%rsp - 48.
       So B at 56(%rsp), C at 64(%rsp), D at 72(%rsp). */
    movq    56(%rsp), %r10          /* B */
    movq    64(%rsp), %r11          /* C */
    movq    72(%rsp), %r12          /* D */

    /* Broadcast alpha and beta to full YMM registers */
    vbroadcastsd  %xmm0, %ymm0      /* alpha */
    vbroadcastsd  %xmm1, %ymm1      /* beta */

    /* Register assignment for first kernel (tmp = alpha * A * B):
       %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
       %r8  = tmp, %r9 = A, %r10 = B, %r11 = C (will be reused), %r12 = D
       %r13 = i, %r14 = k, %r15 = j_base
       %rbp = A_row_base, %r11 = tmp_row_base (reusing %r11)
       %rbx = nj_stride (nj*8), %rax = temporary for nk_stride
    */

    /* Precompute nj_stride = nj * 8 */
    movq    %rsi, %rbx
    shlq    $3, %rbx                /* %rbx = nj_stride */

    /* Initialize row bases */
    movq    %r9, %rbp               /* A_row_base = A */
    movq    %r8, %r11               /* tmp_row_base = tmp */
    xorq    %r13, %r13              /* i = 0 */

.Lloop_i1:
    /* Compute limit for vectorized j loop: largest multiple of 16 <= nj */
    movq    %rsi, %rax
    andq    $-16, %rax              /* %rax = limit */
    xorq    %r15, %r15              /* j_base = 0 */

.Lloop_j1:
    /* Zero 4 accumulators (16 columns) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    /* k loop */
    xorq    %r14, %r14              /* k = 0 */
    movq    %r10, %rax              /* B_row_base = B */

.Lloop_k1:
    /* Load a_ik = A[i*nk + k] and broadcast */
    vmovsd  (%rbp,%r14,8), %xmm10
    vbroadcastsd %xmm10, %ymm10

    /* Load 4 vectors from B (each 4 doubles = 32 bytes) */
    vmovupd (%rax,%r15,8), %ymm6
    vmovupd 32(%rax,%r15,8), %ymm7
    vmovupd 64(%rax,%r15,8), %ymm8
    vmovupd 96(%rax,%r15,8), %ymm9

    /* FMA: acc += a_ik * B_vec */
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm10, %ymm7, %ymm3
    vfmadd231pd %ymm10, %ymm8, %ymm4
    vfmadd231pd %ymm10, %ymm9, %ymm5

    /* Next k */
    incq    %r14
    addq    %rbx, %rax              /* B_row_base += nj_stride */
    cmpq    %rdx, %r14              /* %rdx = nk */
    jl      .Lloop_k1

    /* Multiply accumulators by alpha */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5

    /* Store to tmp */
    vmovupd %ymm2, (%r11,%r15,8)
    vmovupd %ymm3, 32(%r11,%r15,8)
    vmovupd %ymm4, 64(%r11,%r15,8)
    vmovupd %ymm5, 96(%r11,%r15,8)

    /* Next j_base (16 columns) */
    addq    $16, %r15
    cmpq    %rax, %r15              /* %rax = limit */
    jl      .Lloop_j1

    /* Remainder columns (scalar) */
    movq    %rax, %r15              /* j_base = limit */
.Lloop_j1_rem:
    cmpq    %rsi, %r15
    jge     .Ldone_j1_rem

    vxorpd  %xmm2, %xmm2, %xmm2
    xorq    %r14, %r14
    movq    %r10, %rax              /* B_row_base = B */
.Lloop_k1_rem:
    vmovsd  (%rbp,%r14,8), %xmm3
    vmulsd  (%rax,%r15,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %rbx, %rax
    incq    %r14
    cmpq    %rdx, %r14
    jl      .Lloop_k1_rem

    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r15,8)
    incq    %r15
    jmp     .Lloop_j1_rem
.Ldone_j1_rem:

    /* Advance row bases for next i */
    movq    %rdx, %rax
    shlq    $3, %rax                /* nk_stride = nk*8 */
    addq    %rax, %rbp              /* A_row_base += nk_stride */
    addq    %rbx, %r11              /* tmp_row_base += nj_stride */

    incq    %r13
    cmpq    %rdi, %r13              /* %rdi = ni */
    jl      .Lloop_i1

    /* Reload C (overwritten in %r11) from stack */
    movq    64(%rsp), %r11          /* C */

    /* ================================================================
       Second kernel: D = beta * D + tmp * C
       %rdi = ni, %rsi = nj, %rcx = nl
       %r8 = tmp, %r11 = C, %r12 = D
       %r13 = i, %r14 = j, %r15 = l_base
       %rbp = D_row_base, %r10 = tmp_row_base
       %rax = nl_stride, %rbx = nj_stride (still valid)
       %rdx, %r9 = temporaries
    ================================================================ */

    /* Precompute nl_stride = nl * 8 */
    movq    %rcx, %rax
    shlq    $3, %rax                /* %rax = nl_stride */

    xorq    %r13, %r13              /* i = 0 */
    movq    %r12, %rbp              /* D_row_base = D */
    movq    %r8, %r10               /* tmp_row_base = tmp */

.Lloop_i2:
    /* Limit for vectorized l loop */
    movq    %rcx, %rdx
    andq    $-16, %rdx              /* %rdx = limit */
    xorq    %r15, %r15              /* l_base = 0 */

.Lloop_l2:
    /* Load D vectors and multiply by beta */
    vmovupd (%rbp,%r15,8), %ymm2
    vmovupd 32(%rbp,%r15,8), %ymm3
    vmovupd 64(%rbp,%r15,8), %ymm4
    vmovupd 96(%rbp,%r15,8), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    /* j loop */
    xorq    %r14, %r14              /* j = 0 */
.Lloop_j2:
    /* Load tmp[i][j] and broadcast */
    vmovsd  (%r10,%r14,8), %xmm11
    vbroadcastsd %xmm11, %ymm11

    /* Compute C_row_base = C + j*nl_stride + l_base*8 */
    movq    %r14, %r9
    imulq   %rax, %r9               /* %r9 = j * nl_stride */
    addq    %r11, %r9               /* + C base */
    addq    %r15, %r9
    shlq    $3, %r9                 /* %r9 = C + j*nl_stride + l_base*8 */

    /* Load 4 vectors from C */
    vmovupd (%r9), %ymm6
    vmovupd 32(%r9), %ymm7
    vmovupd 64(%r9), %ymm8
    vmovupd 96(%r9), %ymm9

    /* FMA: acc += tmp_ij * C_vec */
    vfmadd231pd %ymm11, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm3
    vfmadd231pd %ymm11, %ymm8, %ymm4
    vfmadd231pd %ymm11, %ymm9, %ymm5

    incq    %r14
    cmpq    %rsi, %r14
    jl      .Lloop_j2

    /* Store accumulators to D */
    vmovupd %ymm2, (%rbp,%r15,8)
    vmovupd %ymm3, 32(%rbp,%r15,8)
    vmovupd %ymm4, 64(%rbp,%r15,8)
    vmovupd %ymm5, 96(%rbp,%r15,8)

    addq    $16, %r15
    cmpq    %rdx, %r15              /* %rdx = limit */
    jl      .Lloop_l2

    /* Remainder columns (scalar) */
    movq    %rdx, %r15              /* l_base = limit */
.Lloop_l2_rem:
    cmpq    %rcx, %r15
    jge     .Ldone_l2_rem

    vmovsd  (%rbp,%r15,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta * D */
    xorq    %r14, %r14
.Lloop_j2_rem:
    vmovsd  (%r10,%r14,8), %xmm3    /* tmp_ij */
    /* C[j*nl + l] */
    movq    %r14, %r9
    imulq   %rax, %r9
    addq    %r11, %r9
    addq    %r15, %r9
    shlq    $3, %r9
    vmulsd  (%r9), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r14
    cmpq    %rsi, %r14
    jl      .Lloop_j2_rem

    vmovsd  %xmm2, (%rbp,%r15,8)
    incq    %r15
    jmp     .Lloop_l2_rem
.Ldone_l2_rem:

    /* Advance row bases for next i */
    addq    %rax, %rbp              /* D_row_base += nl_stride */
    addq    %rbx, %r10              /* tmp_row_base += nj_stride */

    incq    %r13
    cmpq    %rdi, %r13
    jl      .Lloop_i2

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
