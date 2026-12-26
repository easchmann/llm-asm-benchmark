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

    /* Save m in RBP (callee-saved) */
    movq    %rdi, %rbp            /* m */

    /* Compute n_chunks = n / 4, rem = n % 4 */
    movq    %rsi, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                  /* RAX = n/4, RDX = n%4 */
    movq    %rax, %r13            /* n_chunks */
    movq    %rdx, %r14            /* rem */

    /* stride_A = m * 8, stride_B = n * 8 */
    movq    %rdi, %r8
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
    addq    %rcx, %r10            /* r10 = &B[i][0] */

    /* i8 = i * 8 (byte offset of column i in A) */
    movq    %rbx, %r11
    shlq    $3, %r11              /* r11 = i * 8 */

    /* Vector chunk loop over c = 0 .. n_chunks-1 */
    xorq    %r12, %r12            /* c = 0 */
    cmpq    %r13, %r12
    jge     .L_chunk_done         /* skip if n_chunks == 0 */

.L_chunk_loop:
    /* chunk_offset = c * 32, keep in RSI for k-loop */
    movq    %r12, %rsi
    shlq    $5, %rsi              /* rsi = c * 32 */

    /* Load B[i][chunk] -> YMM1 */
    vmovupd (%r10,%rsi), %ymm1

    /* Inner loop k = i+1 .. m-1 */
    movq    %rbx, %r15
    incq    %r15                  /* k = i+1 */
    cmpq    %rbp, %r15
    jge     .L_k_done             /* if i+1 >= m, skip */

.L_k_loop:
    /* Address of A[k][i]: A + k * stride_A + i8 */
    movq    %r15, %rax
    imulq   %r8, %rax             /* k * stride_A */
    addq    %rdx, %rax            /* + A base */
    addq    %r11, %rax            /* + i8 */
    vbroadcastsd (%rax), %ymm2    /* broadcast A[k][i] */

    /* Address of B[k][chunk]: B + k * stride_B + chunk_offset */
    movq    %r15, %rdi
    imulq   %r9, %rdi             /* k * stride_B */
    addq    %rcx, %rdi            /* + B base */
    vmovupd (%rdi,%rsi), %ymm3    /* load B[k][chunk] */

    /* FMA: YMM1 = YMM1 + YMM2 * YMM3 */
    vfmadd231pd %ymm3, %ymm2, %ymm1

    incq    %r15
    cmpq    %rbp, %r15
    jl      .L_k_loop

.L_k_done:
    /* Scale by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i][chunk] */
    vmovupd %ymm1, (%r10,%rsi)

    incq    %r12
    cmpq    %r13, %r12
    jl      .L_chunk_loop

.L_chunk_done:
    /* Remainder columns (scalar) */
    testq   %r14, %r14
    jz      .L_rem_done

    /* col_base = 4 * n_chunks (column index) */
    movq    %r13, %rax
    shlq    $2, %rax              /* rax = 4 * n_chunks */
    xorq    %r15, %r15            /* j = 0 */
    cmpq    %r14, %r15
    jge     .L_rem_done

.L_rem_loop:
    /* col_offset = (col_base + j) * 8 */
    movq    %rax, %r12
    addq    %r15, %r12
    shlq    $3, %r12              /* r12 = col_offset in bytes */

    /* Load B[i][col] -> XMM1 */
    movsd   (%r10,%r12), %xmm1

    /* Inner loop k = i+1 .. m-1 */
    movq    %rbx, %rdi
    incq    %rdi                  /* k = i+1 */
    cmpq    %rbp, %rdi
    jge     .L_rem_k_done

.L_rem_k_loop:
    /* A[k][i] */
    movq    %rdi, %rax
    imulq   %r8, %rax             /* k * stride_A */
    addq    %rdx, %rax            /* + A */
    addq    %r11, %rax            /* + i8 */
    movsd   (%rax), %xmm2         /* a = A[k][i] */

    /* B[k][col] */
    movq    %rdi, %rax
    imulq   %r9, %rax             /* k * stride_B */
    addq    %rcx, %rax            /* + B */
    addq    %r12, %rax            /* + col_offset */
    movsd   (%rax), %xmm3         /* b = B[k][col] */

    /* FMA: xmm1 = xmm1 + xmm2 * xmm3 */
    vfmadd231sd %xmm3, %xmm2, %xmm1

    incq    %rdi
    cmpq    %rbp, %rdi
    jl      .L_rem_k_loop

.L_rem_k_done:
    /* Multiply by alpha */
    mulsd   %xmm0, %xmm1

    /* Store result */
    movsd   %xmm1, (%r10,%r12)

    incq    %r15
    cmpq    %r14, %r15
    jl      .L_rem_loop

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
