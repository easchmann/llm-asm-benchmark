/* x86-64 assembly implementation of GEMM: C = beta*C + alpha*A*B
   A: ni x nk, B: nk x nj, C: ni x nj, row-major.
   Uses SSE2/AVX/AVX2, no AVX-512.
   AT&T syntax, System V calling convention. */

    .text
    .globl gemm
    .type gemm, @function
gemm:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers for base pointers and sizes */
    movq    %rcx, %rbx          /* C base */
    movq    %r8,  %rbp          /* A base */
    movq    %r9,  %r13          /* B base */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r14          /* nj */
    movq    %rdx, %r15          /* nk */

    /* Broadcast alpha, beta to YMM */
    vbroadcastsd %xmm0, %ymm9   /* alpha broadcast (preserved) */
    vbroadcastsd %xmm1, %ymm8   /* beta broadcast */

    /* Outer loop over rows of C (i) */
    xorl    %edi, %edi          /* i = 0 */
.Li_loop:
    cmpq    %r12, %rdi
    jge     .Lend

    /* Compute pointers to row i of A and C */
    movq    %rdi, %rax
    imulq   %r15, %rax          /* i * nk */
    shlq    $3, %rax            /* *8 */
    addq    %rbp, %rax          /* A_row = A + i*nk*8 */
    movq    %rax, %r8

    movq    %rdi, %rax
    imulq   %r14, %rax          /* i * nj */
    shlq    $3, %rax            /* *8 */
    addq    %rbx, %rax          /* C_row = C + i*nj*8 */
    movq    %rax, %r9

    /* -------------------------------------------------- */
    /* Step 1: C[i][j] = beta * C[i][j] for all j          */
    /* -------------------------------------------------- */
    /* Compute nj / 4 and nj % 4 */
    movq    %r14, %rax
    shrq    $2, %rax            /* count of 4-double blocks */
    movq    %r14, %rdx
    andq    $3, %rdx            /* remainder */

    xorl    %ecx, %ecx          /* j = 0 */
    testq   %rax, %rax
    jz      .Lscale_rem
.Lscale_vec:
    vmovupd (%r9,%rcx,8), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)
    addq    $4, %rcx
    decq    %rax
    jnz     .Lscale_vec
.Lscale_rem:
    testq   %rdx, %rdx
    jz      .Lscale_done
.Lscale_scalar:
    vmovsd  (%r9,%rcx,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rcx,8)
    incq    %rcx
    decq    %rdx
    jnz     .Lscale_scalar
.Lscale_done:

    /* -------------------------------------------------- */
    /* Step 2: accumulate alpha * A[i][k] * B[k][j]        */
    /* -------------------------------------------------- */
    xorl    %r11d, %r11d        /* k = 0 */
.Lk_loop:
    cmpq    %r15, %r11
    jge     .Lk_done

    /* Compute a = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2 /* a = alpha * A[i][k] (xmm9 = alpha) */
    vbroadcastsd %xmm2, %ymm2   /* broadcast a to 4 doubles */

    /* Pointer to B[k][0] */
    movq    %r11, %rax
    imulq   %r14, %rax          /* k * nj */
    shlq    $3, %rax            /* *8 */
    addq    %r13, %rax          /* B_row */
    movq    %rax, %r10

    /* Compute nj / 4 and nj % 4 again (or recompute) */
    movq    %r14, %rax
    shrq    $2, %rax
    movq    %r14, %rdx
    andq    $3, %rdx

    xorl    %esi, %esi          /* j = 0 */
    testq   %rax, %rax
    jz      .Lmul_rem
.Lmul_vec:
    /* Load B[k][j..j+3] and C[i][j..j+3] */
    vmovupd (%r10,%rsi,8), %ymm3
    vmovupd (%r9,%rsi,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3 /* a * B[k][j] */
    vaddpd  %ymm3, %ymm4, %ymm4 /* C += a * B */
    vmovupd %ymm4, (%r9,%rsi,8)

    addq    $4, %rsi
    decq    %rax
    jnz     .Lmul_vec
.Lmul_rem:
    testq   %rdx, %rdx
    jz      .Lmul_done
.Lmul_scalar:
    vmovsd  (%r9,%rsi,8), %xmm3 /* C[j] */
    vmovsd  (%r10,%rsi,8), %xmm4 /* B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4 /* a * B */
    vaddsd  %xmm4, %xmm3, %xmm3 /* C += a*B */
    vmovsd  %xmm3, (%r9,%rsi,8)
    incq    %rsi
    decq    %rdx
    jnz     .Lmul_scalar
.Lmul_done:

    incq    %r11                /* k++ */
    jmp     .Lk_loop
.Lk_done:

    incq    %rdi                /* i++ */
    jmp     .Li_loop
.Lend:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size gemm, .-gemm
