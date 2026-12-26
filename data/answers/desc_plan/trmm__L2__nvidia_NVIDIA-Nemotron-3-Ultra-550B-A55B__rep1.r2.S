/*
 * trmm - performs B = alpha * A^T * B
 * A is m x m unit lower triangular (diagonal=1, only strictly lower part used)
 * B is m x n, row-major, overwritten
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V AMD64 ABI:
 *   RDI = m, RSI = n, XMM0 = alpha, RDX = A, RCX = B
 */

.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %rbp            /* m */
    movq    %rdx, %r14            /* A pointer */
    movq    %rcx, %r15            /* B pointer */

    /* Compute n_chunks = n / 4, rem = n % 4 */
    movq    %rsi, %rax            /* n */
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                  /* RAX = n/4, RDX = n%4 */
    movq    %rax, %r12            /* n_chunks */
    movq    %rdx, %r13            /* rem */

    /* stride_A = m * 8, stride_B = n * 8 */
    movq    %rbp, %r8
    shlq    $3, %r8               /* stride_A = m * 8 */
    movq    %rsi, %r9
    shlq    $3, %r9               /* stride_B = n * 8 */

    /* Broadcast alpha (XMM0) to YMM0 */
    vbroadcastsd  %xmm0, %ymm0

    /* RBX = i (outer loop index), start at 0 */
    xorq    %rbx, %rbx

.L_outer_loop:
    cmpq    %rbp, %rbx            /* i < m ? */
    jge     .L_outer_done

    /* base_B_i = B + i * stride_B */
    movq    %rbx, %r10
    imulq   %r9, %r10             /* r10 = i * stride_B */
    addq    %r15, %r10            /* r10 = &B[i][0] */

    /* i8 = i * 8 (byte offset of column i in A) */
    movq    %rbx, %r11
    shlq    $3, %r11              /* r11 = i * 8 */

    /* Vector chunk loop over c = 0 .. n_chunks-1 */
    xorq    %rsi, %rsi            /* c = 0 */

.L_chunk_loop:
    cmpq    %r12, %rsi
    jge     .L_chunk_done

    /* chunk_offset = c * 32 */
    movq    %rsi, %rdi
    shlq    $5, %rdi              /* rdi = c * 32 */

    /* Load B[i][chunk] -> YMM1 */
    vmovupd (%r10,%rdi), %ymm1

    /* Inner loop k = i+1 .. m-1 */
    movq    %rbx, %rax
    incq    %rax                  /* k = i+1 */
    cmpq    %rbp, %rax
    jge     .L_k_done

.L_k_loop:
    /* Address of A[k][i]: A + k * stride_A + i8 */
    movq    %rax, %rcx
    imulq   %r8, %rcx             /* k * stride_A */
    addq    %r14, %rcx            /* + A base */
    addq    %r11, %rcx            /* + i8 */
    vbroadcastsd (%rcx), %ymm2    /* broadcast A[k][i] */

    /* Address of B[k][chunk]: B + k * stride_B + chunk_offset */
    movq    %rax, %rcx
    imulq   %r9, %rcx             /* k * stride_B */
    addq    %r15, %rcx            /* + B base */
    vmovupd (%rcx,%rdi), %ymm3    /* load B[k][chunk] */

    /* FMA: YMM1 = YMM1 + YMM2 * YMM3 */
    vfmadd231pd %ymm3, %ymm2, %ymm1

    incq    %rax
    cmpq    %rbp, %rax
    jl      .L_k_loop

.L_k_done:
    /* Scale by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i][chunk] */
    vmovupd %ymm1, (%r10,%rdi)

    incq    %rsi
    jmp     .L_chunk_loop

.L_chunk_done:
    /* Remainder columns (scalar) */
    testq   %r13, %r13
    jz      .L_rem_done

    /* col_base = 4 * n_chunks (column index) */
    movq    %r12, %rax
    shlq    $2, %rax              /* rax = 4 * n_chunks */
    xorq    %rsi, %rsi            /* j = 0 */

.L_rem_loop:
    cmpq    %r13, %rsi
    jge     .L_rem_done

    /* col_offset = (col_base + j) * 8 */
    movq    %rax, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi              /* rdi = col_offset in bytes */

    /* Load B[i][col] -> XMM1 */
    movsd   (%r10,%rdi), %xmm1

    /* Inner loop k = i+1 .. m-1 */
    movq    %rbx, %rax
    incq    %rax                  /* k = i+1 */
    cmpq    %rbp, %rax
    jge     .L_rem_k_done

.L_rem_k_loop:
    /* A[k][i] */
    movq    %rax, %rcx
    imulq   %r8, %rcx             /* k * stride_A */
    addq    %r14, %rcx            /* + A */
    addq    %r11, %rcx            /* + i8 */
    movsd   (%rcx), %xmm2         /* a = A[k][i] */

    /* B[k][col] */
    movq    %rax, %rcx
    imulq   %r9, %rcx             /* k * stride_B */
    addq    %r15, %rcx            /* + B */
    addq    %rdi, %rcx            /* + col_offset */
    movsd   (%rcx), %xmm3         /* b = B[k][col] */

    /* FMA: xmm1 = xmm1 + xmm2 * xmm3 */
    vfmadd231sd %xmm3, %xmm2, %xmm1

    incq    %rax
    cmpq    %rbp, %rax
    jl      .L_rem_k_loop

.L_rem_k_done:
    /* Multiply by alpha */
    mulsd   %xmm0, %xmm1

    /* Store result */
    movsd   %xmm1, (%r10,%rdi)

    incq    %rsi
    jmp     .L_rem_loop

.L_rem_done:
    incq    %rbx
    jmp     .L_outer_loop

.L_outer_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
