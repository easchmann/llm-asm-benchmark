/* mm2.s - x86-64 assembly implementation of mm2 */
.text
.globl mm2
.type mm2, @function
mm2:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (original stack: B, C, D) */
    movq    56(%rsp), %r10    /* B */
    movq    64(%rsp), %r11    /* C */
    movq    72(%rsp), %rbp    /* D */

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */
    movq    %r9, %rbx         /* A */
    /* r8 = tmp, already saved */

    /* Save alpha and beta in non‑volatile XMM registers */
    vmovsd  %xmm0, %xmm8      /* alpha */
    vmovsd  %xmm1, %xmm9      /* beta */

    /* ---------------------------------------------------------
     * Part 1:  tmp = alpha * (A * B)
     * A: ni×nk, B: nk×nj, tmp: ni×nj
     * --------------------------------------------------------- */
    xorl    %edi, %edi        /* i = 0 */
.L1_i:
    cmpq    %r12, %rdi        /* i < ni ? */
    jge     .L1_end

    /* A_row = A + i*nk*8 */
    movq    %rdi, %rax
    imulq   %r14, %rax        /* i*nk */
    shlq    $3, %rax          /* *8 */
    addq    %rbx, %rax        /* A_row */

    /* T_row = tmp + i*nj*8 */
    movq    %rdi, %rcx
    imulq   %r13, %rcx        /* i*nj */
    shlq    $3, %rcx          /* *8 */
    addq    %r8, %rcx         /* T_row */

    xorl    %esi, %esi        /* j = 0 */
.L1_j:
    cmpq    %r13, %rsi        /* j < nj ? */
    jge     .L1_j_end

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx        /* k = 0 */
.L1_k:
    cmpq    %r14, %rdx        /* k < nk ? */
    jge     .L1_k_end

    /* a = A_row[k] */
    movsd   (%rax,%rdx,8), %xmm1

    /* B[k][j] address = B + (k*nj + j)*8 */
    movq    %rdx, %r9
    imulq   %r13, %r9         /* k*nj */
    addq    %rsi, %r9         /* + j */
    shlq    $3, %r9           /* *8 */
    movsd   (%r10,%r9), %xmm2 /* B[k][j] */

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L1_k
.L1_k_end:

    /* tmp[i][j] = alpha * sum */
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, (%rcx,%rsi,8)

    incq    %rsi
    jmp     .L1_j
.L1_j_end:
    incq    %rdi
    jmp     .L1_i
.L1_end:

    /* ---------------------------------------------------------
     * Part 2:  D = beta*D + (tmp * C)
     * tmp: ni×nj, C: nj×nl, D: ni×nl
     * --------------------------------------------------------- */
    xorl    %edi, %edi        /* i = 0 */
.L2_i:
    cmpq    %r12, %rdi        /* i < ni ? */
    jge     .L2_end

    /* T_row = tmp + i*nj*8 */
    movq    %rdi, %rax
    imulq   %r13, %rax        /* i*nj */
    shlq    $3, %rax
    addq    %r8, %rax         /* T_row */

    /* D_row = D + i*nl*8 */
    movq    %rdi, %r9
    imulq   %r15, %r9         /* i*nl */
    shlq    $3, %r9
    addq    %rbp, %r9         /* D_row */

    xorl    %esi, %esi        /* l = 0 */
.L2_l:
    cmpq    %r15, %rsi        /* l < nl ? */
    jge     .L2_l_end

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx        /* j = 0 */
.L2_j:
    cmpq    %r13, %rdx        /* j < nj ? */
    jge     .L2_j_end

    /* t = tmp[i][j] */
    movsd   (%rax,%rdx,8), %xmm1

    /* C[j][l] = C + (j*nl + l)*8 */
    movq    %rdx, %rcx
    imulq   %r15, %rcx        /* j*nl */
    addq    %rsi, %rcx        /* + l */
    shlq    $3, %rcx          /* *8 */
    movsd   (%r11,%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L2_j
.L2_j_end:

    /* D_row[l] = beta * D_row[l] + sum */
    movsd   (%r9,%rsi,8), %xmm1
    mulsd   %xmm9, %xmm1      /* beta * D */
    addsd   %xmm0, %xmm1      /* + sum */
    movsd   %xmm1, (%r9,%rsi,8)

    incq    %rsi
    jmp     .L2_l
.L2_l_end:
    incq    %rdi
    jmp     .L2_i
.L2_end:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm2, .-mm2
