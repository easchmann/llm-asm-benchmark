/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes B = alpha * A^T * B, where A is m x m unit lower triangular
 * (diagonal implicitly 1, only strictly lower entries A[k*m+i] with k > i
 * are used) and B is m x n row-major, overwritten in place.
 *
 *   (A^T B)[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Row i of the result depends only on original rows k >= i of B, so
 * sweeping i from 0 to m-1 overwrites each row only after every consumer
 * of its old value has already been computed.
 *
 * System V AMD64: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
    .text
    .p2align    4
    .globl      trmm
    .type       trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11
    shlq    $3, %r11              # r11 = 8*m   (A row stride, bytes)
    movq    %rsi, %r12
    shlq    $3, %r12              # r12 = 8*n   (B row stride, bytes)
    movq    %rsi, %r15
    andq    $-4, %r15             # r15 = n rounded down to a multiple of 4

    vbroadcastsd %xmm0, %ymm3     # ymm3 = alpha x 4

    movq    %rdi, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %r14   # r14 = A + 8*m*m  (column end for i = 0)

    leaq    (%rdx,%r11), %r9      # r9  = &A[i+1][i] (first used A entry)
    movq    %rcx, %r10            # r10 = &B[i][0]
    xorq    %r8, %r8              # i = 0

.Lrow_loop:
    xorq    %rbp, %rbp            # j = 0

    /* ---- 4-wide (AVX) main loop over columns of B ---- */
.Lvec_j:
    cmpq    %r15, %rbp
    jge     .Lpair_check
    vmovupd (%r10,%rbp,8), %ymm0  # acc = B[i][j..j+3]
    movq    %r9, %rbx             # rbx walks &A[k][i], k = i+1 ... m-1
    leaq    (%r10,%r12), %r13     # r13 walks &B[k][0]
.Lvec_k:
    cmpq    %r14, %rbx
    jae     .Lvec_k_done
    vbroadcastsd (%rbx), %ymm1    # A[k][i]
    vmulpd  (%r13,%rbp,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0   # acc += A[k][i] * B[k][j..j+3]
    addq    %r11, %rbx
    addq    %r12, %r13
    jmp     .Lvec_k
.Lvec_k_done:
    vmulpd  %ymm3, %ymm0, %ymm0   # acc *= alpha
    vmovupd %ymm0, (%r10,%rbp,8)
    addq    $4, %rbp
    jmp     .Lvec_j

    /* ---- 2-wide remainder (SSE) ---- */
.Lpair_check:
    leaq    2(%rbp), %rax
    cmpq    %rsi, %rax
    jg      .Lscalar_check        # fewer than 2 columns left
    vmovupd (%r10,%rbp,8), %xmm0
    movq    %r9, %rbx
    leaq    (%r10,%r12), %r13
.Lpair_k:
    cmpq    %r14, %rbx
    jae     .Lpair_k_done
    vmovddup (%rbx), %xmm1        # xmm1 = { A[k][i], A[k][i] }
    vmulpd  (%r13,%rbp,8), %xmm1, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    addq    %r11, %rbx
    addq    %r12, %r13
    jmp     .Lpair_k
.Lpair_k_done:
    vmulpd  %xmm3, %xmm0, %xmm0
    vmovupd %xmm0, (%r10,%rbp,8)
    addq    $2, %rbp

    /* ---- scalar remainder ---- */
.Lscalar_check:
    cmpq    %rsi, %rbp
    jge     .Lrow_next
    vmovsd  (%r10,%rbp,8), %xmm0
    movq    %r9, %rbx
    leaq    (%r10,%r12), %r13
.Lscalar_k:
    cmpq    %r14, %rbx
    jae     .Lscalar_k_done
    vmovsd  (%rbx), %xmm1
    vmulsd  (%r13,%rbp,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %rbx
    addq    %r12, %r13
    jmp     .Lscalar_k
.Lscalar_k_done:
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbp,8)
    addq    $1, %rbp
    jmp     .Lscalar_check

.Lrow_next:
    incq    %r8
    addq    $8, %r14              # A-column end pointer for next i
    addq    %r11, %r9
    addq    $8, %r9               # &A[i+1][i] for next i  (+ 8m + 8)
    addq    %r12, %r10            # &B[i][0]   for next i  (+ 8n)
    cmpq    %rdi, %r8
    jl      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
