/*
 * mm2: void mm2(long ni, long nj, long nk, long nl,
 *               double alpha, double beta,
 *               double *tmp, const double *A, const double *B,
 *               const double *C, double *D)
 *
 * Compute: D = alpha * A * B * C + beta * D
 * All matrices are row-major.
 */

    .text
    .globl mm2
    .type mm2, @function

mm2:
    /* Standard prologue: save rbp and callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Dimensions in non-volatile registers */
    movq    %rdi, %rbx          /* ni */
    movq    %rsi, %r12          /* nj */
    movq    %rdx, %r13          /* nk */
    movq    %rcx, %r14          /* nl */

    /* Store alpha, beta and pointers */
    movsd   %xmm0, -8(%rbp)     /* alpha */
    movsd   %xmm1, -16(%rbp)    /* beta */
    movq    %r8, -24(%rbp)      /* tmp */
    movq    %r9, -32(%rbp)      /* A */

    /* B, C, D are passed on the stack */
    movq    16(%rbp), %rax
    movq    %rax, -40(%rbp)     /* B */
    movq    24(%rbp), %rax
    movq    %rax, -48(%rbp)     /* C */
    movq    32(%rbp), %rax
    movq    %rax, -56(%rbp)     /* D */

    /* ---------------------------------------------------------- *
     * 1. Zero the tmp matrix (ni * nj)
     * ---------------------------------------------------------- */
    movq    -24(%rbp), %rdi     /* tmp */
    movq    %rbx, %rax
    imulq   %r12, %rax          /* total = ni * nj */
    testq   %rax, %rax
    jz      .L_zero_done
    xorl    %ecx, %ecx
    xorpd   %xmm0, %xmm0
.L_zero_loop:
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jne     .L_zero_loop
.L_zero_done:

    /* ---------------------------------------------------------- *
     * 2. tmp = A * B   (without alpha yet)
     *    Loop order: i, k, j
     * ---------------------------------------------------------- */
    movq    -32(%rbp), %rax     /* A */
    movq    -24(%rbp), %rdx     /* tmp */
    movq    -40(%rbp), %rcx     /* B */

    xorl    %r8d, %r8d          /* i = 0 */
.L_A_outer:
    cmpq    %rbx, %r8
    jge     .L_A_done

    /* tmp_i = tmp + i*nj */
    movq    %r8, %r9
    imulq   %r12, %r9
    addq    %rdx, %r9

    /* A_i = A + i*nk */
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %rax, %r10

    xorl    %r11d, %r11d        /* k = 0 */
.L_A_k:
    cmpq    %r13, %r11
    jge     .L_A_next_i

    /* a = A_i[k] */
    movsd   (%r10,%r11,8), %xmm0

    /* B_k = B + k*nj */
    movq    %r11, %r15
    imulq   %r12, %r15
    addq    %rcx, %r15

    xorl    %esi, %esi          /* j = 0 */
.L_A_j:
    cmpq    %r12, %rsi
    jge     .L_A_next_k

    /* tmp_i[j] += a * B_k[j] */
    movsd   (%r15,%rsi,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r9,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rsi,8)

    incq    %rsi
    jmp     .L_A_j

.L_A_next_k:
    incq    %r11
    jmp     .L_A_k

.L_A_next_i:
    incq    %r8
    jmp     .L_A_outer
.L_A_done:

    /* ---------------------------------------------------------- *
     * 3. tmp = alpha * tmp
     * ---------------------------------------------------------- */
    movq    -24(%rbp), %rdi     /* tmp */
    movsd   -8(%rbp), %xmm0     /* alpha */
    movq    %rbx, %rax
    imulq   %r12, %rax
    testq   %rax, %rax
    jz      .L_scale_tmp_done
    xorl    %ecx, %ecx
.L_scale_tmp_loop:
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jne     .L_scale_tmp_loop
.L_scale_tmp_done:

    /* ---------------------------------------------------------- *
     * 4. D = beta * D
     * ---------------------------------------------------------- */
    movq    -56(%rbp), %rdi     /* D */
    movsd   -16(%rbp), %xmm0    /* beta */
    movq    %rbx, %rax
    imulq   %r14, %rax          /* ni * nl */
    testq   %rax, %rax
    jz      .L_scale_d_done
    xorl    %ecx, %ecx
.L_scale_d_loop:
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jne     .L_scale_d_loop
.L_scale_d_done:

    /* ---------------------------------------------------------- *
     * 5. D = D + tmp * C   (loop order: i, j, l)
     * ---------------------------------------------------------- */
    movq    -24(%rbp), %rax     /* tmp */
    movq    -48(%rbp), %rcx     /* C */
    movq    -56(%rbp), %rdx     /* D */

    xorl    %r8d, %r8d          /* i = 0 */
.L_C_outer:
    cmpq    %rbx, %r8
    jge     .L_C_done

    /* D_i = D + i*nl */
    movq    %r8, %r9
    imulq   %r14, %r9
    addq    %rdx, %r9

    /* tmp_i = tmp + i*nj */
    movq    %r8, %r10
    imulq   %r12, %r10
    addq    %rax, %r10

    xorl    %r11d, %r11d        /* j = 0 */
.L_C_j:
    cmpq    %r12, %r11
    jge     .L_C_next_i

    /* t = tmp_i[j] */
    movsd   (%r10,%r11,8), %xmm0

    /* C_j = C + j*nl */
    movq    %r11, %r15
    imulq   %r14, %r15
    addq    %rcx, %r15

    xorl    %esi, %esi          /* l = 0 */
.L_C_l:
    cmpq    %r14, %rsi
    jge     .L_C_next_j

    /* D_i[l] += t * C_j[l] */
    movsd   (%r15,%rsi,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r9,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rsi,8)

    incq    %rsi
    jmp     .L_C_l

.L_C_next_j:
    incq    %r11
    jmp     .L_C_j

.L_C_next_i:
    incq    %r8
    jmp     .L_C_outer
.L_C_done:

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
