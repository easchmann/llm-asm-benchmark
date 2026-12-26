/*
 * gemm(long ni, long nj, long nk,
 *      double alpha, double beta,
 *      double *C, const double *A, const double *B)
 *
 *   for each row i:
 *       for each col j:  C[i][j] = beta * C[i][j]
 *       for k = 0 .. nk-1:
 *           for each col j:  C[i][j] += (alpha * A[i][k]) * B[k][j]
 *
 * The evaluation order above is reproduced exactly, element by element:
 * "alpha * A[i][k]" is rounded once per (i,k), then one multiply and one
 * separate (unfused) add per element and per k.  No FMA is used.
 *
 * System V ABI arguments:
 *   ni=rdi  nj=rsi  nk=rdx  alpha=xmm0  beta=xmm1  C=rcx  A=r8  B=r9
 *
 * Registers:
 *   rdi  rows left                                  rcx  &C[i][0]
 *   rax  &A[i][k] cursor (walks all of A in order)  r10  &B[k][0]
 *   r12  nj                                         r13  nk
 *   r14  byte row stride of B and C (8*nj)          r9   B base (const)
 *   rbx  chunks of 4 doubles per row (nj/4)         r8   k counter for this row
 *   rsi, rdx, r11  scratch cursors / counters
 *   ymm0 = beta,beta,beta,beta                       xmm9 = alpha
 *   ymm3 = alpha*A[i][k] broadcast to 4 lanes
 *
 * (Note: rax is advanced through A linearly, so after each row it already
 *  points at the first element of the next A row; r8 is therefore free to
 *  hold the per-row k counter.)
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* ---- prologue: invariants ---- */
        movq    %r8, %rax                       /* rax = &A[0][0]            */
        movq    %rsi, %r12                      /* r12 = nj                  */
        movq    %rdx, %r13                      /* r13 = nk                  */
        vmovapd %xmm0, %xmm9                    /* xmm9 = alpha              */
        movq    %r12, %rbx
        shrq    $2, %rbx                        /* rbx = nj/4 = #vec chunks  */
        leaq    (,%r12,8), %r14                 /* r14 = 8*nj (row stride)   */
        vbroadcastsd %xmm1, %ymm0               /* ymm0 = beta x 4           */

        testq   %rdi, %rdi
        je      .Lreturn

.Lrow_loop:
        /* ============ pass 1: C[i][j] = beta * C[i][j] ============ */
        movq    %rcx, %rsi                      /* p = &C[i][0]              */
        movq    %rbx, %rdx
        testq   %rdx, %rdx
        je      .Lbeta_tail
.Lbeta_vec:                                     /* 4 elements per iteration  */
        vmulpd  (%rsi), %ymm0, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %rdx
        jne     .Lbeta_vec
.Lbeta_tail:
        testb   $2, %r12b                       /* (nj & 3) >= 2 ?           */
        je      .Lbeta_scalar
        vmulpd  (%rsi), %xmm0, %xmm2            /* 2 remaining elements      */
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
.Lbeta_scalar:
        testb   $1, %r12b                       /* (nj & 3) odd ?            */
        je      .Lbeta_done
        vmulsd  (%rsi), %xmm0, %xmm2            /* 1 remaining element       */
        vmovsd  %xmm2, (%rsi)
.Lbeta_done:

        /* ============ pass 2: accumulate over k ============ */
        movq    %r9, %r10                       /* r10 = &B[0][0]            */
        movq    %r13, %r8                       /* r8  = nk (k counter)      */

.Lk_loop:
        vmulsd  (%rax), %xmm9, %xmm3            /* s = alpha * A[i][k]       */
        vbroadcastsd %xmm3, %ymm3               /* s -> 4 lanes              */
        addq    $8, %rax                        /* -> A[i][k+1]              */

        movq    %rcx, %rsi                      /* p = &C[i][0]              */
        movq    %r10, %r11                      /* q = &B[k][0]              */
        movq    %rbx, %rdx
        testq   %rdx, %rdx
        je      .Lacc_tail
.Lacc_vec:
        vmovupd (%r11), %ymm2                   /* B[k][j .. j+3]            */
        vmulpd  %ymm3, %ymm2, %ymm2             /* s * B[k][...]             */
        vaddpd  (%rsi), %ymm2, %ymm2            /* + C[i][...]               */
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        addq    $32, %r11
        decq    %rdx
        jne     .Lacc_vec
.Lacc_tail:
        testb   $2, %r12b
        je      .Lacc_scalar
        vmovupd (%r11), %xmm2                   /* 2 remaining elements      */
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  (%rsi), %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        addq    $16, %r11
.Lacc_scalar:
        testb   $1, %r12b
        je      .Lacc_done
        vmovsd  (%r11), %xmm2                   /* 1 remaining element       */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  (%rsi), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
.Lacc_done:
        addq    %r14, %r10                      /* next row of B             */
        decq    %r8
        jne     .Lk_loop

        addq    %r14, %rcx                      /* next row of C             */
        decq    %rdi
        jne     .Lrow_loop

.Lreturn:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
